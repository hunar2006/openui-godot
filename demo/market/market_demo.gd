extends Control
## Marsh Market: three stallkeepers who answer in OpenUI Lang. Every dialogue
## box is an OpenUIRenderer, and its Query() and Mutation() calls go through
## the game's tools, so buying, taking a quest or forging changes real game
## state: gold, Mira's shelves, your bag, Bram's board and Tilda's fire.
##
## Without an API key the answers are replayed from demo/replays/. With a key
## each keeper is played by the model, which is told about their tools.

const CHAT_SCENE := "res://demo/chat/chat_demo.tscn"
const REPLAY_DIR := "res://demo/replays/"
const THEME := preload("res://addons/openui/theme/openui_theme_parchment.tres")

const ITEM_ICONS := {
	"Healing Potion": "flask-conical", "Lantern": "lamp", "Iron Sword": "sword", "Oak Shield": "shield",
	"Map of the Marsh": "map", "Keen Sword": "swords", "Ironbound Shield": "shield-check",
	"Storm Lantern": "lamp-ceiling", "Watch Badge": "award",
}

const PEOPLE := {
	"mira": {
		"name": "Mira", "role": "Curios and supplies",
		"lines": [
			{"file": "shop_haggle", "keys": ["haggle", "price", "cheaper", "discount", "better", "deal", "offer"]},
			{"file": "shop_lore", "keys": ["marsh", "tell me", "story", "rumor", "rumour", "about", "news"]},
			{"file": "", "keys": ["bye", "farewell", "leave", "goodbye"]},
			{"file": "shop_wares", "keys": []},
		],
		"farewell": "Safe travels, friend. Come back when your purse is heavier.",
		"persona": "You are Mira, a warm, sly shopkeeper in a fantasy night market. Keep answers short and in character. Read wares and gold with Query(\"get_shop\", {}, ...). Sell with Mutation(\"buy\", {item: $pick}) or Mutation(\"haggle\", {item: ..., offer: $offer}), then @Run the shop query. Bram at the notice board pays for lanterns and potions; Tilda at the forge sharpens swords. Offer follow ups with Buttons that use @ToAssistant.",
		"tools": [
			{"name": "get_shop", "description": "The shop's wares and the player's gold.", "inputSchema": {"type": "object", "properties": {}},
				"outputSchema": {"type": "object", "properties": {"gold": {"type": "number"}, "items": {"type": "array", "items": {"type": "object", "properties": {"name": {"type": "string"}, "price": {"type": "number"}, "stock": {"type": "number"}, "description": {"type": "string"}}}}}}},
			{"name": "buy", "description": "Buys one unit of an item at its list price.", "inputSchema": {"type": "object", "properties": {"item": {"type": "string"}}, "required": ["item"]},
				"outputSchema": {"type": "object", "properties": {"gold": {"type": "number"}, "item": {"type": "string"}}}},
			{"name": "haggle", "description": "Buys one unit for the offered price. Mira refuses offers under 80% of the list price.", "inputSchema": {"type": "object", "properties": {"item": {"type": "string"}, "offer": {"type": "number"}}, "required": ["item", "offer"]},
				"outputSchema": {"type": "object", "properties": {"gold": {"type": "number"}, "item": {"type": "string"}}}},
		],
	},
	"bram": {
		"name": "Bram", "role": "Captain of the marsh watch",
		"lines": [
			{"file": "bram_troll", "keys": ["troll", "story", "monster", "tell me"]},
			{"file": "", "keys": ["bye", "farewell", "leave", "goodbye"]},
			{"file": "bram_board", "keys": []},
		],
		"farewell": "Keep to the planks, and keep your lantern lit.",
		"persona": "You are Bram, a gruff, kind old watch captain who runs the quest board in a fantasy night market. Keep answers short and in character. Read the jobs with Query(\"get_quests\", {}, ...): each job (lantern, potions, troll) has status, label and button. Take or hand in a job with Mutation(\"quest\", {id: $job}) after @Set($job, ...), then @Run the quest query. Show the result with work.data.title and work.data.message.",
		"tools": [
			{"name": "get_quests", "description": "The quest board. Jobs lantern, potions and troll, each with status (open, accepted, done), label and button text.", "inputSchema": {"type": "object", "properties": {}},
				"outputSchema": {"type": "object", "properties": {"gold": {"type": "number"}}}},
			{"name": "quest", "description": "Takes an open job, or hands in a taken job when the player carries what it needs.", "inputSchema": {"type": "object", "properties": {"id": {"type": "string"}}, "required": ["id"]},
				"outputSchema": {"type": "object", "properties": {"title": {"type": "string"}, "message": {"type": "string"}}}},
		],
	},
	"tilda": {
		"name": "Tilda", "role": "Smith of the forge that never goes out",
		"lines": [
			{"file": "tilda_temper", "keys": ["temper", "how", "work", "steel"]},
			{"file": "", "keys": ["bye", "farewell", "leave", "goodbye"]},
			{"file": "tilda_forge", "keys": []},
		],
		"farewell": "Off you go. Don't dull that edge on a fence post.",
		"persona": "You are Tilda, a cheerful, blunt blacksmith in a fantasy night market. Keep answers short and in character. Read recipes and the player's bag with Query(\"get_forge\", {}, ...). Recipes: keen_sword (Iron Sword + 20 gold), ironbound_shield (Oak Shield + 25 gold), storm_lantern (Lantern + Healing Potion), each with a short label. Forge with Mutation(\"craft\", {recipe: $recipe}) after @Set($recipe, ...), then @Run the forge query.",
		"tools": [
			{"name": "get_forge", "description": "Recipes (keen_sword, ironbound_shield, storm_lantern, each with a label), the player's bag as [{name, count}] and gold.", "inputSchema": {"type": "object", "properties": {}},
				"outputSchema": {"type": "object", "properties": {"gold": {"type": "number"}}}},
			{"name": "craft", "description": "Forges a recipe from the player's bag and gold.", "inputSchema": {"type": "object", "properties": {"recipe": {"type": "string"}}, "required": ["recipe"]},
				"outputSchema": {"type": "object", "properties": {"title": {"type": "string"}, "message": {"type": "string"}}}},
		],
	},
}

