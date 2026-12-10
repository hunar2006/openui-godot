class_name OpenUIQueryManager
extends RefCounted
## Runs Query() and Mutation() statements through a tool handler you provide.
##
## The handler is `func(tool: String, args: Dictionary) -> Variant`. It may
## return the result directly, or a Signal that emits the result later (use
## an `await`-able function). Without a handler, queries show their defaults
## and mutations report an error.

signal updated

var handler: Callable
## statementId -> {"key": String, "data": Variant, "loading": bool}
var _queries: Dictionary = {}
## statementId -> {"status", "data", "error"}
var _mutations: Dictionary = {}
var _timers: Dictionary = {}


func clear() -> void:
	_queries.clear()
	_mutations.clear()
	_timers.clear()


## Result of a Query statement, or [param defaults] until data arrives.
func query_result(id: String, defaults: Variant) -> Variant:
	var q: Dictionary = _queries.get(id, {})
	return q["data"] if q.has("data") else defaults


func mutation_result(id: String) -> Dictionary:
	return _mutations.get(id, {"status": "idle", "data": null, "error": null})


## Starts or refreshes queries whose tool or args changed. Called on render.
func sync(queries: Array, evaluator: OpenUIEvaluator, complete: bool) -> void:
	if not handler.is_valid():
		return
	for q in queries:
		if q.get("waitFor") is Array and not complete:
			continue
		var tool: Variant = evaluator.evaluate(q["toolAST"]) if q.get("toolAST") is Dictionary else null
		if not tool is String:
			continue
		var args: Variant = evaluator.evaluate(q["argsAST"]) if q.get("argsAST") is Dictionary else {}
		var key: String = str(tool) + "|" + JSON.stringify(args)
		var entry: Dictionary = _queries.get(q["statementId"], {})
		if entry.get("key") == key:
			continue
		entry["key"] = key
		_queries[q["statementId"]] = entry
		_fetch(q["statementId"], tool, args if args is Dictionary else {})
		var refresh: Variant = evaluator.evaluate(q["refreshAST"]) if q.get("refreshAST") is Dictionary else null
		_timers[q["statementId"]] = float(refresh) if OpenUIValues.is_number(refresh) and refresh > 0 else 0.0


## Re-fetches queries (the @Run(query) step).
func invalidate(ids: Array) -> void:
	for id in ids:
		if _queries.has(id):
			_queries[id].erase("key")
	updated.emit()


## Runs a mutation (the @Run(mutation) step). Returns false on failure.
func fire_mutation(id: String, tool: String, args: Dictionary) -> bool:
	_mutations[id] = {"status": "loading", "data": null, "error": null}
	updated.emit()
	if not handler.is_valid():
		_mutations[id] = {"status": "error", "data": null, "error": "No tool handler for " + tool}
		updated.emit()
		return false
	var result: Variant = handler.call(tool, args)
	if result is Signal:
		result = await result
	var ok: bool = not (result is Dictionary and result.has("error") and result["error"] != null)
	_mutations[id] = {"status": "success" if ok else "error", "data": result if ok else null, "error": null if ok else str(result["error"])}
	updated.emit()
	return ok


## Seconds between automatic refreshes for a query, 0 for none.
func refresh_interval(id: String) -> float:
	return _timers.get(id, 0.0)


func _fetch(id: String, tool: String, args: Dictionary) -> void:
	var key: Variant = _queries[id].get("key")
	var result: Variant = handler.call(tool, args)
	if result is Signal:
		result = await result
	if _queries.has(id) and _queries[id].get("key") == key:
		_queries[id]["data"] = result
		updated.emit()
