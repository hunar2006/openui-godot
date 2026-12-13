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

const MAX_DEPTH := 64
const _MAX_TRACKED_STEPS := 512

## func(name: String) -> Variant, returns the current value of a $variable.
var get_state: Callable = func(_name: String) -> Variant: return null
## func(name: String) -> Variant, resolves Query/Mutation results and loop vars.
var resolve_ref: Callable = func(_name: String) -> Variant: return null
## Extra $variables that shadow state (used for "$value" in bindings).
var extra_scope: Dictionary = {}
## Custom functions: name -> Callable(args: Dictionary) -> Variant, or
## {"fn": Callable, "params": Dictionary, "returns"?: Dictionary} from
## OpenUILibrary.evaluator_functions().
var functions: Dictionary = {}
## Custom actions: name -> {"params": Dictionary, "description"?: String}
## from OpenUILibrary.evaluator_actions().
var actions: Dictionary = {}
## Component name -> {prop_name: true} for $binding props. Null disables
## schema aware evaluation (like calling lang-core without a library).
var reactive_props: Variant = null
## Optional func(message: String) for runtime errors.
var report_error: Callable

var _depth := 0
var _custom_steps: Array = []
var _active_errors: Variant = null
var _active_component := ""
var _active_statement_id: Variant = null
var _active_prop := ""


## Configures reactive_props, functions and actions from [param library].
func bind_library(library: OpenUILibrary) -> void:
	if library == null:
		reactive_props = null
		functions = {}
		actions = {}
		return
	var reactive := {}
	for n in library.component_names():
		var props := library.reactive_props(n)
		if not props.is_empty():
			reactive[n] = props
	reactive_props = reactive
	functions = library.evaluator_functions()
	actions = library.evaluator_actions()


## Resolves a reactive assignment marker to its current state value.
func strip_reactive_assign(value: Variant) -> Variant:
	if not OpenUIValues.is_reactive_assign(value):
		return value
	return _read_state(value["target"])


func _read_state(name: String) -> Variant:
	return get_state.call(name) if get_state.is_valid() else null


func _read_ref(name: String) -> Variant:
	return resolve_ref.call(name) if resolve_ref.is_valid() else null


func _emit_error(msg: String) -> void:
	if _active_errors is Array:
		var err := {
			"source": "runtime",
			"code": "runtime-error",
			"component": _active_component,
			"message": "Evaluating prop \"%s\" on %s failed: %s" % [_active_prop, _active_component, msg],
			"hint": "Check the expression used for prop \"%s\"" % _active_prop,
		}
		if _active_statement_id != null:
			err["statementId"] = _active_statement_id
		(_active_errors as Array).append(err)
	if report_error.is_valid():
		report_error.call(msg)


func evaluate(node: Dictionary, schema_aware: bool = false) -> Variant:
	if _depth >= MAX_DEPTH:
		return null
	_depth += 1
	var out: Variant = _evaluate_inner(node, schema_aware)
	_depth -= 1
	return out


