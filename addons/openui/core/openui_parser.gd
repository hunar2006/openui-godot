class_name OpenUIParser
extends RefCounted
## Parses complete OpenUI Lang text into a result Dictionary:
##
##   {"root": element or null, "meta": {"incomplete", "unresolved", "orphaned",
##    "statementCount", "errors"}, "stateDeclarations": {}, "queryStatements": [],
##    "mutationStatements": [], "rootExpression"?: AST}
##
## Port of lang-core's parse() and buildResult(). For streaming use
## OpenUIStreamParser, which caches finished statements between chunks.

const V = preload("openui_validation.gd")
const T = preload("openui_lexer.gd").T

## Compiled catalog: component name -> {"params": [...]}.
var catalog: Dictionary = {}
## Callable defs: builtins plus custom functions/actions.
var call_defs: Dictionary = {}
var root_name: String = ""


func _init(compiled: Dictionary = {}, root: String = "") -> void:
	catalog = compiled.get("components", {})
	call_defs = compiled.get("call_defs", OpenUIBuiltins.calls())
	root_name = root


## Builds a parser for a JSON schema shaped like lang-core's toJSONSchema().
static func from_json_schema(schema: Dictionary, root: String = "") -> OpenUIParser:
	return OpenUIParser.new(compile_schema(schema), root)


func parse(input: String) -> Dictionary:
	var trimmed := OpenUIStatements.preprocess(input)
	if trimmed == "":
		return empty_result(true)
	var closed := OpenUIStatements.auto_close(trimmed)
	var raw := OpenUIStatements.split(OpenUILexer.tokenize(closed["text"]))
	if raw.is_empty():
		return empty_result(closed["was_incomplete"])
	var stmt_map := {}
	for s in raw:
		stmt_map[s["id"]] = classify(s, OpenUIExpressionParser.parse(s["tokens"]))
	return build_result(stmt_map, closed["was_incomplete"], stmt_map.size())


static func empty_result(incomplete: bool = true) -> Dictionary:
	return {
		"root": null,
		"meta": {"incomplete": incomplete, "unresolved": [], "orphaned": [], "statementCount": 0, "errors": []},
		"stateDeclarations": {},
		"queryStatements": [],
		"mutationStatements": [],
	}


## Wraps a raw statement and its AST into a typed statement record.
static func classify(raw: Dictionary, expr: Dictionary) -> Dictionary:
	if expr["k"] == "Comp" and (expr["name"] == "Query" or expr["name"] == "Mutation"):
		return {"kind": expr["name"].to_lower(), "id": raw["id"], "call": {"callee": expr["name"], "args": expr["args"]}, "expr": expr}
	if raw["id_type"] == T.STATE_VAR:
		return {"kind": "state", "id": raw["id"], "init": expr}
	return {"kind": "value", "id": raw["id"], "expr": expr}


static func stmt_expr(stmt: Dictionary) -> Dictionary:
	return stmt["init"] if stmt["kind"] == "state" else stmt["expr"]


func new_context(stmt_map: Dictionary, partial: bool) -> OpenUIMaterializeContext:
	var ctx := OpenUIMaterializeContext.new()
	ctx.cat = catalog
	ctx.has_catalog = true
	ctx.call_defs = call_defs
	ctx.partial = partial
	for id in stmt_map:
		ctx.syms[id] = stmt_expr(stmt_map[id])
	return ctx


func _pick_entry(stmt_map: Dictionary) -> Dictionary:
	if stmt_map.has("root"):
		return {"id": "root", "fallback": false}
	for stmt in stmt_map.values():
		if stmt["kind"] == "value" and OpenUIAst.is_component_call(stmt["expr"]) and stmt["expr"]["name"] == root_name:
			return {"id": stmt["id"], "fallback": true}
	return {}


## Gives every component call a stable id: the statement id for the call that
## is the whole statement, "id.N" for calls nested inside it. The same walk
## records the names the statement refers to: "_state_refs" ($variables),
## "_refs" (statements) and "_loop_vars" (@Each variables).
static func stamp_component_ids(stmt: Dictionary) -> void:
	if stmt.get("_stamped", false):
		return
	stmt["_stamped"] = true
	var expr := stmt_expr(stmt)
	var id: String = stmt["id"]
	var counter := [0]
	var state_refs := {}
	var refs := {}
	var loop_vars := {}
	stmt["_state_refs"] = state_refs
	stmt["_refs"] = refs
	stmt["_loop_vars"] = loop_vars
	OpenUIAst.walk(expr, func(node: Dictionary) -> void:
		if node["k"] == "StateRef":
			state_refs[node["n"]] = true
		elif node["k"] == "Ref":
			refs[node["n"]] = true
		elif node["k"] == "Comp" and node["name"] == "Each" and node["args"].size() >= 3:
			var loop_var: Dictionary = node["args"][1]
			if loop_var["k"] == "Ref" or loop_var["k"] == "Str":
				loop_vars[loop_var.get("n", loop_var.get("v"))] = true
		if OpenUIAst.is_component_call(node):
			if is_same(node, expr):
				node["componentId"] = id
			else:
				node["componentId"] = "%s.%d" % [id, counter[0]]
				counter[0] += 1)