const QUESTS := {
	"lantern": {"title": "Light for the ferry", "needs": {"Lantern": 1}, "gold": 40, "item": ""},
	"potions": {"title": "Supplies for the watch", "needs": {"Healing Potion": 2}, "gold": 70, "item": "Watch Badge"},
	"troll": {"title": "The bog troll", "needs": {"Keen Sword": 1}, "gold": 150, "item": ""},
}

const RECIPES := {
	"keen_sword": {"name": "Keen Sword", "needs": {"Iron Sword": 1}, "gold": 20},
	"ironbound_shield": {"name": "Ironbound Shield", "needs": {"Oak Shield": 1}, "gold": 25},
	"storm_lantern": {"name": "Storm Lantern", "needs": {"Lantern": 1, "Healing Potion": 1}, "gold": 0},
}

var gold := 150
var wares: Dictionary = {
	"Healing Potion": {"price": 25, "stock": 5, "description": "Mends cuts, bruises and pride."},
	"Lantern": {"price": 15, "stock": 4, "description": "Keeps the wisps honest."},
	"Iron Sword": {"price": 90, "stock": 2, "description": "Sharp enough for most things. Not trolls."},
	"Oak Shield": {"price": 60, "stock": 3, "description": "Heavy, but so are trolls."},
	"Map of the Marsh": {"price": 40, "stock": 1, "description": "The only honest map of the reed paths."},
}
var bag: Dictionary = {}
var quest_status := {"lantern": "open", "potions": "open", "troll": "open"}

var current := ""
var _entered := false
var _world: MarketWorld
var _stage: Control
var _hud: PanelContainer
var _gold_label: Label
var _bag_flow: HFlowContainer
var _log_box: VBoxContainer
var _dialog: PanelContainer
var _portrait: Control
var _name_label: Label
var _role_label: Label
var _renderer: OpenUIRenderer
var _scroll: ScrollContainer
var _player_line: Label
var _input: LineEdit
var _say_button: Button
var _source_panel: PanelContainer
var _source_text: RichTextLabel
var _source_button: Button
var _mode_label: Label
var _hint: Label
var _title: Control
var _fx: Control
var _client: OpenUIChatClient
var _sfx: MarketSfx
var _dialog_open := false
var _t := 0.0


func _ready() -> void:
	theme = THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_sfx = MarketSfx.new()
	add_child(_sfx)
	_build_world()
	_build_hud()
	_build_dialog()
	_build_source()
	_build_title()
	_hud.modulate.a = 0.0
	_fx = Control.new()
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fx)
	_client = OpenUIChatClient.new()
	add_child(_client)
	_client.renderer = _renderer
	_client.replay_chars_per_second = 650.0
	_client.response_started.connect(func() -> void: _world.talking = current)
	_client.response_finished.connect(func(_t2: String) -> void: _world.talking = "")
	_client.request_failed.connect(_on_failed)
	_client.text_received.connect(_on_text)
	_renderer.tool_handler = _query
	_renderer.mutation_handler = _mutate
	_renderer.assistant_message.connect(func(msg: String, _c: Variant, _f: Variant) -> void: say(msg))
	resized.connect(_layout)
	_refresh()
	_layout.call_deferred()
	if OS.has_feature("web") and has_node("/root/WebDemo"):
		get_node("/root/WebDemo").attach(_client, true)
	update_mode()
	var web := get_node_or_null("/root/WebDemo")
	if OS.get_cmdline_user_args().has("--enter") or (web != null and web.get("skip_title")):
		if web != null:
			web.set("skip_title", false)
		open_from_shell()