func _evaluate_inner(node: Dictionary, schema_aware: bool) -> Variant:
	match node.get("k", ""):
		"Str", "Num", "Bool":
			return node.get("v")
		"Null", "Ph":
			return null
		"StateRef":
			var state_name: String = str(node.get("n", ""))
			return extra_scope[state_name] if extra_scope.has(state_name) else _read_state(state_name)
		"Ref", "RuntimeRef":
			return _read_ref(str(node.get("n", "")))
		"Arr":
			var out: Array = []
			if node.get("els") is Array:
				for el in node["els"]:
					out.append(evaluate(el) if el is Dictionary else null)
			return out
		"Obj":
			var obj := {}
			if node.get("entries") is Array:
				for entry in node["entries"]:
					if entry is Array and entry.size() >= 2:
						obj[entry[0]] = evaluate(entry[1]) if entry[1] is Dictionary else null
			return obj
		"Comp":
			return _evaluate_call(node, schema_aware)
		"BinOp":
			return _binop(node)
		"UnaryOp":
			var operand: Variant = evaluate(node["operand"]) if node.get("operand") is Dictionary else null
			if node.get("op") == "!":
				return not OpenUIValues.truthy(operand)
			if node.get("op") == "-":
				return -OpenUIBuiltins.to_number(operand)
			return null
		"Ternary":
			var cond_val: Variant = evaluate(node["cond"]) if node.get("cond") is Dictionary else null
			var branch: Variant = node.get("then") if OpenUIValues.truthy(cond_val) else node.get("else")
			return evaluate(branch) if branch is Dictionary else null
		"Member":
			var target: Variant = evaluate(node["obj"]) if node.get("obj") is Dictionary else null
			if target == null:
				return null
			var field: String = str(node.get("field", ""))
			if target is Array:
				if field == "length":
					return float(target.size())
				var plucked: Array = []
				for item in target:
					plucked.append(OpenUIValues.get_member(item, field) if item != null else null)
				return plucked
			return OpenUIValues.get_member(target, field)
		"Index":
			var target: Variant = evaluate(node["obj"]) if node.get("obj") is Dictionary else null
			var idx: Variant = evaluate(node["index"]) if node.get("index") is Dictionary else null
			if target == null or idx == null:
				return null
			if target is Array:
				var i := OpenUIBuiltins.to_number(idx)
				if is_nan(i) or is_inf(i) or i != floorf(i) or i < 0 or i >= target.size():
					return null
				return target[int(i)]
			return OpenUIValues.get_member(target, OpenUIValues.to_js_string(idx))
		"Assign":
			return {"__reactive": "assign", "target": str(node.get("target", "")), "expr": node.get("value", {"k": "Null"})}
	return null


func _binop(node: Dictionary) -> Variant:
	var op: String = str(node.get("op", ""))
	var left_node: Variant = node.get("left")
	var right_node: Variant = node.get("right")
	if op == "&&":
		var l: Variant = evaluate(left_node) if left_node is Dictionary else null
		return (evaluate(right_node) if right_node is Dictionary else null) if OpenUIValues.truthy(l) else l
	if op == "||":
		var l: Variant = evaluate(left_node) if left_node is Dictionary else null
		return l if OpenUIValues.truthy(l) else (evaluate(right_node) if right_node is Dictionary else null)
	var left: Variant = evaluate(left_node) if left_node is Dictionary else null
	var right: Variant = evaluate(right_node) if right_node is Dictionary else null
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
	var name: String = str(node.get("name", ""))
	var raw_args: Array = node["args"] if node.get("args") is Array else []
	var def: Variant = OpenUIBuiltins.calls().get(name)
	if def != null and def["kind"] == "function":
		if def["lazy"]:
			return _evaluate_each(raw_args, schema_aware)
		return OpenUIBuiltins.call_function(name, _evaluate_args(node, def["params"]))
	if def != null and def["kind"] == "action":
		return _evaluate_action(node)
	if functions.has(name):
		return _call_function(name, functions[name], node)
	if actions.has(name):
		return _call_custom_action(name, actions[name], node)
	if node.get("mappedProps") is Dictionary:
		return _evaluate_element_call(node, schema_aware)
	return null


func _call_function(name: String, entry: Variant, node: Dictionary) -> Variant:
	if entry is Callable:
		var fn_cb: Callable = entry
		if not fn_cb.is_valid():
			return null
		return fn_cb.call(_evaluate_args(node, []))
	if not (entry is Dictionary):
		return null
	var fn: Variant = entry.get("fn")
	if not (fn is Callable) or not (fn as Callable).is_valid():
		return null
	var params_schema: Variant = entry.get("params")
	var call_args: Variant
	if params_schema is Dictionary:
		var raw := _call_args(node, params_schema)
		if _misses_required(raw, params_schema):
			return null
		call_args = _check_value(raw, params_schema, name, "", false)
		if OpenUIValidation.is_invalid(call_args):
			return null
	else:
		call_args = _evaluate_args(node, [])
	var result: Variant = (fn as Callable).call(call_args)
	var returns_schema: Variant = entry.get("returns")
	if returns_schema is Dictionary:
		var checked: Variant = _check_value(result, returns_schema, name, "/returns", false)
		return null if OpenUIValidation.is_invalid(checked) else checked
	return result


