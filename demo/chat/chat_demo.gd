extends Control
## Chat demo: type a request, the model streams OpenUI Lang, and native Godot
## controls build live. Replay mode streams canned answers so it works offline.

const REPLAY_DIR := "res://demo/replays/"
const DARK := preload("res://addons/openui/theme/openui_theme_dark.tres")
const LIGHT := preload("res://addons/openui/theme/openui_theme_light.tres")
const SHOP_SCENE := "res://demo/market/market_demo.tscn"

## Canned answers for replay mode, matched by keywords in the request.
const REPLAYS := [
	{"file": "dashboard", "prompt": "Show me a sales dashboard", "keys": ["dashboard", "sales", "revenue", "stats", "chart", "kpi"]},
	{"file": "trip_form", "prompt": "Help me plan a trip", "keys": ["plan a trip", "trip", "travel", "form", "vacation"]},
	{"file": "itinerary", "prompt": "", "keys": ["itinerary", "build my"]},
	{"file": "plans", "prompt": "Compare the pricing plans", "keys": ["pricing", "plan", "subscription", "tier", "price"]},
	{"file": "travel_cards", "prompt": "Ideas for a weekend in Lisbon", "keys": ["weekend", "lisbon", "ideas", "cards"]},
	{"file": "counter", "prompt": "Show the potion shop counter", "keys": ["potion", "counter", "state", "reactive", "shop"]},
]

@onready var _background: ColorRect = %Background
@onready var _messages: VBoxContainer = %Messages
@onready var _scroll: ScrollContainer = %Scroll
@onready var _prompt: LineEdit = %Prompt
@onready var _send_button: Button = %Send
@onready var _stop_button: Button = %Stop
@onready var _mode: OptionButton = %Mode
@onready var _live_settings: Control = %LiveSettings
@onready var _base_url: LineEdit = %BaseUrl
@onready var _model: LineEdit = %Model
@onready var _api_key: LineEdit = %ApiKey
@onready var _key_hint: Label = %KeyHint
@onready var _suggestions: VBoxContainer = %Suggestions
@onready var _source_panel: Control = %SourcePanel
@onready var _source: TextEdit = %Source
@onready var _stats: Label = %Stats
@onready var _client: OpenUIChatClient = %Client

var _active: OpenUIRenderer
var _plain: RichTextLabel
var _follow := true
var _turn_started := 0


func _ready() -> void:
	_base_url.text = _client.base_url
	_model.text = _client.model
	_key_hint.text = "Key found in the environment." if _client.has_api_key() else "Not saved anywhere. Without a key, answers are replayed."
	for r in REPLAYS:
		if r["prompt"] == "":
			continue
		var b := Button.new()
		b.text = r["prompt"]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.theme_type_variation = &"OpenUIButtonTertiary"
		b.pressed.connect(_send_user.bind(r["prompt"]))
		_suggestions.add_child(b)

	_prompt.text_submitted.connect(_send_user)
	_send_button.pressed.connect(func() -> void: _send_user(_prompt.text))
	_stop_button.pressed.connect(stop_response)
	_mode.item_selected.connect(_on_mode_selected)
	_base_url.text_changed.connect(_on_endpoint_changed)
	_model.text_changed.connect(func(t: String) -> void: _client.model = t)
	_api_key.text_changed.connect(func(t: String) -> void: _client.api_key = t.strip_edges())
	%LightTheme.toggled.connect(_on_light_toggled)
	%ShowSource.toggled.connect(_show_source)
	%OpenShop.pressed.connect(func() -> void: get_tree().change_scene_to_file(SHOP_SCENE))
	_scroll.get_v_scroll_bar().changed.connect(_on_scroll_changed)
	_scroll.get_v_scroll_bar().scrolling.connect(_on_user_scrolled)

	_client.text_received.connect(_on_text_received)
	_client.response_finished.connect(_on_response_finished)
	_client.request_failed.connect(_on_request_failed)

	_on_mode_selected(_mode.selected)
	_on_light_toggled(false)
	var web := OS.has_feature("web")
	if web:
		_mode.hide()
		$Margin/Columns/Sidebar/Box/ModeLabel.hide()
		%OpenShop.hide()
		%ShowSource.button_pressed = true
		resized.connect(_fit_web)
		_fit_web()
		get_node("/root/WebDemo").attach(_client, false)
	_start_turn("")
	_client.replay(_load_replay("dashboard" if web else "welcome"))
	if OS.get_cmdline_user_args().has("--autoplay"):
		add_child(preload("res://demo/chat/chat_autopilot.gd").new())


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		_background.color = get_theme_color(&"background", &"OpenUI")