func _process(delta: float) -> void:
	_t += delta
	if _hint.visible:
		_hint.position.y = size.y * 0.86 + sin(_t * 3.0) * 6.0
	_portrait.queue_redraw()


# ---------------------------------------------------------------------------
# Building the screen

func _build_world() -> void:
	_stage = Control.new()
	_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage.clip_contents = true
	_stage.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_stage)
	_world = MarketWorld.new()
	_world.person_clicked.connect(talk_to)
	_stage.add_child(_world)
	_hint = Label.new()
	_hint.text = "Click a stallkeeper to talk"
	_hint.theme_type_variation = &"OpenUIHeading"
	_hint.add_theme_color_override("font_color", Color("#f6e7c4"))
	_hint.add_theme_color_override("font_outline_color", Color("#1a1208"))
	_hint.add_theme_constant_override("outline_size", 8)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.visible = false
	add_child(_hint)


func _build_hud() -> void:
	_hud = PanelContainer.new()
	_hud.theme_type_variation = &"OpenUICard"
	_hud.position = Vector2(16, 16)
	_hud.custom_minimum_size = Vector2(280, 0)
	add_child(_hud)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_hud.add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	var coin := Label.new()
	coin.text = OpenUIIcons.glyph("coins")
	coin.theme_type_variation = &"OpenUIIcon"
	OpenUIIcons.use_icon_font(coin)
	row.add_child(coin)
	_gold_label = Label.new()
	_gold_label.theme_type_variation = &"OpenUIHeading"
	_gold_label.pivot_offset = Vector2(40, 16)
	row.add_child(_gold_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var bag_icon := Label.new()
	bag_icon.text = OpenUIIcons.glyph("backpack")
	bag_icon.theme_type_variation = &"OpenUIIcon"
	OpenUIIcons.use_icon_font(bag_icon)
	row.add_child(bag_icon)
	_bag_flow = HFlowContainer.new()
	_bag_flow.add_theme_constant_override("h_separation", 6)
	_bag_flow.add_theme_constant_override("v_separation", 6)
	col.add_child(_bag_flow)
	_log_box = VBoxContainer.new()
	_log_box.add_theme_constant_override("separation", 2)
	col.add_child(_log_box)


func _build_dialog() -> void:
	_dialog = PanelContainer.new()
	_dialog.theme_type_variation = &"OpenUICard"
	_dialog.visible = false
	add_child(_dialog)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_dialog.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	col.add_child(head)
	_portrait = Control.new()
	_portrait.custom_minimum_size = Vector2(64, 64)
	_portrait.clip_contents = true
	_portrait.draw.connect(_draw_portrait)
	head.add_child(_portrait)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(names)
	_name_label = Label.new()
	_name_label.theme_type_variation = &"OpenUITitle"
	names.add_child(_name_label)
	_role_label = Label.new()
	_role_label.theme_type_variation = &"OpenUIMuted"
	names.add_child(_role_label)
	_mode_label = Label.new()
	_mode_label.theme_type_variation = &"OpenUISmall"
	head.add_child(_mode_label)
	_source_button = Button.new()
	_source_button.text = "</>"
	_source_button.toggle_mode = true
	_source_button.tooltip_text = "Show the OpenUI Lang as it streams"
	_source_button.theme_type_variation = &"OpenUIButtonSecondary"
	_source_button.toggled.connect(_toggle_source)
	head.add_child(_source_button)
	var close := Button.new()
	close.text = OpenUIIcons.glyph("x")
	OpenUIIcons.use_icon_font(close)
	close.tooltip_text = "Walk away"
	close.theme_type_variation = &"OpenUIButtonSecondary"
	close.pressed.connect(leave)
	head.add_child(close)
	col.add_child(HSeparator.new())
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 10)
	_scroll.add_child(pad)
	_renderer = OpenUIRenderer.new()
	_renderer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_child(_renderer)
	_player_line = Label.new()
	_player_line.theme_type_variation = &"OpenUIMuted"
	_player_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_player_line.visible = false
	col.add_child(_player_line)
	var say_row := HBoxContainer.new()
	say_row.add_theme_constant_override("separation", 8)
	col.add_child(say_row)
	_input = LineEdit.new()
	_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input.text_submitted.connect(say)
	say_row.add_child(_input)
	_say_button = Button.new()
	_say_button.text = "Say"
	_say_button.theme_type_variation = &"OpenUIButtonPrimary"
	_say_button.pressed.connect(func() -> void: say(_input.text))
	say_row.add_child(_say_button)


