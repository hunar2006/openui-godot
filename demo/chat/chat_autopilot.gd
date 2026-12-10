extends Node
## Plays a scripted tour of the chat demo, for recording the README GIF and
## the demo video: `godot -- --autoplay [--shots=DIR]`. Saves a screenshot
## after each answer when --shots is given.

var _demo: Control
var _client: OpenUIChatClient
var _shots := ""
var _count := 0


func _ready() -> void:
	_demo = get_parent()
	_client = _demo.get_node("%Client")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.substr(8)
	_run.call_deferred()


func _run() -> void:
	await _finished()
	await _wait(1.0)
	await _shot("welcome")
	_demo.get_node("%ShowSource").button_pressed = true
	await _ask("Show me a sales dashboard", "dashboard")
	await _ask("Help me plan a trip", "trip_form")
	# Press the primary button with the required field empty: validation shows.
	_press("Build itinerary")
	await _wait(1.0)
	await _shot("trip_validation")
	_type_first_line_edit("Kyoto")
	_press("Build itinerary")
	await _finished()
	await _wait(1.5)
	await _shot("itinerary")
	await _ask("Compare the pricing plans", "plans")
	await _ask("Ideas for a weekend in Lisbon", "travel_cards")
	await _ask("Show the potion shop counter", "counter")
	_press("Buy")
	await _wait(1.0)
	await _shot("counter_after_buy")
	_demo.get_node("%LightTheme").button_pressed = true
	await _wait(1.0)
	await _shot("light_theme")
	await _wait(1.0)
	get_tree().quit()


func _ask(prompt: String, shot_name: String) -> void:
	_demo.call("send_user", prompt)
	await _finished()
	await _wait(1.5)
	await _shot(shot_name)


func _finished() -> void:
	while _client.is_busy() or (_demo.call("active_renderer") as OpenUIRenderer).is_streaming():
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _press(label: String) -> void:
	var b := _find(_demo.call("active_renderer"), func(n: Node) -> bool: return n is BaseButton and n.get("text") == label) as BaseButton
	if b != null:
		b.pressed.emit()


func _type_first_line_edit(text: String) -> void:
	var e := _find(_demo.call("active_renderer"), func(n: Node) -> bool: return n is LineEdit) as LineEdit
	if e != null:
		e.text = text
		e.text_changed.emit(text)


func _find(node: Node, match: Callable) -> Node:
	if match.call(node):
		return node
	for c in node.get_children():
		var hit := _find(c, match)
		if hit != null:
			return hit
	return null


func _shot(shot_name: String) -> void:
	if _shots == "":
		return
	_count += 1
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_shots)
	get_viewport().get_texture().get_image().save_png("%s/%02d_%s.png" % [_shots, _count, shot_name])
