class_name OpenUIMaterializer
extends RefCounted
## Turns statement ASTs into the element tree a renderer draws. Port of
## lang-core's materialize.ts: references are resolved (forward references
## included), unresolved ones are dropped, positional arguments are mapped to
## named props in schema order and validated, and anything that needs runtime
## state stays as an AST node for the evaluator.

const V = preload("openui_validation.gd")


static func contains_dynamic(v: Variant) -> bool:
	if v == null:
		return false
	if OpenUIValues.is_ast(v):
		return true
	if v is Array:
		for item in v:
			if contains_dynamic(item):
				return true
		return false
	if OpenUIValues.is_element(v):
		if v.has("hasDynamicProps"):
			return v["hasDynamicProps"]
		for p in v["props"].values():
			if contains_dynamic(p):
				return true
		return false
	if v is Dictionary:
		if v.get("steps") is Array:
			return true
		for item in v.values():
			if contains_dynamic(item):
				return true
	return false


static func with_statement_id(el: Dictionary, id: String) -> Dictionary:
	if not el.has("statementId") or OpenUIValues.str_is(el["statementId"], id):
		el["statementId"] = id
		return el
	var copy := el.duplicate()
	copy["statementId"] = id
	return copy


static func _resolve_ref(name: String, ctx: OpenUIMaterializeContext, mode: String) -> Variant:
	if ctx.visited.has(name) or not ctx.syms.has(name):
		ctx.unres.append(name)
		return {"k": "Ph", "n": name} if mode == "expr" else null
	var target: Dictionary = ctx.syms[name]
	ctx.unreached.erase(name)
	if target["k"] == "Comp" and OpenUIBuiltins.is_reserved(target["name"]):
		return {"k": "RuntimeRef", "n": name, "refType": "mutation" if target["name"] == "Mutation" else "query"}
	var key := mode + ":" + name
	if ctx.memo.has(key):
		return ctx.memo[key]
	ctx.visited[name] = true
	var result: Variant = ctx.with_statement(name, func() -> Variant:
		var before := ctx.unres.size()
		var value: Variant = materialize_value(target, ctx) if mode == "value" else materialize_expr(target, ctx)
		if mode == "value" and OpenUIValues.is_element(value):
			value = with_statement_id(value, name)
		if ctx.unres.size() == before:
			ctx.memo[key] = value
		return value)
	ctx.visited.erase(name)
	return result


static func name_args(args: Array, params: Array) -> Dictionary:
	var named := {}
	for i in mini(params.size(), args.size()):
		named[params[i]["name"]] = args[i]
	return named


static func _map_call_args(name: String, args: Array, def: Dictionary, ctx: OpenUIMaterializeContext) -> Variant:
	var params: Array = def["params"]
	if args.size() > params.size():
		V.push_issue(ctx, name, "", {"code": "excess-args", "declared": params.size(), "got": args.size()})
	var mapped := name_args(args, params)
	var invalid := false
	var errors_before := ctx.errors.size()
	for p in params:
		var pname: String = p["name"]
		var lit: Array = OpenUIAst.literal_value(mapped[pname]) if mapped.has(pname) else [V.UNDEFINED]
		if lit.is_empty():
			continue
		var value: Variant = lit[0]
		if value == null or V.is_undefined(value):
			if not p["required"] or not V.is_undefined(p.get("default", V.UNDEFINED)):
				continue
			V.push_issue(ctx, name, "/" + pname, {
				"code": "null-required" if mapped.has(pname) else "missing-required",
				"signature": V.params_signature(name, params),
			})
			invalid = true
			continue
		var next: Variant = V.validate(value, p.get("schema"), name, "/" + pname, ctx)
		if V.is_invalid(next):
			next = V.resolve_invalid(p["required"], p.get("default", V.UNDEFINED))
		if V.is_invalid(next):
			invalid = true
		elif V.is_undefined(next):
			mapped.erase(pname)
		elif not V.same(next, value):
			mapped[pname] = OpenUIAst.to_literal(next)
	if def["kind"] == "action" and ctx.errors.size() > errors_before:
		invalid = true
	return null if invalid else mapped