func _build_source() -> void:
	_source_panel = PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#15110d", 0.94)
	box.set_corner_radius_all(12)
	box.set_content_margin_all(14)
	box.border_color = Color("#e8b84a", 0.4)
	box.set_border_width_all(1)
	_source_panel.add_theme_stylebox_override("panel", box)
	_source_panel.visible = false
	add_child(_source_panel)
	var col := VBoxContainer.new()
	_source_panel.add_child(col)
	var title := Label.new()
	title.text = "OpenUI Lang, as it streams"
	title.add_theme_color_override("font_color", Color("#e8b84a"))
	col.add_child(title)
	_source_text = RichTextLabel.new()
	_source_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_source_text.scroll_following = true
	_source_text.add_theme_font_override("normal_font", OpenUIContentComponents.mono_font())
	_source_text.add_theme_font_size_override("normal_font_size", 13)
	_source_text.add_theme_color_override("default_color", Color("#e9dcc0"))
	col.add_child(_source_text)


func _build_title() -> void:
	_title = Control.new()
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_title)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.09, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.add_child(center)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 16)
	center.add_child(col)
	var title := Label.new()
	title.text = "Marsh Market"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color("#f5c95a"))
	title.add_theme_color_override("font_outline_color", Color("#2a1a10"))
	title.add_theme_constant_override("outline_size", 14)
	col.add_child(title)
	var sub := Label.new()
	sub.text = "Three stallkeepers. Every answer is real, playable Godot UI,\nwritten live by an AI in OpenUI Lang."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 22)
	sub.add_theme_color_override("font_color", Color("#efe1c0"))
	col.add_child(sub)
	var enter := Button.new()
	enter.text = "Enter the market"
	enter.theme_type_variation = &"OpenUIButtonPrimary"
	enter.custom_minimum_size = Vector2(260, 56)
	enter.add_theme_font_size_override("font_size", 22)
	enter.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	enter.pressed.connect(_enter)
	col.add_child(enter)
	var dev := Button.new()
	dev.text = "Developer view: the streaming dashboard"
	dev.flat = true
	dev.add_theme_color_override("font_color", Color("#cdbb97"))
	dev.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	dev.pressed.connect(func() -> void: get_tree().change_scene_to_file(CHAT_SCENE))
	col.add_child(dev)
	var foot := Label.new()
	foot.text = "openui-godot · a native OpenUI Lang renderer for Godot 4"
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.add_theme_color_override("font_color", Color("#8f8270"))
	col.add_child(foot)
	enter.grab_focus.call_deferred()


func _layout() -> void:
	if _world == null:
		return
	_world.size = size
	if not _dialog_open:
		_world.position = Vector2.ZERO
		_world.scale = Vector2.ONE
	var compact := size.x < size.y * 1.1
	var dialog_rect: Rect2
	if compact:
		dialog_rect = Rect2(10, size.y * 0.42, size.x - 20, size.y * 0.58 - 10)
	else:
		var w := clampf(size.x * 0.5, 520, 760)
		dialog_rect = Rect2(size.x - w - 16, 16, w, size.y - 32)
	_dialog.position = dialog_rect.position if _dialog_open else dialog_rect.position + Vector2(dialog_rect.size.x + 40, 0) * (0.0 if compact else 1.0)
	_dialog.size = dialog_rect.size
	_dialog.set_meta(&"rect", dialog_rect)
	var src_w := minf(420.0, dialog_rect.position.x - 32.0) if not compact else size.x - 20
	_source_panel.size = Vector2(src_w, size.y * 0.5 if not compact else size.y * 0.36)
	_source_panel.position = Vector2(dialog_rect.position.x - src_w - 12, size.y - _source_panel.size.y - 16) if not compact else Vector2(10, 10)
	_hint.size = Vector2(size.x, 40)
	_hint.position.x = 0
	if _dialog_open and current != "":
		_focus_camera(current, false)


# ---------------------------------------------------------------------------
# Flow

func _enter() -> void:
	if _entered:
		return
	_entered = true
	_sfx.play("chime", 1.0, -10.0)
	var tw := create_tween()
	tw.tween_property(_title, "modulate:a", 0.0, 0.6)
	tw.parallel().tween_property(_hud, "modulate:a", 1.0, 0.6)
	tw.tween_callback(func() -> void:
		_title.visible = false
		_hint.visible = current == "")
	get_tree().create_timer(1.2).timeout.connect(func() -> void:
		if current == "":
			_toast("Tip: Bram pays for jobs, Mira sells what they need, and Tilda can make it better."))