## Sends text the user typed or picked.
func send_user(text: String) -> void:
	_send_user(text)


## The renderer of the newest answer.
func active_renderer() -> OpenUIRenderer:
	return _active


func _send_user(text: String) -> void:
	text = text.strip_edges()
	if text == "":
		return
	_prompt.clear()
	_start_turn(text)
	_client.send(text, _pick_replay(text, {}))


## A button inside a rendered answer ran @ToAssistant: send it as the next turn.
func _on_assistant_message(message: String, context: Variant, form_state: Variant) -> void:
	var values: Dictionary = form_state if form_state is Dictionary else {}
	_start_turn(message, values)
	_client.send_action(message, context, form_state, _pick_replay(message, values))


func _start_turn(user_text: String, form_values: Dictionary = {}) -> void:
	_client.cancel()
	_finish_active()
	if user_text != "":
		_messages.add_child(_user_bubble(user_text, form_values))
	var bubble := PanelContainer.new()
	bubble.theme_type_variation = &"OpenUIBubbleAssistant"
	var box := VBoxContainer.new()
	bubble.add_child(box)
	_plain = RichTextLabel.new()
	_plain.bbcode_enabled = true
	_plain.fit_content = true
	_plain.visible = false
	box.add_child(_plain)
	_active = OpenUIRenderer.new()
	_active.assistant_message.connect(_on_assistant_message)
	_active.rendered.connect(_on_rendered.bind(_active))
	box.add_child(_active)
	_messages.add_child(bubble)
	_client.renderer = _active
	_source.text = ""
	_stats.text = "waiting for the first token"
	_turn_started = Time.get_ticks_msec()
	_follow = true
	_send_button.disabled = true
	_stop_button.disabled = false


