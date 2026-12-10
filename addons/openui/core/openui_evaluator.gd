class_name OpenUIEvaluator
extends RefCounted
## Evaluates the runtime parts of a parse result: $state reads, operators,
## @functions, @Each, actions and reactive $bindings. Port of lang-core's
## evaluator.ts, evaluate-prop.ts and evaluate-tree.ts.
##
## Set `get_state` and `resolve_ref` before use. `reactive_props` maps a
## component name to the set of its props declared as $binding<T>; with it,
## a `$var` passed to such a prop becomes a two way binding marker
## {"__reactive": "assign", "target": "$var", ...} instead of its value.

## func(name: String) -> Variant, returns the current value of a $variable.
var get_state: Callable = func(_name: String) -> Variant: return null
## func(name: String) -> Variant, resolves Query/Mutation results and loop vars.
var resolve_ref: Callable = func(_name: String) -> Variant: return null
## Extra $variables that shadow state (used for "$value" in bindings).
var extra_scope: Dictionary = {}
## Custom functions: name -> Callable(args: Dictionary) -> Variant.
var functions: Dictionary = {}
## Component name -> {prop_name: true} for $binding props. Null disables
## schema aware evaluation (like calling lang-core without a library).
var reactive_props: Variant = null
## Optional func(message: String) for runtime errors.
var report_error: Callable


func evaluate(node: Dictionary, schema_aware: bool = false) -> Variant:
	match node["k"]:
		"Str", "Num", "Bool":
			return node["v"]
		"Null", "Ph":
			return null
		"StateRef":
			var v: Variant = extra_scope.get(node["n"])
			return v if v != null else get_state.call(node["n"])
		"Ref", "RuntimeRef":
			return resolve_ref.call(node["n"])
		"Arr":
			var out: Array = []
			for el in node["els"]:
				out.append(evaluate(el))
			return out
		"Obj":
			var obj := {}
			for entry in node["entries"]:
				obj[entry[0]] = evaluate(entry[1])
			return obj
		"Comp":
			return _evaluate_call(node, schema_aware)
		"BinOp":
			return _binop(node)
		"UnaryOp":
			if node["op"] == "!":
				return not OpenUIValues.truthy(evaluate(node["operand"]))
			if node["op"] == "-":
				return -OpenUIBuiltins.to_number(evaluate(node["operand"]))
			return null
		"Ternary":
			return evaluate(node["then"]) if OpenUIValues.truthy(evaluate(node["cond"])) else evaluate(node["else"])
		"Member":
			var target: Variant = evaluate(node["obj"])
			if target == null:
				return null
			var field: String = node["field"]
			if target is Array:
				if field == "length":
					return float(target.size())
				var plucked: Array = []
				for item in target:
					plucked.append(OpenUIValues.get_member(item, field) if item != null else null)
				return plucked
			return OpenUIValues.get_member(target, field)
		"Index":
			var target: Variant = evaluate(node["obj"])
			var idx: Variant = evaluate(node["index"])
			if target == null or idx == null:
				return null
			if target is Array:
				var i := OpenUIBuiltins.to_number(idx)
				if i != floorf(i) or i < 0 or i >= target.size():
					return null
				return target[int(i)]
			return OpenUIValues.get_member(target, OpenUIValues.to_js_string(idx))
		"Assign":
			return {"__reactive": "assign", "target": node["target"], "expr": node["value"]}
	return null


func _binop(node: Dictionary) -> Variant:
	var op: String = node["op"]
	if op == "&&":
		var l: Variant = evaluate(node["left"])
		return evaluate(node["right"]) if OpenUIValues.truthy(l) else l
	if op == "||":
		var l: Variant = evaluate(node["left"])
		return l if OpenUIValues.truthy(l) else evaluate(node["right"])
	var left: Variant = evaluate(node["left"])
	var right: Variant = evaluate(node["right"])
	var num := OpenUIBuiltins.to_number
	match op:
		"+":
			if left is String or right is String:
				return ("" if left == null else OpenUIValues.to_js_string(left)) + ("" if right == null else OpenUIValues.to_js_string(right))
			return num.call(left) + num.call(right)
		"-":
			return num.call(left) - num.call(right)
		"*":
			return num.call(left) * num.call(right)
		"/":
			return 0.0 if num.call(right) == 0.0 else num.call(left) / num.call(right)
		"%":
			return 0.0 if num.call(right) == 0.0 else fmod(num.call(left), num.call(right))
		"==":
			return OpenUIValues.loose_equals(left, right)
		"!=":
			return not OpenUIValues.loose_equals(left, right)
		">":
			return num.call(left) > num.call(right)
		"<":
			return num.call(left) < num.call(right)
		">=":
			return num.call(left) >= num.call(right)
		"<=":
			return num.call(left) <= num.call(right)
	return null