func _toast(text: String) -> void:
	var p := PanelContainer.new()
	p.theme_type_variation = &"OpenUICard"
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(minf(520.0, size.x - 40.0), 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	_fx.add_child(p)
	p.reset_size()
	p.position = Vector2((size.x - p.size.x) * 0.5, -p.size.y)
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var compact := size.x < size.y * 1.1
	tw.tween_property(p, "position:y", (_hud.get_global_rect().end.y + 10.0) if compact else 18.0, 0.5)
	tw.tween_interval(4.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)


## The web page's "Marsh Market" button: skip the title and greet Mira.
func open_from_shell() -> void:
	_enter()
	talk_to("mira")


func talk_to(who: String) -> void:
	if not _entered:
		return
	_hint.visible = false
	if who == current and _dialog_open:
		return
	_sfx.play("whoosh", 1.0, -14.0)
	if _client.is_busy():
		_client.cancel()
	current = who
	_world.focus = who
	_world.marks.erase(who)
	var p: Dictionary = PEOPLE[who]
	_name_label.text = p["name"]
	_role_label.text = p["role"]
	_input.placeholder_text = "Say something to %s..." % p["name"]
	_player_line.visible = false
	_client.reset_history()
	_client.extra_rules = p["persona"]
	_client.prompt_options = {"toolCalls": true, "tools": p["tools"]}
	_renderer.clear()
	_source_text.text = ""
	_open_dialog()
	_focus_camera(who, true)
	if _client.has_api_key():
		_client.send("Hello! What have you got for me?", _replay_for(who, ""))
	else:
		_client.replay(_replay_for(who, ""))


func leave() -> void:
	if _client.is_busy():
		_client.cancel()
	_world.talking = ""
	_world.focus = ""
	current = ""
	_dialog_open = false
	_sfx.play("whoosh", 0.8, -16.0)
	var r: Rect2 = _dialog.get_meta(&"rect")
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_dialog, "position", r.position + Vector2(r.size.x + 40, 0), 0.4)
	tw.tween_property(_world, "scale", Vector2.ONE, 0.6)
	tw.tween_property(_world, "position", Vector2.ZERO, 0.6)
	tw.chain().tween_callback(func() -> void:
		_dialog.visible = false
		_hint.visible = current == "")
	_source_button.button_pressed = false


## What the player says (typed, or a button in the dialogue box).
func say(text: String) -> void:
	text = text.strip_edges()
	if text == "" or current == "" or _client.is_busy():
		return
	_input.text = ""
	_player_line.visible = true
	_player_line.text = "You: " + text
	_source_text.text = ""
	var reply := _replay_for(current, text)
	if reply == "":
		_client.replay("root = Stack([TextContent(%s, \"large\"), Buttons([Button(\"Wait, one more thing\", @ToAssistant(\"Show me what you have\"), \"secondary\")])])" % JSON.stringify(PEOPLE[current]["farewell"]))
		get_tree().create_timer(2.5).timeout.connect(func() -> void:
			if current != "" and not _client.is_busy() and _player_line.text.ends_with(text):
				leave())
		return
	_client.send(text, reply)


func update_mode() -> void:
	_mode_label.text = "Live model" if _client.has_api_key() else "Replay"


func stop_response() -> void:
	if current != "":
		_client.replay(_replay_for(current, ""))


func _open_dialog() -> void:
	var r: Rect2 = _dialog.get_meta(&"rect", Rect2())
	if r.size == Vector2.ZERO:
		_layout()
		r = _dialog.get_meta(&"rect")
	if _dialog_open:
		return
	_dialog_open = true
	_dialog.visible = true
	_dialog.size = r.size
	var compact := size.x < size.y * 1.1
	_dialog.position = r.position + (Vector2(0, r.size.y) if compact else Vector2(r.size.x + 40, 0))
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_dialog, "position", r.position, 0.5)


func _focus_camera(who: String, animate: bool) -> void:
	var r: Rect2 = _dialog.get_meta(&"rect")
	var compact := size.x < size.y * 1.1
	var area := Rect2(0, 0, r.position.x, size.y) if not compact else Rect2(0, 0, size.x, r.position.y)
	var s := 1.35 if not compact else 1.1
	var target := _world.person_base(who) + Vector2(0, -90 * _world.scale_factor())
	var pos := area.get_center() + Vector2(0, area.size.y * 0.06) - target * s
	if not animate:
		_world.scale = Vector2(s, s)
		_world.position = pos
		return
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_world, "scale", Vector2(s, s), 0.7)
	tw.tween_property(_world, "position", pos, 0.7)


func _replay_for(who: String, text: String) -> String:
	var lower := text.to_lower()
	var lines: Array = PEOPLE[who]["lines"]
	for line in lines:
		var keys: Array = line["keys"]
		if keys.is_empty():
			return _load(line["file"])
		for key in keys:
			if lower.contains(key):
				return _load(line["file"])
	return _load(lines[-1]["file"])


func _load(file: String) -> String:
	if file == "":
		return ""
	return FileAccess.get_file_as_string(REPLAY_DIR + file + ".oui")


func _on_text(_delta: String, full: String) -> void:
	if _source_panel.visible:
		_source_text.text = full
	_scroll.scroll_vertical = 0