func _call_custom_action(name: String, def: Variant, node: Dictionary) -> Dictionary:
	if not (def is Dictionary):
		return {"steps": []}
	var params_schema: Variant = def.get("params")
	var params: Variant = {}
	if params_schema is Dictionary:
		var raw := _call_args(node, params_schema)
		if _misses_required(raw, params_schema):
			return {"steps": []}
		params = _check_value(raw, params_schema, name, "", true)
		if OpenUIValidation.is_invalid(params):
			return {"steps": []}
	else:
		params = _evaluate_args(node, [])
	var step := {"type": "custom_action", "name": name, "params": params}
	_track_custom_step(step)
	return {"steps": [step]}


func _call_args(node: Dictionary, params_schema: Dictionary) -> Dictionary:
	var props: Dictionary = params_schema["properties"] if params_schema.get("properties") is Dictionary else {}
	var required: Array = params_schema["required"] if params_schema.get("required") is Array else []
	var param_defs: Array = []
	for key in props:
		param_defs.append({"name": key, "required": false})
	var args := _evaluate_args(node, param_defs)
	for key in args.keys():
		if args[key] == null and not required.has(key):
			args.erase(key)
	for key in props:
		if not args.has(key):
			var fallback: Variant = OpenUIValidation.schema_default(props[key])
			if not OpenUIValidation.is_undefined(fallback):
				args[key] = OpenUIValues.deep_copy(fallback)
	return args


func _misses_required(args: Dictionary, params_schema: Dictionary) -> bool:
	var required: Array = params_schema["required"] if params_schema.get("required") is Array else []
	var props: Dictionary = params_schema["properties"] if params_schema.get("properties") is Dictionary else {}
	for key in required:
		if not (key is String):
			continue
		if args.get(key) == null and OpenUIValidation.is_undefined(OpenUIValidation.schema_default(props.get(key))):
			return true
	return false


func _check_value(value: Variant, schema: Dictionary, name: String, path: String, strict: bool) -> Variant:
	var ctx := OpenUIMaterializeContext.new()
	ctx.partial = false
	var checked: Variant = OpenUIValidation.validate(value, schema, name, path, ctx)
	for e in ctx.errors:
		_emit_error("@%s: %s" % [name, str(e.get("message", ""))])
	if strict and not ctx.errors.is_empty():
		return OpenUIValidation.INVALID
	return checked


func _track_custom_step(step: Dictionary) -> void:
	if _custom_steps.size() >= _MAX_TRACKED_STEPS:
		_custom_steps = _custom_steps.slice(_MAX_TRACKED_STEPS / 2)
	_custom_steps.append(step)


func _is_own_custom_step(step: Variant) -> bool:
	if not (step is Dictionary):
		return false
	for s in _custom_steps:
		if is_same(s, step):
			return true
	return false


func _own_steps(plan: Dictionary) -> Dictionary:
	var steps: Array = plan["steps"]
	var filtered: Variant = null
	for i in steps.size():
		var s: Variant = steps[i]
		var keep: bool = not (s is Dictionary and OpenUIValues.str_is(s.get("type"), "custom_action")) or _is_own_custom_step(s)
		if not keep and filtered == null:
			filtered = steps.slice(0, i)
		elif keep and filtered != null:
			filtered.append(s)
	if filtered == null:
		return plan
	var copy := plan.duplicate()
	copy["steps"] = filtered
	return copy


func _evaluate_args(node: Dictionary, params: Array) -> Dictionary:
	var raw_args: Array = node["args"] if node.get("args") is Array else []
	var named: Dictionary = node["mappedProps"] if node.get("mappedProps") is Dictionary else OpenUIMaterializer.name_args(raw_args, params)
	var args := {}
	for key in named:
		args[key] = evaluate(named[key]) if named[key] is Dictionary else null
	return args


