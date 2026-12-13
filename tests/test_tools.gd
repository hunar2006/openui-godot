extends RefCounted
## Check tool ordering through a rendering session, including stale replies.

signal old_result(data: Dictionary)
signal current_result(data: Dictionary)


func run(t: Object) -> void:
	var ui := OpenUIRenderer.new()
	(t as SceneTree).root.add_child(ui)
	var calls: Array[String] = []
	ui.tool_handler = func(tool: String, args: Dictionary) -> Variant:
		if tool == "detail":
			calls.append("detail:" + str(args.get("id")))
			return {"title": "Found"}
		calls.append(tool)
		return old_result if calls.size() == 1 else current_result
	var source := 'root = TextContent(detail.title)\ndetail = Query("detail", {id: list.id}, {title: "Waiting"})\nlist = Query("list", {}, {id: "default"})'
	ui.set_text(source)
	ui.render_now()
	t.check(calls.is_empty(), "a streamed tool call does not run before completion")
	ui.finish()
	ui.render_now()
	t.check(calls == ["list"], "dependent query waits instead of sending default arguments")
	t.check(ui.get_query_status("list").status == "loading", "pending query exposes loading status")
	ui.clear()
	ui.set_text(source, true)
	ui.render_now()
	old_result.emit({"id": "old"})
	ui.render_now()
	t.check(calls == ["list", "list"], "old reply cannot complete a new turn with the same arguments")
	current_result.emit({"id": "new"})
	ui.render_now()
	t.check(calls == ["list", "list", "detail:new"], "forward dependency uses the current reply once")
	t.check(ui.get_query_status("detail").status == "success", "dependent query completed")
	ui.clear()
	ui.set_text('root = TextContent(a.name)\na = Query("a", {id: b.id})\nb = Query("b", {id: a.id})', true)
	ui.render_now()
	var errors: Array = ui.get_result()["meta"]["errors"]
	t.check(errors.any(func(e: Dictionary) -> bool: return e.code == "query-cycle") and calls.size() == 3,
			"cycles are reported and neither tool is called", str(errors))
	ui.clear()
	ui.tool_handler = func(tool: String, _args: Dictionary) -> Variant:
		calls.append(tool)
		return {"error": "Busy"}
	ui.set_text(source, true)
	ui.render_now()
	t.check(calls.size() == 4 and calls.back() == "list" and ui.get_query_status("list") == {"status": "error", "error": "Busy"},
			"failed query reports its error and does not start dependent tools")
	ui.free()