func _toggle_source(on: bool) -> void:
	_source_panel.visible = on
	if on:
		_source_text.text = _renderer.get_text()
		_source_panel.modulate.a = 0.0
		create_tween().tween_property(_source_panel, "modulate:a", 1.0, 0.25)


func _on_failed(message: String) -> void:
	_world.talking = ""
	_renderer.set_text("root = TextCallout(\"danger\", \"They look puzzled\", %s)" % JSON.stringify(message), true)


func _draw_portrait() -> void:
	var s := _portrait.size
	_portrait.draw_circle(s * 0.5, s.x * 0.5, Color("#2a2f5a"))
	if current == "":
		return
	var k := 0.78
	var mouth := (0.5 + 0.5 * sin(_t * 18.0)) if _world.talking == current else 0.0
	MarketPeople.draw_person(_portrait, current, Vector2(s.x * 0.5, s.y * 0.58 + 124 * k), k, _t, false, mouth, true)


# ---------------------------------------------------------------------------
# Game tools, called by Query() and Mutation() in the answers

func _query(tool: String, _args: Dictionary) -> Variant:
	match tool:
		"get_shop":
			var items: Array = []
			for item_name in wares:
				var w: Dictionary = wares[item_name]
				items.append({"name": item_name, "price": w["price"], "stock": w["stock"], "description": w["description"]})
			return {"gold": gold, "items": items}
		"get_quests":
			var out := {"gold": gold}
			for id in QUESTS:
				out[id] = _quest_view(id)
			return out
		"get_forge":
			var out := {"gold": gold, "bag": _bag_rows()}
			for id in RECIPES:
				out[id] = {"label": _recipe_label(id), "ready": _has(RECIPES[id]["needs"]) and gold >= int(RECIPES[id]["gold"])}
			return out
	return {"error": "Nobody here knows how to " + tool + "."}


func _mutate(tool: String, args: Dictionary) -> Dictionary:
	match tool:
		"buy":
			var item := str(args.get("item", ""))
			return _sell(item, int(wares.get(item, {}).get("price", 0)))
		"haggle":
			var item := str(args.get("item", ""))
			var offer := _whole_number(args.get("offer", 0))
			var price := int(wares.get(item, {}).get("price", 0))
			if price > 0 and offer < ceili(price * 0.8):
				return {"error": "Mira shakes her head. \"Not for less than %d gold.\"" % ceili(price * 0.8)}
			return _sell(item, offer)
		"quest":
			return _quest(str(args.get("id", "")))
		"craft":
			return _craft(str(args.get("recipe", "")))
	return {"error": "Nobody here knows how to " + tool + "."}


## Slider bindings hold number[] (as in react-ui), so accept [n] as well as n.
static func _whole_number(v: Variant) -> int:
	if v is Array and not (v as Array).is_empty():
		v = v[0]
	return roundi(float(v)) if OpenUIValues.is_number(v) else 0


func _sell(item: String, price: int) -> Dictionary:
	if not wares.has(item):
		return {"error": "Mira doesn't sell \"%s\"." % item}
	if int(wares[item]["stock"]) <= 0:
		return {"error": "Sold out. Mira points at the empty shelf."}
	if gold < price:
		return {"error": "You need %d gold and have %d." % [price, gold]}
	gold -= price
	wares[item]["stock"] = int(wares[item]["stock"]) - 1
	_add(item, 1)
	_refresh()
	_coins(-price)
	_fly_item(item, _world_to_screen(_world.person_base("mira") + Vector2(0, -200 * _world.scale_factor())))
	return {"gold": gold, "item": item, "title": "Sold!", "message": "One %s for your bag." % item}


func _quest(id: String) -> Dictionary:
	if not QUESTS.has(id):
		return {"error": "Bram squints. \"No such job on my board.\""}
	var q: Dictionary = QUESTS[id]
	match quest_status[id]:
		"open":
			quest_status[id] = "accepted"
			_refresh()
			_stamp("JOB TAKEN", Color("#c0392b"))
			return {"title": "Job taken", "message": "\"%s\" is in your log. Bring me what it needs." % q["title"]}
		"accepted":
			if not _has(q["needs"]):
				return {"error": "You still need %s." % _needs_text(q["needs"])}
			for item in q["needs"]:
				_add(item, -int(q["needs"][item]))
			quest_status[id] = "done"
			gold += int(q["gold"])
			if q["item"] != "":
				_add(q["item"], 1)
			if id == "lantern":
				_world.lantern_lit = true
			_refresh()
			_sfx.play("chime")
			_stamp("QUEST COMPLETE", Color("#2e7d32"))
			_coins(int(q["gold"]))
			var extra := " and a %s" % q["item"] if q["item"] != "" else ""
			return {"title": "Quest complete", "message": "Bram counts out %d gold%s. \"Good work.\"" % [q["gold"], extra]}
	return {"error": "That one's done. Bram tips his helm."}