func _evaluate_call(node: Dictionary, schema_aware: bool) -> Variant:
	var name: String = node["name"]
	var def: Variant = OpenUIBuiltins.calls().get(name)
	if def != null and def["kind"] == "function":
		if def["lazy"]:
			return _evaluate_each(node["args"], schema_aware)
		return OpenUIBuiltins.call_function(name, _evaluate_args(node, def["params"]))
	if def != null and def["kind"] == "action":
		return _evaluate_action(node)
	if functions.has(name):
		var result: Variant = null
		var fn: Callable = functions[name]
		result = fn.call(_evaluate_args(node, node.get("_params", [])))
		return result
	if node.has("mappedProps"):
		return _evaluate_element_call(node, schema_aware)
	return null


func _evaluate_args(node: Dictionary, params: Array) -> Dictionary:
	var named: Dictionary = node["mappedProps"] if node.has("mappedProps") else OpenUIMaterializer.name_args(node["args"], params)
	var args := {}
	for key in named:
		args[key] = evaluate(named[key])
	return args


func _is_reactive(type_name: String, prop: String) -> bool:
	return reactive_props is Dictionary and reactive_props.has(type_name) and reactive_props[type_name].has(prop)


func _evaluate_element_call(node: Dictionary, schema_aware: bool) -> Dictionary:
	var name: String = node["name"]
	var props := {}
	for key in node["mappedProps"]:
		var val: Dictionary = node["mappedProps"][key]
		if val["k"] == "StateRef" and _is_reactive(name, key):
			props[key] = {"__reactive": "assign", "target": val["n"], "expr": {"k": "StateRef", "n": "$value"}}
		elif val["k"] == "StateRef":
			props[key] = get_state.call(val["n"]) if schema_aware else val
		else:
			props[key] = evaluate(val, schema_aware)
	var el := {"type": "element", "typeName": name, "props": props, "partial": false, "hasDynamicProps": true}
	if node.get("componentId") is String:
		el["componentId"] = node["componentId"]
	if schema_aware:
		for key in props:
			var v: Variant = props[key]
			if OpenUIValues.is_element(v):
				props[key] = evaluate_element(v)
			elif v is Array:
				var mapped: Array = []
				for item in v:
					mapped.append(evaluate_element(item) if OpenUIValues.is_element(item) else item)
				props[key] = mapped
	return el


func _flatten_plans(values: Array) -> Dictionary:
	var steps: Array = []
	for v in values:
		if OpenUIValues.is_action_plan(v):
			steps.append_array(v["steps"])
		elif v is Dictionary and v.has("type"):
			steps.append(v)
	return {"steps": steps}


func _evaluate_action(node: Dictionary) -> Dictionary:
	var name: String = node["name"]
	var args: Array = node["args"]
	match name:
		"Action":
			var list: Variant = evaluate(args[0]) if not args.is_empty() else []
			return _flatten_plans(list if list is Array else [])
		"ToAssistant":
			var a := _evaluate_args(node, OpenUIBuiltins.calls()[name]["params"])
			var step := {"type": "continue_conversation", "message": "" if a.get("message") == null else OpenUIValues.to_js_string(a["message"])}
			if a.get("context") != null:
				step["context"] = a["context"]
			return {"steps": [step]}
		"OpenUrl":
			var a := _evaluate_args(node, OpenUIBuiltins.calls()[name]["params"])
			return {"steps": [{"type": "open_url", "url": "" if a.get("url") == null else OpenUIValues.to_js_string(a["url"])}]}
		"Run":
			if args.is_empty() or args[0]["k"] != "RuntimeRef":
				return {"steps": []}
			return {"steps": [{"type": "run", "statementId": args[0]["n"], "refType": args[0]["refType"]}]}
		"Set":
			if args.size() < 2 or args[0]["k"] != "StateRef":
				return {"steps": []}
			return {"steps": [{"type": "set", "target": args[0]["n"], "valueAST": args[1]}]}
		"Reset":
			var targets: Array = []
			for a in args:
				if a["k"] == "StateRef":
					targets.append(a["n"])
			return {"steps": [] if targets.is_empty() else [{"type": "reset", "targets": targets}]}
	return {"steps": []}