func _is_reactive(type_name: String, prop: String) -> bool:
	return reactive_props is Dictionary and reactive_props.has(type_name) and reactive_props[type_name].has(prop)


func _evaluate_element_call(node: Dictionary, schema_aware: bool) -> Dictionary:
	var name: String = str(node.get("name", ""))
	var props := {}
	var mapped_props: Dictionary = node["mappedProps"]
	for key in mapped_props:
		var val: Variant = mapped_props[key]
		if not (val is Dictionary):
			props[key] = null
			continue
		if val.get("k") == "StateRef" and _is_reactive(name, key):
			props[key] = {"__reactive": "assign", "target": str(val.get("n", "")), "expr": {"k": "StateRef", "n": "$value"}}
		elif val.get("k") == "StateRef":
			props[key] = _read_state(str(val.get("n", ""))) if schema_aware else val
		else:
			props[key] = evaluate(val, schema_aware)
	var el := {"type": "element", "typeName": name, "props": props, "partial": false, "hasDynamicProps": true}
	if node.get("componentId") is String:
		el["componentId"] = node["componentId"]
	if schema_aware:
		for key in props:
			var v: Variant = props[key]
			if OpenUIValues.is_element(v):
				props[key] = evaluate_element(v, _active_errors)
			elif v is Array:
				var mapped: Array = []
				for item in v:
					mapped.append(evaluate_element(item, _active_errors) if OpenUIValues.is_element(item) else item)
				props[key] = mapped
	return el


func _flatten_plans(values: Array) -> Dictionary:
	var steps: Array = []
	for v in values:
		if OpenUIValues.is_action_plan(v):
			steps.append_array(v["steps"])
		elif v is Dictionary and v.has("type"):
			steps.append(v)
	return _own_steps({"steps": steps})


func _evaluate_action(node: Dictionary) -> Dictionary:
	var name: String = str(node.get("name", ""))
	var args: Array = node["args"] if node.get("args") is Array else []
	match name:
		"Action":
			var list: Variant = evaluate(args[0]) if not args.is_empty() and args[0] is Dictionary else []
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
			if args.is_empty() or not (args[0] is Dictionary) or args[0].get("k") != "RuntimeRef":
				return {"steps": []}
			return {"steps": [{"type": "run", "statementId": str(args[0].get("n", "")), "refType": str(args[0].get("refType", "query"))}]}
		"Set":
			if args.size() < 2 or not (args[0] is Dictionary) or args[0].get("k") != "StateRef":
				return {"steps": []}
			return {"steps": [{"type": "set", "target": str(args[0].get("n", "")), "valueAST": args[1]}]}
		"Reset":
			var targets: Array = []
			for a in args:
				if a is Dictionary and a.get("k") == "StateRef":
					targets.append(str(a.get("n", "")))
			return {"steps": [] if targets.is_empty() else [{"type": "reset", "targets": targets}]}
	return {"steps": []}


func _evaluate_each(args: Array, schema_aware: bool) -> Variant:
	if args.size() < 3 or not (args[0] is Dictionary) or not (args[1] is Dictionary) or not (args[2] is Dictionary):
		return []
	var arr: Variant = evaluate(args[0])
	if not (arr is Array):
		return []
	var var_arg: Dictionary = args[1]
	var var_k: String = str(var_arg.get("k", ""))
	var var_name: String = str(var_arg.get("n", "")) if var_k == "Ref" else (str(var_arg.get("v", "")) if var_k == "Str" else "")
	if var_name == "":
		return []
	var out: Array = []
	var outer := resolve_ref
	for item in arr:
		var substituted := substitute_ref(args[2], var_name, item)
		resolve_ref = func(n: String) -> Variant: return item if n == var_name else (outer.call(n) if outer.is_valid() else null)
		var result: Variant = evaluate(substituted, schema_aware)
		if schema_aware and OpenUIValues.is_element(result):
			result = evaluate_element(result, _active_errors)
		resolve_ref = outer
		out.append(result)
	return out