func _craft(id: String) -> Dictionary:
	if not RECIPES.has(id):
		return {"error": "Tilda laughs. \"Never heard of it.\""}
	var r: Dictionary = RECIPES[id]
	if not _has(r["needs"]):
		return {"error": "Bring me %s first." % _needs_text(r["needs"])}
	if gold < int(r["gold"]):
		return {"error": "The fire costs %d gold. You have %d." % [r["gold"], gold]}
	for item in r["needs"]:
		_add(item, -int(r["needs"][item]))
	gold -= int(r["gold"])
	_add(r["name"], 1)
	_refresh()
	_world.heat = 1.0
	_world.spark_burst(40)
	for i in 3:
		get_tree().create_timer(i * 0.22).timeout.connect(func() -> void:
			_sfx.play("anvil", 1.0 + i * 0.06)
			_shake(6.0))
	if int(r["gold"]) > 0:
		_coins(-int(r["gold"]))
	_fly_item(r["name"], _world_to_screen(_world.stall_center("tilda") + Vector2(0, -size.y * 0.2)), 0.7)
	return {"title": "Forged!", "message": "Your %s comes out of the quench hissing. Mind, it's hot." % r["name"]}


func _quest_view(id: String) -> Dictionary:
	var status: String = quest_status[id]
	var ready := status == "accepted" and _has(QUESTS[id]["needs"])
	var label: String = {"open": "Open", "accepted": "Ready to hand in" if ready else "In your log", "done": "Done"}[status]
	var button: String = {"open": "Take the job", "accepted": "Hand it in" if ready else "Still working on it", "done": "Done"}[status]
	return {"status": status, "ready": ready, "label": label, "button": button}


func _recipe_label(id: String) -> String:
	var r: Dictionary = RECIPES[id]
	if not _has(r["needs"]):
		return "Missing materials"
	if gold < int(r["gold"]):
		return "Need %d gold" % r["gold"]
	return "Ready to forge"


func _bag_rows() -> Array:
	var rows: Array = []
	for item in bag:
		rows.append({"name": item, "count": bag[item]})
	return rows


func _has(needs: Dictionary) -> bool:
	for item in needs:
		if int(bag.get(item, 0)) < int(needs[item]):
			return false
	return true


static func _needs_text(needs: Dictionary) -> String:
	var parts: Array = []
	for item in needs:
		var n := int(needs[item])
		parts.append(("a " + item) if n == 1 else "%d %ss" % [n, item])
	return " and ".join(parts)


func _add(item: String, n: int) -> void:
	var c := int(bag.get(item, 0)) + n
	if c <= 0:
		bag.erase(item)
	else:
		bag[item] = c


func _refresh() -> void:
	_gold_label.text = "%d gold" % gold
	var stock := {}
	for item_name in wares:
		stock[item_name] = wares[item_name]["stock"]
	_world.stock = stock
	var board: Array = []
	for id in QUESTS:
		board.append({"id": id, "status": quest_status[id]})
	_world.quests = board
	# Bram gets a mark when a job can be handed in.
	var bram_ready := false
	for id in QUESTS:
		if quest_status[id] == "accepted" and _has(QUESTS[id]["needs"]):
			bram_ready = true
	if bram_ready and current != "bram":
		_world.marks["bram"] = true
	for c in _bag_flow.get_children():
		c.queue_free()
	if bag.is_empty():
		var empty := Label.new()
		empty.text = "Your bag is empty"
		empty.theme_type_variation = &"OpenUIMuted"
		_bag_flow.add_child(empty)
	for item in bag:
		_bag_flow.add_child(_bag_chip(item, int(bag[item])))
	for c in _log_box.get_children():
		c.queue_free()
	for id in QUESTS:
		if quest_status[id] == "accepted":
			var l := Label.new()
			var ready := _has(QUESTS[id]["needs"])
			l.text = ("✔ " if ready else "• ") + QUESTS[id]["title"]
			l.theme_type_variation = &"OpenUISmall" if not ready else &"OpenUIBold"
			_log_box.add_child(l)


func _bag_chip(item: String, count: int) -> Control:
	var chip := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color("#e4cf9f")
	box.set_corner_radius_all(8)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	chip.add_theme_stylebox_override("panel", box)
	chip.tooltip_text = item
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	chip.add_child(row)
	var icon := Label.new()
	icon.text = OpenUIIcons.glyph(ITEM_ICONS.get(item, "gem"))
	icon.theme_type_variation = &"OpenUIIcon"
	OpenUIIcons.use_icon_font(icon)
	row.add_child(icon)
	var n := Label.new()
	n.text = item if count == 1 else "%s ×%d" % [item, count]
	n.theme_type_variation = &"OpenUISmall"
	n.add_theme_color_override("font_color", Color("#3a2a18"))
	row.add_child(n)
	chip.set_meta(&"item", item)
	return chip