func _user_bubble(text: String, form_values: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	var bubble := PanelContainer.new()
	bubble.theme_type_variation = &"OpenUIBubbleUser"
	var box := VBoxContainer.new()
	bubble.add_child(box)
	var label := Label.new()
	label.text = text
	if text.length() > 60:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 460
	box.add_child(label)
	if not form_values.is_empty():
		var sent := Label.new()
		sent.theme_type_variation = &"OpenUISmall"
		sent.text = "Sent with the form: " + ", ".join(_describe_values(form_values))
		sent.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sent.custom_minimum_size.x = 460
		box.add_child(sent)
	row.add_child(bubble)
	return row


func _on_text_received(delta: String, full_text: String) -> void:
	if _source_panel.visible:
		_source.deselect()
		_source.set_caret_line(_source.get_line_count() - 1)
		_source.set_caret_column(_source.get_line(_source.get_caret_line()).length())
		_source.insert_text_at_caret(delta)
		_source.scroll_vertical = _source.get_line_count()
	var lang := OpenUIMessage.has_lang_syntax(full_text)
	_plain.visible = not lang and full_text.strip_edges() != "" and _active.get_result().get("root") == null
	if _plain.visible:
		_plain.text = OpenUIMarkdown.to_bbcode(full_text)


func _on_rendered(result: Dictionary, renderer: OpenUIRenderer) -> void:
	if renderer != _active:
		return
	var meta: Dictionary = result.get("meta", {})
	_stats.text = "%d statements, %d errors, %d chars, %.1fs%s" % [
		meta.get("statementCount", 0), (meta.get("errors", []) as Array).size(), _active.get_text().length(),
		(Time.get_ticks_msec() - _turn_started) / 1000.0, "  streaming" if _active != null and _active.is_streaming() else ""]


func _on_response_finished(_full_text: String) -> void:
	_send_button.disabled = false
	_stop_button.disabled = true
	if _active != null:
		_on_rendered(_active.get_result(), _active)


func _on_request_failed(message: String) -> void:
	_send_button.disabled = false
	_stop_button.disabled = true
	if _active != null:
		_plain.hide()
		_active.set_text("root = TextCallout(\"danger\", \"The request failed\", %s)" % JSON.stringify(message), true)


func stop_response() -> void:
	_client.cancel()
	_finish_active()
	_send_button.disabled = false
	_stop_button.disabled = true


func _finish_active() -> void:
	if _active != null and _active.is_streaming():
		_active.finish()


func _on_mode_selected(index: int) -> void:
	if _client.replay_mode != (index == 0):
		if _client.is_live_request():
			stop_response()
		_client.reset_history()
	_client.replay_mode = index == 0
	_live_settings.visible = index == 1


func _on_endpoint_changed(url: String) -> void:
	stop_response()
	_client.reset_history()
	_client.base_url = url
	_client.api_key = ""
	_api_key.clear()
	_key_hint.text = "Enter a key for this endpoint. It stays in memory."


func _fit_web() -> void:
	var compact := size.x < 1100
	$Margin/Columns/Sidebar.visible = not compact
	_show_source(not compact and %ShowSource.button_pressed)


func _show_source(enabled: bool) -> void:
	_source_panel.visible = enabled
	if enabled and _active != null:
		_source.text = _active.get_text()
		_source.scroll_vertical = _source.get_line_count()


func _on_light_toggled(on: bool) -> void:
	theme = LIGHT if on else DARK
	_background.color = theme.get_color(&"background", &"OpenUI")


func _on_scroll_changed() -> void:
	if _follow:
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _on_user_scrolled() -> void:
	var bar := _scroll.get_v_scroll_bar()
	_follow = bar.value + bar.page >= bar.max_value - 8


## Picks a canned answer for replay mode and fills {{field}} slots from the form.
func _pick_replay(text: String, values: Dictionary) -> String:
	var lower := text.to_lower()
	for r in REPLAYS:
		for key in r["keys"]:
			if lower.contains(key):
				return _fill(_load_replay(r["file"]), values)
	if not values.is_empty():
		return _echo_form(text, values)
	return _load_replay("welcome").replace("Native Godot UI, written by a model", "I only know a few answers offline")


func _load_replay(file_name: String) -> String:
	return FileAccess.get_file_as_string(REPLAY_DIR + file_name + ".oui")


func _fill(program: String, values: Dictionary) -> String:
	var defaults := {"destination": "Lisbon", "pace": "Balanced", "budget": "150", "interests": "Food"}
	for key in defaults:
		var v: Variant = values.get(key)
		var shown := _describe(v) if v != null and _describe(v) != "" else str(defaults[key])
		program = program.replace("{{%s}}" % key, _escape(shown.capitalize() if key == "pace" else shown))
	return program


## An answer that shows the collected form values, for actions with no canned reply.
func _echo_form(message: String, values: Dictionary) -> String:
	var rows := PackedStringArray()
	for key in values:
		rows.append("{left: %s, right: %s}" % [JSON.stringify(str(key)), JSON.stringify(_describe(values[key]))])
	return "root = Card([CardHeader(%s, \"Here is what the form sent\"), EntityList([%s])])" % [
		JSON.stringify(message), ", ".join(rows)]


func _describe_values(values: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for key in values:
		var shown := _describe(values[key])
		if shown != "":
			out.append("%s %s" % [key, shown])
	return out


static func _describe(v: Variant) -> String:
	if v is Array:
		var parts := PackedStringArray()
		for item in v:
			parts.append(_describe(item))
		return ", ".join(parts)
	if v is Dictionary:
		if v.has("from"):
			return "%s to %s" % [_describe(v.get("from")), _describe(v.get("to"))]
		var on := PackedStringArray()
		for k in v:
			if typeof(v[k]) == TYPE_BOOL and v[k]:
				on.append(str(k))
		return ", ".join(on)
	if v is float and is_equal_approx(v, roundf(v)):
		return str(int(v))
	return "" if v == null else str(v)


static func _escape(s: String) -> String:
	return s.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", " ")