## Copies newly materialized values that later results of the same stream can
## use unchanged from `ctx` into `reusable`. A value qualifies when it and
## everything it refers to come from `completed` statements, resolved fully and
## raised no errors, so reusing it skips nothing that has to be reported again.
static func _keep_reusable(stmt_map: Dictionary, completed: Dictionary, ctx: OpenUIMaterializeContext, reusable: Dictionary) -> void:
	var rejected := {}
	for err in ctx.errors:
		rejected[err.get("statementId", "")] = true
	# Values that did not resolve fully are never memoized, and the memo lists
	# dependencies before their dependents.
	for key in ctx.memo.keys().slice(reusable.size()):
		var id: String = key.get_slice(":", 1)
		var ok := not rejected.has(id) and _is_completed(id, stmt_map, completed)
		if ok:
			var loop_vars: Dictionary = stmt_map[id]["_loop_vars"]
			for dep in stmt_map[id]["_refs"]:
				if loop_vars.has(dep) and not stmt_map.has(dep):
					continue
				# A loop variable named like a statement is ambiguous: skip it.
				if loop_vars.has(dep) or rejected.has(dep) or not _is_completed(dep, stmt_map, completed):
					ok = false
					break
		if ok:
			reusable[key] = ctx.memo[key]
		else:
			rejected[id] = true


static func _is_completed(id: String, stmt_map: Dictionary, completed: Dictionary) -> bool:
	return completed.has(id) and is_same(completed[id], stmt_map[id])


## A reused value does not visit the statements it refers to, so mark them as
## reached here.
static func _reach_reused(stmt_map: Dictionary, unreached: Dictionary, reused: Dictionary) -> void:
	var todo: Array = []
	for key in reused:
		var id: String = key.get_slice(":", 1)
		if not unreached.has(id):
			todo.append(id)
	while not todo.is_empty() and not unreached.is_empty():
		var stmt: Dictionary = stmt_map[todo.pop_back()]
		for dep in stmt["_refs"]:
			if not stmt["_loop_vars"].has(dep) and unreached.erase(dep):
				todo.append(dep)


## Builds the parse result for a statement map. A stream passes its finished
## statements as `completed` and the same `reusable` Dictionary for every call
## with the same `was_incomplete`, until one of those statements changes.
func build_result(stmt_map: Dictionary, was_incomplete: bool, stmt_count: int, partial_ref: Dictionary = {}, completed: Dictionary = {}, reusable: Dictionary = {}) -> Dictionary:
	var entry := _pick_entry(stmt_map)
	var entry_id: Variant = entry.get("id")
	for stmt in stmt_map.values():
		stamp_component_ids(stmt)
	var ctx := new_context(stmt_map, was_incomplete)
	ctx.memo = reusable.duplicate()
	for id in stmt_map:
		if entry_id != null and id == entry_id:
			continue
		if stmt_map[id]["kind"] == "value":
			ctx.unreached[id] = true
	ctx.current_statement_id = entry_id

	var root: Variant = null
	var root_expression: Variant = null
	if entry_id != null:
		var value: Variant = OpenUIMaterializer.materialize_value(ctx.syms[entry_id], ctx)
		if OpenUIValues.is_element(value):
			root = OpenUIMaterializer.with_statement_id(value, entry_id)
		elif OpenUIValues.is_ast(value) and _contains_component(value):
			root_expression = value

	var extracted := _extract_statements(stmt_map.values(), ctx, partial_ref)

	_reach_reused(stmt_map, ctx.unreached, reusable)
	if not completed.is_empty():
		_keep_reusable(stmt_map, completed, ctx, reusable)

	ctx.current_statement_id = entry_id
	if entry_id == null:
		V.push_issue(ctx, root_name, "", {"code": "no-root", "reason": "missing"})
	elif root == null and root_expression == null and not _resolves_to_component(ctx.syms[entry_id], ctx.syms):
		V.push_issue(ctx, root_name, "", {"code": "no-root", "reason": "not-component"})
	elif entry["fallback"]:
		V.push_issue(ctx, root_name, "", {"code": "no-root", "reason": "fallback" if root != null else "missing"})

	var result := {
		"root": root,
		"meta": {
			"incomplete": was_incomplete,
			"unresolved": ctx.unres,
			"orphaned": ctx.unreached.keys() if entry_id != null else [],
			"statementCount": stmt_count,
			"errors": ctx.errors,
		},
		"stateDeclarations": extracted["stateDeclarations"],
		"queryStatements": extracted["queryStatements"],
		"mutationStatements": extracted["mutationStatements"],
	}
	if root_expression != null:
		result["rootExpression"] = root_expression
	return result