# ---------------------------------------------------------------------------
# Juice

func _world_to_screen(p: Vector2) -> Vector2:
	return _world.position + p * _world.scale


func _coins(delta_gold: int) -> void:
	var target := _gold_label.get_global_rect().get_center()
	var from := _dialog.get_global_rect().get_center() if _dialog_open else size * 0.5
	var count := clampi(absi(delta_gold) / 10, 3, 10)
	for i in count:
		var coin := Label.new()
		coin.text = OpenUIIcons.glyph("coins")
		OpenUIIcons.use_icon_font(coin)
		coin.add_theme_font_size_override("font_size", 26)
		coin.add_theme_color_override("font_color", Color("#f5c95a"))
		coin.add_theme_color_override("font_outline_color", Color("#3a2410"))
		coin.add_theme_constant_override("outline_size", 6)
		_fx.add_child(coin)
		var a := from if delta_gold > 0 else target
		var b := target if delta_gold > 0 else from
		coin.position = a + Vector2(randf_range(-40, 40), randf_range(-30, 30))
		var mid := (coin.position + b) * 0.5 + Vector2(randf_range(-80, 80), -140)
		var tw := create_tween()
		tw.tween_interval(i * 0.05)
		tw.tween_method(func(f: float) -> void:
			coin.position = coin.position.lerp(mid.lerp(b, f), f * 0.5 + 0.1), 0.0, 1.0, 0.55)
		tw.tween_callback(func() -> void:
			_sfx.play("coin", randf_range(0.95, 1.1), -12.0)
			coin.queue_free())
	var pop := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(_gold_label, "scale", Vector2(1.3, 1.3), 0.12).set_delay(0.45)
	pop.tween_property(_gold_label, "scale", Vector2.ONE, 0.25)
	_float_text(("+%d" if delta_gold > 0 else "%d") % delta_gold, _gold_label.get_global_rect().position + Vector2(0, 40), Color("#f5c95a") if delta_gold > 0 else Color("#ff8a65"))


func _fly_item(item: String, from: Vector2, delay := 0.0) -> void:
	var icon := Label.new()
	icon.text = OpenUIIcons.glyph(ITEM_ICONS.get(item, "gem"))
	OpenUIIcons.use_icon_font(icon)
	icon.add_theme_font_size_override("font_size", 40)
	icon.add_theme_color_override("font_color", Color("#fff4d6"))
	icon.add_theme_color_override("font_outline_color", Color("#3a2410"))
	icon.add_theme_constant_override("outline_size", 8)
	icon.pivot_offset = Vector2(20, 20)
	icon.modulate.a = 0.0
	_fx.add_child(icon)
	icon.position = from
	var to := _bag_flow.get_global_rect().position + Vector2(10, 0)
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(icon, "modulate:a", 1.0, 0.1)
	tw.tween_property(icon, "scale", Vector2(1.6, 1.6), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(icon, "position", to, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(icon, "scale", Vector2(0.6, 0.6), 0.6)
	tw.tween_callback(func() -> void:
		_sfx.play("pop")
		icon.queue_free()
		for chip in _bag_flow.get_children():
			if chip.get_meta(&"item", "") == item:
				chip.pivot_offset = chip.size * 0.5
				var b := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				b.tween_property(chip, "scale", Vector2(1.35, 1.35), 0.1)
				b.tween_property(chip, "scale", Vector2.ONE, 0.25))


func _stamp(text: String, color: Color) -> void:
	_sfx.play("stamp")
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 52)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color("#f6ebd1"))
	l.add_theme_constant_override("outline_size", 10)
	_fx.add_child(l)
	var area := _dialog.get_global_rect() if _dialog_open else get_global_rect()
	l.reset_size()
	l.pivot_offset = l.size * 0.5
	l.position = area.get_center() - l.size * 0.5
	l.rotation = -0.18
	l.scale = Vector2(2.4, 2.4)
	l.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(l, "modulate:a", 1.0, 0.05)
	tw.parallel().tween_property(l, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: _shake(10.0))
	tw.tween_interval(0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)


func _shake(strength: float) -> void:
	var tw := create_tween()
	for i in 6:
		var f := strength * (1.0 - i / 6.0)
		tw.tween_property(_stage, "position", Vector2(randf_range(-f, f), randf_range(-f, f)), 0.03)
	tw.tween_property(_stage, "position", Vector2.ZERO, 0.04)


func _float_text(text: String, at: Vector2, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_outline_color", Color("#2a1a10"))
	l.add_theme_constant_override("outline_size", 6)
	_fx.add_child(l)
	l.position = at
	var tw := create_tween().set_parallel()
	tw.tween_property(l, "position:y", at.y + 40, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 1.0).set_delay(0.4)
	tw.chain().tween_callback(l.queue_free)
