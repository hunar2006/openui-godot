extends Control
## In-game example: Mira the shopkeeper. Her dialogue box is an OpenUIRenderer.
## The game exposes three tools (get_shop, buy, haggle) through the renderer's
## tool_handler, so Query() and Mutation() in her answers read and change real
## game state: gold, stock and the player's bag.
##
## Without an API key her lines are replayed from demo/replays/shop_*.oui.
## With a key (OPENUI_API_KEY, NEBIUS_API_KEY or OPENAI_API_KEY) she is played
## by the model, which is told about the tools in its system prompt.

const CHAT_SCENE := "res://demo/chat/chat_demo.tscn"
const REPLAY_DIR := "res://demo/replays/"
const FAREWELL := "root = Stack([TextContent(\"Safe travels, friend. Come back when your purse is heavier.\", \"large\"), Buttons([Button(\"Wait, show me your wares\", @ToAssistant(\"Show me your wares\"), \"secondary\")])])"

## Replay answers, matched by keywords in what the player says.
const LINES := [
	{"file": "shop_haggle", "keys": ["haggle", "price", "cheaper", "discount", "better", "deal", "offer"]},
	{"file": "shop_lore", "keys": ["marsh", "tell me", "story", "rumor", "rumour", "about", "news", "quest"]},
	{"file": "", "keys": ["bye", "farewell", "leave", "goodbye", "see you"]},
	{"file": "shop_wares", "keys": ["wares", "show", "buy", "items", "goods", "sell", "stock"]},
]

## Tool specs for the system prompt in live mode (same shape lang-core uses).
const TOOLS := [
	{"name": "get_shop", "description": "The shop's wares and the player's gold.",
		"inputSchema": {"type": "object", "properties": {}},
		"outputSchema": {"type": "object", "properties": {"gold": {"type": "number"}, "items": {"type": "array", "items": {"type": "object", "properties": {"name": {"type": "string"}, "price": {"type": "number"}, "stock": {"type": "number"}, "description": {"type": "string"}}}}}}},
	{"name": "buy", "description": "Buys one unit of an item at its list price. Fails without enough gold or stock.",
		"inputSchema": {"type": "object", "properties": {"item": {"type": "string"}}, "required": ["item"]},
		"outputSchema": {"type": "object", "properties": {"gold": {"type": "number"}, "item": {"type": "string"}}}},
	{"name": "haggle", "description": "Buys one unit for the offered price. Mira refuses offers under 80% of the list price.",
		"inputSchema": {"type": "object", "properties": {"item": {"type": "string"}, "offer": {"type": "number"}}, "required": ["item", "offer"]},
		"outputSchema": {"type": "object", "properties": {"gold": {"type": "number"}, "item": {"type": "string"}}}},
]

const PERSONA := "You are Mira, a warm, sly shopkeeper NPC in a fantasy game, speaking to the player. Keep every answer short and in character. Always answer in OpenUI Lang. Read the wares and gold with Query(\"get_shop\", {}, ...) and sell with Mutation(\"buy\", {item: $pick}) or Mutation(\"haggle\", {item: ..., offer: $offer}), followed by @Run of the shop query. Offer follow ups with Buttons that use @ToAssistant."

@export var starting_gold := 150

@onready var _world: ShopWorld = %World
@onready var _gold_label: Label = %GoldLabel
@onready var _bag_list: VBoxContainer = %BagList
@onready var _renderer: OpenUIRenderer = %Renderer
@onready var _scroll: ScrollContainer = %DialogueScroll
@onready var _player_line: Label = %PlayerLine
@onready var _input: LineEdit = %Say
@onready var _say_button: Button = %SayButton
@onready var _mode_label: Label = %ModeLabel
@onready var _back: Button = %Back
@onready var _client: OpenUIChatClient = %Client
@onready var _coin_icon: Label = %CoinIcon

var gold := 0
## name -> {price, stock, description}; insertion order is shelf order.
var wares: Dictionary = {
	"Healing Potion": {"price": 25, "stock": 5, "description": "Mends cuts, bruises and pride."},
	"Lantern": {"price": 15, "stock": 4, "description": "Keeps the wisps honest."},
	"Iron Sword": {"price": 90, "stock": 2, "description": "Sharp enough for bog trolls."},
	"Oak Shield": {"price": 60, "stock": 3, "description": "Heavy, but so are trolls."},
	"Map of the Marsh": {"price": 40, "stock": 1, "description": "The only honest map of the reed paths."},
}
## name -> count
var bag: Dictionary = {}