static func _contains_component(node: Dictionary) -> bool:
	var found := [false]
	OpenUIAst.walk(node, func(n: Dictionary) -> void:
		if OpenUIAst.is_component_call(n):
			found[0] = true)
	return found[0]


static func _resolves_to_component(node: Variant, syms: Dictionary) -> bool:
	var seen := {}
	while node is Dictionary and node["k"] == "Ref" and not seen.has(node["n"]):
		seen[node["n"]] = true
		node = syms.get(node["n"])
	return OpenUIAst.is_component_call(node)


static func collect_state_refs(node: Variant) -> Array:
	if not OpenUIValues.is_ast(node):
		return []
	var refs := {}
	OpenUIAst.walk(node, func(n: Dictionary) -> void:
		if n["k"] == "StateRef":
			refs[n["n"]] = true)
	return refs.keys()


static func _collect_query_reads(nodes: Array) -> Array:
	var reads := {}
	for node in nodes:
		if node == null:
			continue
		OpenUIAst.walk(node, func(n: Dictionary) -> void:
			if n["k"] == "RuntimeRef" and n["refType"] == "query":
				reads[n["n"]] = true)
	return reads.keys()


static func _find_query_cycles(queries: Array) -> Array:
	var order := {}
	var reads := {}
	for i in queries.size():
		order[queries[i]["statementId"]] = i
		reads[queries[i]["statementId"]] = queries[i].get("waitFor", [])
	var done := {}
	var cycles: Array = []
	# Walk an explicit stack. Long chains need no recursive Callable, and
	# each back edge reports its cycle in declaration order.
	for start in reads:
		if done.has(start):
			continue
		var path: Array = [start]
		var positions := {start: 0}
		var next_dep := {start: 0}
		while not path.is_empty():
			var id: String = path.back()
			var index: int = next_dep[id]
			if index >= reads[id].size():
				path.pop_back()
				positions.erase(id)
				done[id] = true
				continue
			next_dep[id] = index + 1
			var dep: String = reads[id][index]
			if positions.has(dep):
				var cycle := path.slice(positions[dep])
				cycle.sort_custom(func(a: String, b: String) -> bool: return order[a] < order[b])
				cycles.append(cycle)
			elif reads.has(dep) and not done.has(dep):
				positions[dep] = path.size()
				next_dep[dep] = 0
				path.append(dep)
	return cycles


func _state_default(value: Variant, declared: Dictionary) -> Variant:
	if OpenUIValues.is_ast(value):
		if not _only_builtin_functions(value):
			return null
		var ev := OpenUIEvaluator.new()
		ev.get_state = func(n: String) -> Variant: return declared.get(n)
		ev.resolve_ref = func(_n: String) -> Variant: return null
		return ev.evaluate(value)
	if value is Array:
		var out: Array = []
		for item in value:
			out.append(_state_default(item, declared))
		return out
	if value is Dictionary and not OpenUIValues.is_element(value):
		var obj := {}
		for k in value:
			obj[k] = _state_default(value[k], declared)
		return obj
	return value


func _only_builtin_functions(node: Dictionary) -> bool:
	var ok := [true]
	OpenUIAst.walk(node, func(n: Dictionary) -> void:
		if n["k"] == "Comp":
			var def: Variant = OpenUIBuiltins.calls().get(n["name"])
			if def == null or def["kind"] != "function":
				ok[0] = false)
	return ok[0]