static func _materialize_call(node: Dictionary, ctx: OpenUIMaterializeContext, scoped: Dictionary) -> Dictionary:
	var args: Array = []
	for a in node["args"]:
		args.append(_expr(a, ctx, scoped))
	var def: Variant = ctx.call_defs.get(node["name"])
	var copy := node.duplicate()
	copy["args"] = args
	if def == null or def.get("lazy", false):
		return copy
	var mapped: Variant = name_args(args, def["params"]) if def.get("builtin", false) else _map_call_args(node["name"], args, def, ctx)
	if mapped != null:
		copy["mappedProps"] = mapped
		return copy
	if def["kind"] == "action":
		return {"k": "Comp", "name": "Action", "args": [{"k": "Arr", "els": []}]}
	return {"k": "Null"}


static func _materialize_lazy(node: Dictionary, ctx: OpenUIMaterializeContext, scoped: Dictionary) -> Variant:
	var def: Variant = ctx.call_defs.get(node["name"])
	if def == null or def["kind"] != "function" or not def.get("lazy", false) or node["args"].size() < 3:
		return null
	var var_arg: Dictionary = node["args"][1]
	var var_name: Variant = var_arg["n"] if var_arg["k"] == "Ref" else (var_arg["v"] if var_arg["k"] == "Str" else null)
	if var_name == null or String(var_name) == "":
		return null
	var next_scoped := scoped.duplicate()
	next_scoped[var_name] = true
	var args: Array = []
	for i in node["args"].size():
		args.append(node["args"][i] if i == 1 else _expr(node["args"][i], ctx, next_scoped))
	var copy := node.duplicate()
	copy["args"] = args
	return copy


static func materialize_expr(node: Dictionary, ctx: OpenUIMaterializeContext) -> Dictionary:
	return _expr(node, ctx, {})


static func _expr(node: Dictionary, ctx: OpenUIMaterializeContext, scoped: Dictionary) -> Dictionary:
	match node["k"]:
		"Ref":
			return node if scoped.has(node["n"]) else _resolve_ref(node["n"], ctx, "expr")
		"Ph":
			return node
		"Comp":
			var name: String = node["name"]
			if node.get("fn", false) and not ctx.is_runtime_call(name):
				V.push_issue(ctx, name, "", {"code": "unknown-function"})
				return {"k": "Null"}
			var lazy: Variant = _materialize_lazy(node, ctx, scoped)
			if lazy != null:
				return lazy
			if ctx.is_runtime_call(name):
				return _materialize_call(node, ctx, scoped)
			var args: Array = []
			for a in node["args"]:
				args.append(_expr(a, ctx, scoped))
			var copy := node.duplicate()
			copy["args"] = args
			if ctx.cat.has(name):
				var params: Array = ctx.cat[name]["params"]
				var mapped := {}
				for i in mini(params.size(), args.size()):
					mapped[params[i]["name"]] = args[i]
				copy["mappedProps"] = mapped
				return copy
			V.push_issue(ctx, name, "", {"code": "unknown-component", "available": ctx.cat.keys() if ctx.has_catalog else null})
			return copy
		"Arr":
			var els: Array = []
			for e in node["els"]:
				els.append(_expr(e, ctx, scoped))
			return {"k": "Arr", "els": els}
		"Obj":
			var entries: Array = []
			for entry in node["entries"]:
				entries.append([entry[0], _expr(entry[1], ctx, scoped)])
			return {"k": "Obj", "entries": entries}
		"BinOp":
			return {"k": "BinOp", "op": node["op"], "left": _expr(node["left"], ctx, scoped), "right": _expr(node["right"], ctx, scoped)}
		"UnaryOp":
			return {"k": "UnaryOp", "op": node["op"], "operand": _expr(node["operand"], ctx, scoped)}
		"Ternary":
			return {"k": "Ternary", "cond": _expr(node["cond"], ctx, scoped), "then": _expr(node["then"], ctx, scoped), "else": _expr(node["else"], ctx, scoped)}
		"Member":
			return {"k": "Member", "obj": _expr(node["obj"], ctx, scoped), "field": node["field"]}
		"Index":
			return {"k": "Index", "obj": _expr(node["obj"], ctx, scoped), "index": _expr(node["index"], ctx, scoped)}
		"Assign":
			return {"k": "Assign", "target": node["target"], "value": _expr(node["value"], ctx, scoped)}
	return node


