class_name OpenUIMaterializer
extends RefCounted
## Turns statement ASTs into the element tree a renderer draws. Port of
## lang-core's materialize.ts: references are resolved (forward references
## included), unresolved ones are dropped, positional arguments are mapped to
## named props in schema order and validated, and anything that needs runtime
## state stays as an AST node for the evaluator.

const V = preload("openui_validation.gd")


static func contains_dynamic(v: Variant, depth: int = 0) -> bool:
	if v == null or depth >= OpenUIMaterializeContext.MAX_DEPTH:
		return false
	if OpenUIValues.is_ast(v):
		return true
	if v is Array:
		for item in v:
			if contains_dynamic(item, depth + 1):
				return true
		return false
	if OpenUIValues.is_element(v):
		if v.has("hasDynamicProps"):
			return bool(v["hasDynamicProps"])
		for p in v["props"].values():
			if contains_dynamic(p, depth + 1):
				return true
		return false
	if v is Dictionary:
		if v.get("steps") is Array:
			return true
		for item in v.values():
			if contains_dynamic(item, depth + 1):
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
	var raw_args: Array = node["args"] if node.get("args") is Array else []
	var args: Array = []
	for a in raw_args:
		args.append(_expr(a, ctx, scoped) if a is Dictionary else {"k": "Null"})
	var name: String = str(node.get("name", ""))
	var def: Variant = ctx.call_defs.get(name)
	var copy := node.duplicate()
	copy["args"] = args
	if def == null or def.get("lazy", false):
		return copy
	var mapped: Variant = name_args(args, def["params"]) if def.get("builtin", false) else _map_call_args(name, args, def, ctx)
	if mapped != null:
		copy["mappedProps"] = mapped
		return copy
	if def["kind"] == "action":
		return {"k": "Comp", "name": "Action", "args": [{"k": "Arr", "els": []}]}
	return {"k": "Null"}


static func _materialize_lazy(node: Dictionary, ctx: OpenUIMaterializeContext, scoped: Dictionary) -> Variant:
	var name: String = str(node.get("name", ""))
	var raw_args: Variant = node.get("args")
	var def: Variant = ctx.call_defs.get(name)
	if def == null or def["kind"] != "function" or not def.get("lazy", false) or not (raw_args is Array) or (raw_args as Array).size() < 3:
		return null
	var var_arg: Variant = raw_args[1]
	if not (var_arg is Dictionary):
		return null
	var var_k: String = str(var_arg.get("k", ""))
	var var_name: Variant = var_arg.get("n") if var_k == "Ref" else (var_arg.get("v") if var_k == "Str" else null)
	if var_name == null or String(var_name) == "":
		return null
	var next_scoped := scoped.duplicate()
	next_scoped[var_name] = true
	var args: Array = []
	for i in (raw_args as Array).size():
		if i == 1:
			args.append(raw_args[i])
		else:
			var a: Variant = raw_args[i]
			args.append(_expr(a, ctx, next_scoped) if a is Dictionary else {"k": "Null"})
	var copy := node.duplicate()
	copy["args"] = args
	return copy


static func materialize_expr(node: Dictionary, ctx: OpenUIMaterializeContext) -> Dictionary:
	return _expr(node, ctx, {})


static func _expr(node: Dictionary, ctx: OpenUIMaterializeContext, scoped: Dictionary) -> Dictionary:
	if ctx.depth >= OpenUIMaterializeContext.MAX_DEPTH:
		return {"k": "Null"}
	ctx.depth += 1
	var out := _expr_inner(node, ctx, scoped)
	ctx.depth -= 1
	return out