func _extract_statements(stmts: Array, ctx: OpenUIMaterializeContext, partial_ref: Dictionary) -> Dictionary:
	var state := {}
	var queries: Array = []
	var mutations: Array = []
	for stmt in stmts:
		match stmt["kind"]:
			"state":
				state[stmt["id"]] = _state_default(OpenUIMaterializer.materialize_value(stmt["init"], ctx), state)
			"query", "mutation":
				var args: Array = ctx.with_statement(stmt["id"], func() -> Array:
					var out: Array = []
					for a in stmt["call"]["args"]:
						out.append(OpenUIMaterializer.materialize_expr(a, ctx))
					return out)
				if stmt["kind"] == "query":
					var info := {
						"statementId": stmt["id"],
						"toolAST": args[0] if args.size() > 0 else null,
						"argsAST": args[1] if args.size() > 1 else null,
						"defaultsAST": args[2] if args.size() > 2 else null,
						"refreshAST": args[3] if args.size() > 3 else null,
						"complete": true,
					}
					var deps := collect_state_refs(args[1] if args.size() > 1 else null)
					if not deps.is_empty():
						info["deps"] = deps
					var wait_for := _collect_query_reads(args.slice(0, 2))
					if not wait_for.is_empty():
						info["waitFor"] = wait_for
					queries.append(info)
				else:
					mutations.append({
						"statementId": stmt["id"],
						"toolAST": args[0] if args.size() > 0 else null,
						"argsAST": args[1] if args.size() > 1 else null,
					})
	for cycle in _find_query_cycles(queries):
		ctx.with_statement(cycle[0], func() -> void:
			V.push_issue(ctx, "Query", "", {"code": "query-cycle", "cycle": cycle}))
	for stmt in stmts:
		for dep in stmt["_state_refs"]:
			if not partial_ref.is_empty() and dep == partial_ref["name"] and partial_ref["ids"].has(stmt["id"]):
				continue
			if not state.has(dep):
				state[dep] = null
	return {"stateDeclarations": state, "queryStatements": queries, "mutationStatements": mutations}


# ---------------------------------------------------------------------------
# Schema compilation
# ---------------------------------------------------------------------------

## Compiles a library JSON schema ({"properties", "$defs", "functions"?,
## "actions"?}) into {"components": {name: {"params": [...]}}, "call_defs": {...}}.
static func compile_schema(schema: Dictionary) -> Dictionary:
	var defs_all: Dictionary = schema.get("$defs", {})
	var components: Variant = schema["properties"].keys() if schema.get("properties") is Dictionary else null
	var data_defs := {}
	var action_names := {"ActionExpression": true, "OpenUrl": true, "ToAssistant": true}
	for a in schema.get("actions", {}):
		action_names[a] = true
	var schema_re := RegEx.create_from_string("^__schema\\d+$")
	for name in defs_all:
		if schema_re.search(name) != null:
			continue
		var is_data: bool = (not components.has(name)) if components != null else action_names.has(name)
		if is_data:
			data_defs["#/$defs/" + name] = defs_all[name]
	var out := {}
	for name in defs_all:
		if (not components.has(name)) if components != null else data_defs.has("#/$defs/" + name):
			continue
		out[name] = {"params": compile_params(defs_all[name], data_defs)}
	var call_defs := OpenUIBuiltins.calls().duplicate()
	for name in schema.get("functions", {}):
		call_defs[name] = {"kind": "function", "params": compile_params(schema["functions"][name]["params"], data_defs)}
	for name in schema.get("actions", {}):
		call_defs[name] = {"kind": "action", "params": compile_params(schema["actions"][name]["params"], data_defs)}
	return {"components": out, "call_defs": call_defs}


static func compile_params(def: Dictionary, data_defs: Dictionary) -> Array:
	var properties: Dictionary = def.get("properties", {})
	var required: Array = def.get("required", [])
	var params: Array = []
	for key in properties:
		var s: Variant = inline_data_refs(properties[key], data_defs, {}) if not data_defs.is_empty() else properties[key]
		var p := {"name": key, "required": required.has(key), "schema": s}
		var d: Variant = V.schema_default(s)
		if not V.is_undefined(d):
			p["default"] = d
		params.append(p)
	return params


## Replaces $refs to non component $defs (like ActionExpression) with their body.
static func inline_data_refs(node: Variant, defs: Dictionary, inlining: Dictionary) -> Variant:
	if node is Array:
		var arr: Array = []
		for v in node:
			arr.append(inline_data_refs(v, defs, inlining))
		return arr
	if not (node is Dictionary):
		return node
	var ref: Variant = node.get("$ref")
	if ref is String:
		if not defs.has(ref) or inlining.has(ref):
			return node
		var next := inlining.duplicate()
		next[ref] = true
		var body: Dictionary = inline_data_refs(defs[ref], defs, next)
		var merged := body.duplicate()
		for k in node:
			if k != "$ref":
				merged[k] = node[k]
		return merged
	var copy := {}
	for k in node:
		copy[k] = inline_data_refs(node[k], defs, inlining)
	return copy