static func materialize_value(node: Dictionary, ctx: OpenUIMaterializeContext) -> Variant:
	match node["k"]:
		"Ref":
			return _resolve_ref(node["n"], ctx, "value")
		"Str", "Num", "Bool":
			return node["v"]
		"Null", "Ph":
			return null
		"Arr":
			var items: Array = []
			for e in node["els"]:
				if e["k"] == "Ph":
					continue
				var value: Variant = materialize_value(e, ctx)
				if value == null and (e["k"] == "Comp" or e["k"] == "Ref"):
					continue
				items.append(value)
			return items
		"Obj":
			var o := {}
			for entry in node["entries"]:
				o[entry[0]] = materialize_value(entry[1], ctx)
			return o
		"Comp":
			return _materialize_component(node, ctx)
	if OpenUIValues.is_runtime_expr(node):
		return materialize_expr(node, ctx)
	return node


static func _materialize_component(node: Dictionary, ctx: OpenUIMaterializeContext) -> Variant:
	var name: String = node["name"]
	var args: Array = node["args"]
	if node.get("fn", false) and not ctx.is_runtime_call(name):
		V.push_issue(ctx, name, "", {"code": "unknown-function"})
		return null
	if OpenUIBuiltins.is_reserved(name):
		V.push_issue(ctx, name, "", {"code": "inline-reserved"})
		return null
	if ctx.is_runtime_call(name):
		var lazy: Variant = _materialize_lazy(node, ctx, {})
		if lazy != null:
			return lazy
		return _materialize_call(node, ctx, {})
	if not ctx.cat.has(name):
		V.push_issue(ctx, name, "", {"code": "unknown-component", "available": ctx.cat.keys() if ctx.has_catalog else null})
		return null
	var params: Array = ctx.cat[name]["params"]
	var props := {}
	var drop := false
	for i in mini(params.size(), args.size()):
		var param: Dictionary = params[i]
		var pname: String = param["name"]
		var value: Variant = materialize_value(args[i], ctx)
		props[pname] = value
		if not param.has("schema"):
			continue
		var next: Variant = V.validate(value, param["schema"], name, "/" + pname, ctx)
		if V.is_invalid(next):
			next = V.resolve_invalid(param["required"], param.get("default", V.UNDEFINED))
			if V.is_invalid(next):
				drop = true
			elif V.is_undefined(next):
				props.erase(pname)
		if not V.is_invalid(next) and not V.is_undefined(next):
			props[pname] = next
	if args.size() > params.size():
		V.push_issue(ctx, name, "", {"code": "excess-args", "declared": params.size(), "got": args.size()})
	var still_invalid: Array = []
	for p in params:
		if p["required"] and (not props.has(p["name"]) or props[p["name"]] == null):
			if not V.is_undefined(p.get("default", V.UNDEFINED)):
				props[p["name"]] = p["default"]
			else:
				still_invalid.append(p)
	if not still_invalid.is_empty():
		for p in still_invalid:
			V.push_issue(ctx, name, "/" + p["name"], {
				"code": "null-required" if props.has(p["name"]) else "missing-required",
				"signature": V.params_signature(name, params),
			})
		return null
	if drop:
		return null
	var dynamic := false
	for v in props.values():
		if contains_dynamic(v):
			dynamic = true
			break
	var el := {
		"type": "element",
		"typeName": name,
		"props": props,
		"partial": ctx.partial,
		"hasDynamicProps": dynamic,
	}
	if node.get("componentId") is String:
		el["componentId"] = node["componentId"]
	return el