static func _expr_inner(node: Dictionary, ctx: OpenUIMaterializeContext, scoped: Dictionary) -> Dictionary:
	match node.get("k", ""):
		"Ref":
			var ref_name: String = str(node.get("n", ""))
			return node if scoped.has(ref_name) else _resolve_ref(ref_name, ctx, "expr")
		"Ph":
			return node
		"Comp":
			var name: String = str(node.get("name", ""))
			if node.get("fn", false) and not ctx.is_runtime_call(name):
				V.push_issue(ctx, name, "", {"code": "unknown-function"})
				return {"k": "Null"}
			var lazy: Variant = _materialize_lazy(node, ctx, scoped)
			if lazy != null:
				return lazy
			if ctx.is_runtime_call(name):
				return _materialize_call(node, ctx, scoped)
			var raw_args: Array = node["args"] if node.get("args") is Array else []
			var args: Array = []
			for a in raw_args:
				args.append(_expr(a, ctx, scoped) if a is Dictionary else {"k": "Null"})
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
			if node.get("els") is Array:
				for e in node["els"]:
					els.append(_expr(e, ctx, scoped) if e is Dictionary else {"k": "Null"})
			return {"k": "Arr", "els": els}
		"Obj":
			var entries: Array = []
			if node.get("entries") is Array:
				for entry in node["entries"]:
					if entry is Array and entry.size() >= 2:
						entries.append([entry[0], _expr(entry[1], ctx, scoped) if entry[1] is Dictionary else {"k": "Null"}])
			return {"k": "Obj", "entries": entries}
		"BinOp":
			var left: Dictionary = _expr(node["left"], ctx, scoped) if node.get("left") is Dictionary else {"k": "Null"}
			var right: Dictionary = _expr(node["right"], ctx, scoped) if node.get("right") is Dictionary else {"k": "Null"}
			return {"k": "BinOp", "op": node.get("op", ""), "left": left, "right": right}
		"UnaryOp":
			var operand: Dictionary = _expr(node["operand"], ctx, scoped) if node.get("operand") is Dictionary else {"k": "Null"}
			return {"k": "UnaryOp", "op": node.get("op", ""), "operand": operand}
		"Ternary":
			var cond: Dictionary = _expr(node["cond"], ctx, scoped) if node.get("cond") is Dictionary else {"k": "Null"}
			var then_node: Dictionary = _expr(node["then"], ctx, scoped) if node.get("then") is Dictionary else {"k": "Null"}
			var else_node: Dictionary = _expr(node["else"], ctx, scoped) if node.get("else") is Dictionary else {"k": "Null"}
			return {"k": "Ternary", "cond": cond, "then": then_node, "else": else_node}
		"Member":
			var obj_node: Dictionary = _expr(node["obj"], ctx, scoped) if node.get("obj") is Dictionary else {"k": "Null"}
			return {"k": "Member", "obj": obj_node, "field": str(node.get("field", ""))}
		"Index":
			var obj_node: Dictionary = _expr(node["obj"], ctx, scoped) if node.get("obj") is Dictionary else {"k": "Null"}
			var idx_node: Dictionary = _expr(node["index"], ctx, scoped) if node.get("index") is Dictionary else {"k": "Null"}
			return {"k": "Index", "obj": obj_node, "index": idx_node}
		"Assign":
			var val_node: Dictionary = _expr(node["value"], ctx, scoped) if node.get("value") is Dictionary else {"k": "Null"}
			return {"k": "Assign", "target": str(node.get("target", "")), "value": val_node}
	return node


static func materialize_value(node: Dictionary, ctx: OpenUIMaterializeContext) -> Variant:
	if ctx.depth >= OpenUIMaterializeContext.MAX_DEPTH:
		return null
	ctx.depth += 1
	var out: Variant = _materialize_value_inner(node, ctx)
	ctx.depth -= 1
	return out


static func _materialize_value_inner(node: Dictionary, ctx: OpenUIMaterializeContext) -> Variant:
	match node.get("k", ""):
		"Ref":
			return _resolve_ref(str(node.get("n", "")), ctx, "value")
		"Str", "Num", "Bool":
			return node.get("v")
		"Null", "Ph":
			return null
		"Arr":
			var items: Array = []
			if node.get("els") is Array:
				for e in node["els"]:
					if not (e is Dictionary):
						continue
					var ek: String = str(e.get("k", ""))
					if ek == "Ph":
						continue
					var value: Variant = materialize_value(e, ctx)
					if value == null and (ek == "Comp" or ek == "Ref"):
						continue
					items.append(value)
			return items
		"Obj":
			var o := {}
			if node.get("entries") is Array:
				for entry in node["entries"]:
					if entry is Array and entry.size() >= 2:
						o[entry[0]] = materialize_value(entry[1], ctx) if entry[1] is Dictionary else null
			return o
		"Comp":
			return _materialize_component(node, ctx)
	if OpenUIValues.is_runtime_expr(node):
		return materialize_expr(node, ctx)
	return node


static func _materialize_component(node: Dictionary, ctx: OpenUIMaterializeContext) -> Variant:
	var name: String = str(node.get("name", ""))
	var args: Array = node["args"] if node.get("args") is Array else []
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