func _ready() -> void:
	gold = starting_gold
	_coin_icon.text = OpenUIIcons.glyph("coins")
	OpenUIIcons.use_icon_font(_coin_icon)
	_renderer.tool_handler = _query
	_renderer.mutation_handler = _purchase
	_renderer.assistant_message.connect(_on_choice)
	_client.renderer = _renderer
	_client.prompt_options = {"toolCalls": true, "tools": TOOLS}
	_client.extra_rules = PERSONA
	_client.response_started.connect(func() -> void: _world.talking = true)
	_client.response_finished.connect(func(_t: String) -> void: _world.talking = false)
	_client.request_failed.connect(_on_failed)
	_client.text_received.connect(func(_d: String, _f: String) -> void: _scroll.scroll_vertical = 0)
	_input.text_submitted.connect(say)
	_say_button.pressed.connect(func() -> void: say(_input.text))
	_back.pressed.connect(func() -> void: get_tree().change_scene_to_file(CHAT_SCENE))
	if OS.has_feature("web"):
		resized.connect(_fit_web)
		_fit_web()
		get_node("/root/WebDemo").attach(_client, true)
	update_mode()
	_refresh_hud()
	_player_line.visible = false
	# Opening the scene should never spend a visitor's credits.
	_client.replay(_load("shop_wares"))
	if OS.get_cmdline_user_args().has("--autoplay"):
		add_child(preload("res://demo/shop/shop_autopilot.gd").new())


## What the player says to Mira (typed, or a button in her dialogue box).
func say(text: String) -> void:
	text = text.strip_edges()
	if text == "" or _client.is_busy():
		return
	_input.text = ""
	_player_line.visible = true
	_player_line.text = "You: " + text
	_client.send(text, _replay_for(text))


func update_mode() -> void:
	_mode_label.text = "Live model" if _client.has_api_key() else "Replay"


func stop_response() -> void:
	# Discard unfinished tool calls and restore a usable local shop.
	_client.replay(_load("shop_wares"))


func _fit_web() -> void:
	var compact := size.x < 1100
	_world.scene_width = 1.0 if compact else 0.44
	_world.anchor_bottom = 0.45 if compact else 1.0
	$Dialogue.anchor_left = 0.0 if compact else 0.45
	$Dialogue.anchor_top = 0.36 if compact else 0.0
	$BagPanel.anchor_top = 0.36 if compact else 1.0
	$BagPanel.anchor_bottom = $BagPanel.anchor_top
	$BagPanel.offset_left = size.x - 240.0 if compact else 16.0
	$BagPanel.offset_right = size.x - 16.0 if compact else 280.0
	$BagPanel.offset_top = -130.0 if compact else -150.0
	$BagPanel.offset_bottom = -8.0 if compact else -16.0


func _on_choice(message: String, _context: Variant, _form_state: Variant) -> void:
	say(message)


func _replay_for(text: String) -> String:
	var lower := text.to_lower()
	for line in LINES:
		for key in line["keys"]:
			if lower.contains(key):
				return _load(line["file"])
	return _load("shop_wares")


func _load(file: String) -> String:
	if file == "":
		return FAREWELL
	return FileAccess.get_file_as_string(REPLAY_DIR + file + ".oui")


func _on_failed(message: String) -> void:
	_world.talking = false
	_renderer.set_text("root = TextCallout(\"danger\", \"Mira looks puzzled\", %s)" % JSON.stringify(message), true)


# ---------------------------------------------------------------------------
# Game tools, called by Query() and Mutation() in Mira's answers.

func _query(tool: String, _args: Dictionary) -> Dictionary:
	if tool != "get_shop":
		return {"error": "Ask Mira before buying."}
	var items: Array = []
	for item_name in wares:
		var w: Dictionary = wares[item_name]
		items.append({"name": item_name, "price": w["price"], "stock": w["stock"], "description": w["description"]})
	return {"gold": gold, "items": items}


func _purchase(tool: String, args: Dictionary) -> Dictionary:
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
	return {"error": "Mira doesn't know how to " + tool + "."}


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
	bag[item] = int(bag.get(item, 0)) + 1
	_refresh_hud()
	_float_text("-%d gold" % price)
	return {"gold": gold, "item": item}


func _refresh_hud() -> void:
	_gold_label.text = "%d gold" % gold
	var stock := {}
	for item_name in wares:
		stock[item_name] = wares[item_name]["stock"]
	_world.stock = stock
	for c in _bag_list.get_children():
		c.queue_free()
	if bag.is_empty():
		var empty := Label.new()
		empty.text = "Empty, for now."
		empty.theme_type_variation = &"OpenUIMuted"
		_bag_list.add_child(empty)
	for item_name in bag:
		var row := Label.new()
		row.text = "%s  x%d" % [item_name, bag[item_name]]
		_bag_list.add_child(row)


func _float_text(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color("#f5c95a"))
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_outline_color", Color("#2a1a10"))
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	l.position = _gold_label.get_global_rect().position + Vector2(0, 44)
	var tween := create_tween().set_parallel()
	tween.tween_property(l, "position:y", l.position.y + 40, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(l, "modulate:a", 0.0, 1.0).set_delay(0.3)
	tween.chain().tween_callback(l.queue_free)
