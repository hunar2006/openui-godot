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
var mutation_handler: Callable
## statementId -> {"key": String, "data": Variant, "status": String, "error": Variant}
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
	if not complete or not handler.is_valid():
		return
	var pending := {}
	for q in queries:
		pending[q["statementId"]] = q
	for id in _queries.keys():
		if not pending.has(id):
			_queries.erase(id)
			_timers.erase(id)

	# Resolve forward dependencies before evaluating their consumers. A cycle
	# makes no progress. A pending signal schedules another render on arrival.
	var ready := {}
	while not pending.is_empty():
		var before := pending.size()
		for id in pending.keys():
			var q: Dictionary = pending[id]
			if not ready.has_all(q.get("waitFor", [])):
				continue
			pending.erase(id)
			_sync_query(id, q, evaluator)
			if _queries.has(id) and _queries[id].get("status") == "success":
				ready[id] = true
		if pending.size() == before:
			break


func _sync_query(id: String, query: Dictionary, evaluator: OpenUIEvaluator) -> void:
	var tool: Variant = evaluator.evaluate(query["toolAST"]) if query.get("toolAST") is Dictionary else null
	if not tool is String or tool.is_empty():
		_queries.erase(id)
		_timers.erase(id)
		return
	var args: Variant = evaluator.evaluate(query["argsAST"]) if query.get("argsAST") is Dictionary else {}
	var refresh: Variant = evaluator.evaluate(query["refreshAST"]) if query.get("refreshAST") is Dictionary else null
	_timers[id] = float(refresh) if OpenUIValues.is_number(refresh) and refresh > 0 else 0.0
	var key: String = tool + "|" + JSON.stringify(args)
	var entry: Dictionary = _queries.get(id, {})
	if entry.get("key") == key:
		return
	var request := {"key": key, "status": "loading", "error": null}
	if not entry.has("key") and entry.has("data"):
		request["data"] = entry["data"]
	_queries[id] = request
	_fetch(id, request, tool, args if args is Dictionary else {})


func query_status(id: String) -> Dictionary:
	var entry: Dictionary = _queries.get(id, {})
	return {"status": entry.get("status", "idle"), "error": entry.get("error")}


## Re-fetches queries (the @Run(query) step).
func invalidate(ids: Array) -> void:
	for id in ids:
		if _queries.has(id):
			_queries[id].erase("key")
	updated.emit()


## Runs a mutation (the @Run(mutation) step). Returns false on failure.
func fire_mutation(id: String, tool: String, args: Dictionary) -> bool:
	var request := {"status": "loading", "data": null, "error": null}
	_mutations[id] = request
	updated.emit()
	var run := mutation_handler if mutation_handler.is_valid() else handler
	if not run.is_valid():
		_mutations[id] = {"status": "error", "data": null, "error": "No tool handler for " + tool}
		updated.emit()
		return false
	var result: Variant = await run.call(tool, args)
	if not is_same(_mutations.get(id), request):
		return false
	var ok: bool = not (result is Dictionary and result.has("error") and result["error"] != null)
	_mutations[id] = {"status": "success" if ok else "error", "data": result if ok else null, "error": null if ok else str(result["error"])}
	updated.emit()
	return ok


## Seconds between automatic refreshes for a query, 0 for none.
func refresh_interval(id: String) -> float:
	if _queries.has(id) and _queries[id].get("status") == "loading":
		return 0.0
	return _timers.get(id, 0.0)


func _fetch(id: String, request: Dictionary, tool: String, args: Dictionary) -> void:
	var result: Variant = await handler.call(tool, args)
	if not is_same(_queries.get(id), request) or not request.has("key"):
		return
	if result is Dictionary and result.get("error") != null:
		request["status"] = "error"
		request["error"] = str(result["error"])
	else:
		request["status"] = "success"
		request["data"] = result
	updated.emit()
