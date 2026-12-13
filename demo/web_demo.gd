extends Node
## Only the demos know about the web shell. The addon uses HTTPClient on all platforms.

const CHAT := "res://demo/chat/chat_demo.tscn"
const MIRA := "res://demo/market/market_demo.tscn"

## Set when the header button opens the market, so it skips the title screen.
var skip_title := false

var _shell: JavaScriptObject
var _callback: JavaScriptObject
var _client: OpenUIChatClient
var _key := ""
var _model := ""
var _in_shop := false


func _ready() -> void:
	if not OS.has_feature("web"):
		return
	_shell = JavaScriptBridge.get_interface("openuiDemo")
	_callback = JavaScriptBridge.create_callback(_on_command)
	get_window().size_changed.connect(_resize)
	_resize()


func _resize() -> void:
	var window := get_window()
	var compact := window.size.x < window.size.y * 1.1
	var design := Vector2i(600, 820) if compact else Vector2i(1280, 800)
	if window.content_scale_size != design:
		window.content_scale_size = design


func attach(client: OpenUIChatClient, shop: bool) -> void:
	_client = client
	_in_shop = shop
	if _model == "":
		_model = client.model
	_apply_settings()
	client.response_started.connect(_on_started)
	client.request_closed.connect(func() -> void: _shell.requestClosed())
	client.request_failed.connect(func(_reason: String) -> void: _shell.failed())
	_shell.ready(_callback, shop, _model, client.has_api_key())


func _apply_settings() -> void:
	_client.api_key = _key
	_client.model = _model
	_client.replay_mode = _key == ""
	_client.reset_history()


func _on_command(args: Array) -> void:
	if not is_instance_valid(_client) or not _client.is_inside_tree():
		return
	match args[0]:
		"mira", "chat":
			var shop: bool = args[0] == "mira"
			if shop != _in_shop:
				skip_title = shop
				get_tree().change_scene_to_file(MIRA if shop else CHAT)
			elif shop:
				_client.get_parent().call("open_from_shell")
			else:
				_client.get_parent().call("send_user", "Show me a sales dashboard")
		"settings":
			if _client.is_live_request():
				_client.get_parent().call("stop_response")
			_key = str(args[1]).strip_edges()
			_model = str(args[2]).strip_edges()
			_apply_settings()
			_shell.mode(_client.has_api_key())
			if _in_shop:
				_client.get_parent().call("update_mode")


func _on_started() -> void:
	var renderer := _client.renderer
	if not renderer.rendered.is_connected(_on_rendered):
		renderer.rendered.connect(_on_rendered.bind(renderer))
	_shell.started(_client.is_live_request())


func _on_rendered(_result: Dictionary, renderer: OpenUIRenderer) -> void:
	if not is_instance_valid(_client) or renderer != _client.renderer:
		return
	var root := renderer.get_node("Root")
	if renderer.is_streaming() and root.get_child_count() == 0:
		return
	var control := root.get_child(0).get_class() if root.get_child_count() > 0 else ""
	_shell.rendered(renderer.get_text().length(), renderer.is_streaming(), control)