## Replaces references to an @Each loop variable with the item's literal value.
static func substitute_ref(node: Dictionary, var_name: String, value: Variant, depth: int = 0) -> Dictionary:
	if depth >= MAX_DEPTH:
		return node
	match node.get("k", ""):
		"Ref":
			return OpenUIAst.to_literal(value) if node.get("n") == var_name else node
		"Member":
			if not (node.get("obj") is Dictionary):
				return node
			var sub_obj := substitute_ref(node["obj"], var_name, value, depth + 1)
			if sub_obj.get("k") == "Obj" and sub_obj.get("entries") is Array:
				for entry in sub_obj["entries"]:
					if entry is Array and entry.size() >= 2 and entry[0] == node.get("field"):
						return entry[1]
			return {"k": "Member", "obj": sub_obj, "field": str(node.get("field", ""))}
		"Index":
			var obj_node: Dictionary = substitute_ref(node["obj"], var_name, value, depth + 1) if node.get("obj") is Dictionary else {"k": "Null"}
			var idx_node: Dictionary = substitute_ref(node["index"], var_name, value, depth + 1) if node.get("index") is Dictionary else {"k": "Null"}
			return {"k": "Index", "obj": obj_node, "index": idx_node}
		"BinOp":
			var l: Dictionary = substitute_ref(node["left"], var_name, value, depth + 1) if node.get("left") is Dictionary else {"k": "Null"}
			var r: Dictionary = substitute_ref(node["right"], var_name, value, depth + 1) if node.get("right") is Dictionary else {"k": "Null"}
			return {"k": "BinOp", "op": node.get("op", ""), "left": l, "right": r}
		"UnaryOp":
			var operand: Dictionary = substitute_ref(node["operand"], var_name, value, depth + 1) if node.get("operand") is Dictionary else {"k": "Null"}
			return {"k": "UnaryOp", "op": node.get("op", ""), "operand": operand}
		"Ternary":
			var cond: Dictionary = substitute_ref(node["cond"], var_name, value, depth + 1) if node.get("cond") is Dictionary else {"k": "Null"}
			var then_n: Dictionary = substitute_ref(node["then"], var_name, value, depth + 1) if node.get("then") is Dictionary else {"k": "Null"}
			var else_n: Dictionary = substitute_ref(node["else"], var_name, value, depth + 1) if node.get("else") is Dictionary else {"k": "Null"}
			return {"k": "Ternary", "cond": cond, "then": then_n, "else": else_n}
		"Arr":
			var els: Array = []
			if node.get("els") is Array:
				for e in node["els"]:
					els.append(substitute_ref(e, var_name, value, depth + 1) if e is Dictionary else e)
			return {"k": "Arr", "els": els}
		"Obj":
			var entries: Array = []
			if node.get("entries") is Array:
				for entry in node["entries"]:
					if entry is Array and entry.size() >= 2:
						entries.append([entry[0], substitute_ref(entry[1], var_name, value, depth + 1) if entry[1] is Dictionary else entry[1]])
			return {"k": "Obj", "entries": entries}
		"Comp":
			var copy := node.duplicate()
			var args: Array = []
			if node.get("args") is Array:
				var raw_args: Array = node["args"]
				var is_each: bool = OpenUIValues.str_is(node.get("name"), "Each") and raw_args.size() >= 3
				var inner_var := ""
				if is_each and raw_args[1] is Dictionary:
					var va: Dictionary = raw_args[1]
					if va.get("k") == "Ref" and va.get("n") is String:
						inner_var = va["n"]
					elif va.get("k") == "Str" and va.get("v") is String:
						inner_var = va["v"]
				for i in raw_args.size():
					var a: Variant = raw_args[i]
					if is_each and i == 1:
						args.append(a)
					elif is_each and i == 2 and inner_var == var_name:
						args.append(a)
					elif a is Dictionary:
						args.append(substitute_ref(a, var_name, value, depth + 1))
					else:
						args.append(a)
			copy["args"] = args
			if node.get("mappedProps") is Dictionary:
				var mp := {}
				for k in node["mappedProps"]:
					var mv: Variant = node["mappedProps"][k]
					mp[k] = substitute_ref(mv, var_name, value, depth + 1) if mv is Dictionary else mv
				copy["mappedProps"] = mp
			return copy
		"Assign":
			var val_n: Dictionary = substitute_ref(node["value"], var_name, value, depth + 1) if node.get("value") is Dictionary else {"k": "Null"}
			return {"k": "Assign", "target": str(node.get("target", "")), "value": val_n}
	return node


