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
	ui.clear()
	ui.set_text(source, true)
	ui.render_now()
	old_result.emit({"id": "old"})
	ui.render_now()
	t.check(calls == ["list", "list"], "old reply cannot complete a new turn with the same arguments")
	current_result.emit({"id": "new"})
	ui.render_now()
	t.check(calls == ["list", "list", "detail:new"], "forward dependency uses the current reply once")
	ui.free()