func _evaluate_each(args: Array, schema_aware: bool) -> Variant:
	if args.size() < 3:
		return []
	var arr: Variant = evaluate(args[0])
	if not (arr is Array):
		return []
	var var_arg: Dictionary = args[1]
	var var_name: String = var_arg.get("n", var_arg.get("v", "")) if var_arg["k"] == "Ref" or var_arg["k"] == "Str" else ""
	if var_name == "":
		return []
	var out: Array = []
	var outer := resolve_ref
	for item in arr:
		var substituted := substitute_ref(args[2], var_name, item)
		resolve_ref = func(n: String) -> Variant: return item if n == var_name else outer.call(n)
		var result: Variant = evaluate(substituted, schema_aware)
		if schema_aware and OpenUIValues.is_element(result):
			result = evaluate_element(result)
		resolve_ref = outer
		out.append(result)
	return out


## Replaces references to an @Each loop variable with the item's literal value.
static func substitute_ref(node: Dictionary, var_name: String, value: Variant) -> Dictionary:
	match node["k"]:
		"Ref":
			return OpenUIAst.to_literal(value) if node["n"] == var_name else node
		"Member":
			var sub_obj := substitute_ref(node["obj"], var_name, value)
			if sub_obj["k"] == "Obj":
				for entry in sub_obj["entries"]:
					if entry[0] == node["field"]:
						return entry[1]
			return {"k": "Member", "obj": sub_obj, "field": node["field"]}
		"Index":
			return {"k": "Index", "obj": substitute_ref(node["obj"], var_name, value), "index": substitute_ref(node["index"], var_name, value)}
		"BinOp":
			return {"k": "BinOp", "op": node["op"], "left": substitute_ref(node["left"], var_name, value), "right": substitute_ref(node["right"], var_name, value)}
		"UnaryOp":
			return {"k": "UnaryOp", "op": node["op"], "operand": substitute_ref(node["operand"], var_name, value)}
		"Ternary":
			return {"k": "Ternary", "cond": substitute_ref(node["cond"], var_name, value), "then": substitute_ref(node["then"], var_name, value), "else": substitute_ref(node["else"], var_name, value)}
		"Arr":
			var els: Array = []
			for e in node["els"]:
				els.append(substitute_ref(e, var_name, value))
			return {"k": "Arr", "els": els}
		"Obj":
			var entries: Array = []
			for entry in node["entries"]:
				entries.append([entry[0], substitute_ref(entry[1], var_name, value)])
			return {"k": "Obj", "entries": entries}
		"Comp":
			var copy := node.duplicate()
			var args: Array = []
			for a in node["args"]:
				args.append(substitute_ref(a, var_name, value))
			copy["args"] = args
			if node.has("mappedProps"):
				var mp := {}
				for k in node["mappedProps"]:
					mp[k] = substitute_ref(node["mappedProps"][k], var_name, value)
				copy["mappedProps"] = mp
			return copy
		"Assign":
			return {"k": "Assign", "target": node["target"], "value": substitute_ref(node["value"], var_name, value)}
	return node


# ---------------------------------------------------------------------------
# Element props (evaluate-tree / evaluate-prop)
# ---------------------------------------------------------------------------

## Evaluates every dynamic prop of an element tree against current state.
func evaluate_element(el: Dictionary) -> Dictionary:
	if el.get("hasDynamicProps", true) == false:
		return el
	var props := {}
	for key in el["props"]:
		props[key] = evaluate_prop(el["props"][key], _is_reactive(el["typeName"], key))
	var copy := el.duplicate()
	copy["props"] = props
	return copy


func evaluate_prop(value: Variant, reactive: bool) -> Variant:
	var result: Variant = _evaluate_prop_value(value, reactive)
	return result


func _evaluate_prop_value(value: Variant, reactive: bool) -> Variant:
	if value == null or not (value is Array or value is Dictionary):
		return value
	if OpenUIValues.is_reactive_assign(value):
		return value if reactive else get_state.call(value["target"])
	if OpenUIValues.is_ast(value):
		if value["k"] == "StateRef" and reactive:
			return {"__reactive": "assign", "target": value["n"], "expr": {"k": "StateRef", "n": "$value"}}
		var result: Variant = evaluate(value, true)
		if OpenUIValues.is_element(result):
			return evaluate_element(result)
		if result is Array:
			var mapped: Array = []
			for item in result:
				mapped.append(evaluate_element(item) if OpenUIValues.is_element(item) else item)
			return mapped
		if OpenUIValues.is_reactive_assign(result) and not reactive:
			return get_state.call(result["target"])
		return result
	if value is Array:
		var out: Array = []
		for v in value:
			out.append(_evaluate_prop_value(v, reactive))
		return out
	if OpenUIValues.is_element(value):
		return evaluate_element(value)
	if OpenUIValues.is_action_plan(value):
		return value
	var needs := false
	for v in value.values():
		if v is Array or v is Dictionary:
			needs = true
			break
	if not needs:
		return value
	var obj := {}
	for k in value:
		obj[k] = _evaluate_prop_value(value[k], reactive)
	return obj