# ---------------------------------------------------------------------------
# Element props (evaluate-tree / evaluate-prop)
# ---------------------------------------------------------------------------

## Evaluates `root`, or the component a runtime `rootExpression` picks; null if none.
func evaluate_root(result: Dictionary, errors_out: Variant = null) -> Variant:
	var root: Variant = result.get("root")
	if OpenUIValues.is_element(root):
		return evaluate_element(root, errors_out)
	var root_expr: Variant = result.get("rootExpression")
	if not OpenUIValues.is_ast(root_expr):
		return null
	var value: Variant = evaluate(root_expr, true)
	if OpenUIValues.is_element(value):
		return evaluate_element(value, errors_out)
	if errors_out is Array:
		(errors_out as Array).append({
			"source": "runtime",
			"code": "no-root",
			"statementId": "root",
			"message": "root does not evaluate to a component",
		})
	if report_error.is_valid():
		report_error.call("root does not evaluate to a component")
	return null


## Evaluates every dynamic prop of an element tree against current state.
func evaluate_element(el: Dictionary, errors_out: Variant = null) -> Dictionary:
	if _depth >= MAX_DEPTH or not OpenUIValues.is_element(el):
		return el
	if el.get("hasDynamicProps", true) == false:
		return el
	_depth += 1
	var prev_errors: Variant = _active_errors
	var prev_comp := _active_component
	var prev_stmt: Variant = _active_statement_id
	var prev_prop := _active_prop
	if errors_out is Array:
		_active_errors = errors_out
	_active_component = str(el["typeName"])
	_active_statement_id = el.get("statementId")
	var props := {}
	for key in el["props"]:
		_active_prop = str(key)
		props[key] = evaluate_prop(el["props"][key], _is_reactive(el["typeName"], key))
	_active_errors = prev_errors
	_active_component = prev_comp
	_active_statement_id = prev_stmt
	_active_prop = prev_prop
	_depth -= 1
	var copy := el.duplicate()
	copy["props"] = props
	return copy


func evaluate_prop(value: Variant, reactive: bool) -> Variant:
	return _evaluate_prop_value(value, reactive)


func _evaluate_prop_value(value: Variant, reactive: bool) -> Variant:
	if _depth >= MAX_DEPTH:
		return value
	_depth += 1
	var out: Variant = _evaluate_prop_inner(value, reactive)
	_depth -= 1
	return _own_steps(out) if OpenUIValues.is_action_plan(out) else out


func _evaluate_prop_inner(value: Variant, reactive: bool) -> Variant:
	if value == null or not (value is Array or value is Dictionary):
		return value
	if OpenUIValues.is_reactive_assign(value):
		return value if reactive else _read_state(value["target"])
	if OpenUIValues.is_ast(value):
		if value.get("k") == "StateRef" and reactive:
			return {"__reactive": "assign", "target": str(value.get("n", "")), "expr": {"k": "StateRef", "n": "$value"}}
		var result: Variant = evaluate(value, true)
		if OpenUIValues.is_element(result):
			return evaluate_element(result, _active_errors)
		if result is Array:
			var mapped: Array = []
			for item in result:
				mapped.append(evaluate_element(item, _active_errors) if OpenUIValues.is_element(item) else item)
			return mapped
		if OpenUIValues.is_reactive_assign(result) and not reactive:
			return _read_state(result["target"])
		return result
	if value is Array:
		var out: Array = []
		for v in value:
			out.append(_evaluate_prop_value(v, reactive))
		return out
	if OpenUIValues.is_element(value):
		return evaluate_element(value, _active_errors)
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
