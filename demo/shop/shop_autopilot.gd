extends Node
## Scripted tour of the shop for the README GIF and demo video:
## `godot res://demo/shop/shop_demo.tscn -- --autoplay [--shots=DIR]`.

var _demo: Control
var _client: OpenUIChatClient
var _renderer: OpenUIRenderer
var _shots := ""


func _ready() -> void:
	_demo = get_parent()
	_client = _demo.get_node("%Client")
	_renderer = _demo.get_node("%Renderer")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots = a.substr(8)
	_run.call_deferred()


func _run() -> void:
	await _finished()
	await _wait(1.2)
	await _shot("shop_wares")
	_select("Iron Sword")
	await _wait(0.6)
	_press("Buy")
	await _wait(1.2)
	await _shot("shop_bought")
	_press("Haggle")
	await _finished()
	_set_slider(16)
	await _wait(0.6)
	_press("Make the offer")
	await _wait(1.0)
	await _shot("shop_haggle_refused")
	_set_slider(21)
	await _wait(0.4)
	_press("Make the offer")
	await _wait(1.2)
	await _shot("shop_haggle_deal")
	_demo.call("say", "Tell me about the marsh")
	await _finished()
	await _wait(1.2)
	await _shot("shop_lore")
	get_tree().quit()


func _finished() -> void:
	await get_tree().process_frame
	while _client.is_busy() or _renderer.is_streaming():
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
	if _shots == "":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_shots)
	_demo.get_viewport().get_texture().get_image().save_png(_shots.path_join(shot_name + ".png"))


func _press(label: String) -> void:
	var b := _find(_renderer, func(n: Node) -> bool: return n is BaseButton and n.get("text") == label) as BaseButton
	if b != null:
		b.pressed.emit()


func _select(item: String) -> void:
	var o := _find(_renderer, func(n: Node) -> bool: return n is OptionButton) as OptionButton
	if o == null:
		return
	for i in o.item_count:
		if o.get_item_text(i) == item:
			o.select(i)
			o.item_selected.emit(i)


func _set_slider(value: float) -> void:
	var s := _find(_renderer, func(n: Node) -> bool: return n is Slider) as Slider
	if s != null:
		s.value = value


func _find(node: Node, match: Callable) -> Node:
	if match.call(node):
		return node
	for c in node.get_children():
		var found := _find(c, match)
		if found != null:
			return found
	return null
