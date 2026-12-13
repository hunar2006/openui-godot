extends RefCounted
## Renderer tests: every fixture renders at every streamed prefix without
## errors, nodes are reused while streaming, and actions, forms, state,
## queries and custom components behave like the React runtime.

var t: Object
var tree: SceneTree


func run(runner: Object) -> void:
	t = runner
	tree = runner as SceneTree
	OpenUIRemoteImage.allow_network = false
	_test_builders_cover_library()
	_test_fixtures_stream()
	_test_reuse()
	_test_form_and_actions()
	_test_state_set_reset()
	_test_bindings()
	_test_open_url()
	_test_queries()
	_test_custom_component()
	_test_theme_swap()
	_test_shop_demo()


func _renderer() -> OpenUIRenderer:
	var r := OpenUIRenderer.new()
	r.size = Vector2(900, 700)
	r.animate_appear = false
	r.open_urls = false
	tree.root.add_child(r)
	return r


func _done(r: OpenUIRenderer) -> void:
	tree.root.remove_child(r)
	r.free()


func _find(node: Node, cls: String, text := "") -> Node:
	for c in node.find_children("*", cls, true, false):
		if text == "" or (c.get("text") != null and str(c.get("text")).contains(text)):
			return c
	return null


## True when any Label or RichTextLabel under [param node] shows [param text].
func _has_text(node: Node, text: String) -> bool:
	for c in node.find_children("*", "Control", true, false):
		if (c is Label and (c as Label).text.contains(text)) or (c is RichTextLabel and (c as RichTextLabel).get_parsed_text().contains(text)):
			return true
	return false


func _count(node: Node) -> int:
	return node.find_children("*", "Control", true, false).size()


func _test_builders_cover_library() -> void:
	var lib := OpenUILibrary.default_library()
	var data_only: Array = []
	for n in lib.component_names():
		if lib.get_builder(n) == null:
			data_only.append(n)
	t.check(data_only.size() == OpenUIDefaultBuilders.DATA_ONLY.size() and
			data_only.all(func(n: String) -> bool: return n in OpenUIDefaultBuilders.DATA_ONLY),
			"only data components lack a native builder", str(data_only))


func _test_fixtures_stream() -> void:
	var dir := "res://tests/fixtures/"
	var total_prefixes := 0
	var started := Time.get_ticks_msec()
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".oui"):
			continue
		var text := FileAccess.get_file_as_string(dir + f)
		var r := _renderer()
		var step := 1
		var i := step
		while i < text.length():
			r.set_text(text.substr(0, i), false)
			r.render_now()
			total_prefixes += 1
			i += step
		r.set_text(text, true)
		r.render_now()
		var nodes := _count(r)
		var root_ok := OpenUIValues.is_element(r.get_result().get("root"))
		t.check(not root_ok or nodes > 2, "fixture %s renders (%d controls)" % [f, nodes])
		_done(r)
	print("  rendered %d streamed prefixes in %.1fs" % [total_prefixes, (Time.get_ticks_msec() - started) / 1000.0])


func _test_reuse() -> void:
	var r := _renderer()
	var program := 'root = Stack([title, chart])\ntitle = TextContent("Sales", "large-heavy")\nchart = BarChart(["Q1", "Q2", "Q3"], [Series("2025", [10, 20, 30])])\n'
	r.set_text(program.substr(0, 60))
	r.render_now()
	var first := _find(r, "RichTextLabel")
	r.set_text(program, true)
	r.render_now()
	t.check(first != null and is_instance_valid(first) and _find(r, "RichTextLabel") == first, "streaming reuses existing nodes")
	t.check(_find(r, "OpenUIChart") != null, "BarChart becomes an OpenUIChart")
	var chart := _find(r, "OpenUIChart") as OpenUIChart
	t.check(chart != null and chart.series.size() == 1 and chart.labels.size() == 3, "chart gets labels and series")
	_done(r)


func _test_form_and_actions() -> void:
	var r := _renderer()
	var got: Array = []
	r.assistant_message.connect(func(msg: String, _c: Variant, form: Variant) -> void: got.append([msg, form]))
	r.set_text('root = Form("signup", Buttons([Button("Join", @ToAssistant("Signed up"))]), [FormControl("Email", Input("email", "you@x.com", "email", {required: true, email: true}))])', true)
	r.render_now()
	var button := _find(r, "Button", "Join") as Button
	t.check(button != null and not button.disabled, "form button rendered and enabled after streaming")
	button.pressed.emit()
	r.render_now()
	t.check(got.is_empty(), "required field blocks the primary button")
	var error := _find(r, "Label", "required") as Label
	t.check(error != null and error.visible, "validation error shown under the field", "labels: " + str(r.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)))
	var input := _find(r, "LineEdit") as LineEdit
	input.text = "not-an-email"
	input.text_changed.emit(input.text)
	button.pressed.emit()
	t.check(got.is_empty(), "email rule blocks an invalid address")
	input.text = "ada@example.com"
	input.text_changed.emit(input.text)
	button.pressed.emit()
	t.check(got.size() == 1 and got[0][0] == "Signed up" and got[0][1] == {"email": "ada@example.com"}, "@ToAssistant sends the message with form values", str(got))
	t.check(r.get_form_values("signup") == {"email": "ada@example.com"}, "get_form_values returns field values")

	var events: Array = []
	r.action.connect(func(e: Dictionary) -> void: events.append(e))
	r.set_text('root = Buttons([Button("Tell me more")])', true)
	r.render_now()
	(_find(r, "Button", "Tell me more") as Button).pressed.emit()
	t.check(events.size() == 1 and events[0]["type"] == "continue_conversation" and events[0]["humanFriendlyMessage"] == "Tell me more", "button without action continues the conversation with its label")
	_done(r)


func _test_state_set_reset() -> void:
	var r := _renderer()
	r.set_text('$count = 0\nroot = Stack([TextContent("Count: " + $count), Button("Add", Action([@Set($count, $count + 1)])), Button("Reset", @Reset($count))])', true)
	r.render_now()
	(_find(r, "Button", "Add") as Button).pressed.emit()
	(_find(r, "Button", "Add") as Button).pressed.emit()
	r.render_now()
	t.check(r.get_state().get("$count") == 2.0, "@Set updates state", str(r.get_state()))
	t.check(_find(r, "RichTextLabel", "Count: 2") != null, "text bound to state re-renders")
	(_find(r, "Button", "Reset") as Button).pressed.emit()
	t.check(r.get_state().get("$count") == 0.0, "@Reset restores the declared default")
	_done(r)


func _test_bindings() -> void:
	var r := _renderer()
	var changes: Array = []
	r.state_changed.connect(func(n: String, v: Variant) -> void: changes.append([n, v]))
	r.set_text('$name = "Ada"\nroot = Stack([Input("name", "Name", "text", {}, $name), TextContent("Hello " + $name), Slider("vol", "discrete", 0, 10, 1, [3])])', true)
	r.render_now()
	var input := _find(r, "LineEdit") as LineEdit
	t.check(input.text == "Ada", "bound input shows the state value")
	input.text = "Grace"
	input.text_changed.emit("Grace")
	r.render_now()
	t.check(r.get_state()["$name"] == "Grace" and _find(r, "RichTextLabel", "Hello Grace") != null, "typing writes through the $binding")
	var slider := _find(r, "HSlider") as HSlider
	t.check(slider != null and slider.value == 3.0, "slider uses defaultValue")
	_done(r)


func _test_open_url() -> void:
	var r := _renderer()
	var urls: Array = []
	r.url_requested.connect(func(u: String) -> void: urls.append(u))
	r.set_text('root = Button("Docs", @OpenUrl("https://www.openui.com"))', true)
	r.render_now()
	(_find(r, "Button", "Docs") as Button).pressed.emit()
	t.check(urls == ["https://www.openui.com"], "@OpenUrl emits url_requested")
	t.check(OpenUIRenderer.is_safe_url("https://a.com") and OpenUIRenderer.is_safe_url("http://a.com/x"), "http and https are allowed")
	t.check(not OpenUIRenderer.is_safe_url("javascript:alert(1)") and not OpenUIRenderer.is_safe_url("file:///etc/passwd") and not OpenUIRenderer.is_safe_url("steam://run/1"), "other schemes are never opened")
	t.check(not OpenUIRenderer.is_safe_url("https:///path") and not OpenUIRenderer.is_safe_url("http://example.org\nx"), "links need a host and no whitespace")
	_done(r)


func _test_queries() -> void:
	var r := _renderer()
	var calls: Array = []
	r.tool_handler = func(tool: String, args: Dictionary) -> Variant:
		calls.append([tool, args])
		if tool == "list_items":
			return {"names": ["Sword", "Shield"], "prices": [120, 80]}
		return {"ok": true}
	r.set_text('items = Query("list_items", {}, {names: [], prices: []})\nbuy = Mutation("buy", {item: "Sword"})\nroot = Stack([Table([Col("Item", items.names), Col("Price", items.prices, "number")]), Button("Buy", Action([@Run(buy), @Run(items)]))])', true)
	r.render_now()
	r.render_now()
	t.check(calls.size() >= 1 and calls[0][0] == "list_items", "Query calls the tool handler", str(calls))
	t.check(_find(r, "Label", "Sword") != null, "query result fills the table")
	(_find(r, "Button", "Buy") as Button).pressed.emit()
	r.render_now()
	t.check(calls.any(func(c: Array) -> bool: return c[0] == "buy" and c[1] == {"item": "Sword"}), "@Run(mutation) calls the tool with its args", str(calls))
	_done(r)


class StarsBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		return Label.new()

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		(node as Label).text = "★".repeat(int(num_prop(props, "stars")))


func _test_custom_component() -> void:
	var r := _renderer()
	var lib := OpenUILibrary.default_library().duplicate_library()
	lib.register_component("Stars", {"stars": {"type": "number"}}, ["stars"], "Star rating", StarsBuilder.new())
	r.library = lib
	r.set_text('root = Card([CardHeader("Review"), Stars(4)])', true)
	r.render_now()
	t.check(_find(r, "Label", "★★★★") != null, "custom component renders with its builder")
	_done(r)


func _test_theme_swap() -> void:
	var r := _renderer()
	r.theme = load("res://addons/openui/theme/openui_theme_light.tres")
	r.set_text('root = Card([TextContent("Light")])', true)
	r.render_now()
	t.check(r.theme != null and _find(r, "RichTextLabel", "Light") != null, "light theme can be swapped in")
	_done(r)


## The shopkeeper demo: Query/Mutation in Mira's lines change real game state.
func _test_shop_demo() -> void:
	var shop: Control = load("res://demo/shop/shop_demo.tscn").instantiate()
	tree.root.add_child(shop)
	var r: OpenUIRenderer = shop.get_node("%Renderer")
	(shop.get_node("%Client") as OpenUIChatClient).cancel()
	r.animate_appear = false
	r.set_text('order = Query("buy", {item: "Healing Potion"})\nroot = TextContent("Look around")', true)
	r.render_now()
	t.check(shop.get("gold") == 150 and shop.get("bag").is_empty() and r.get_query_status("order").status == "error",
			"a query cannot make a purchase without a player action")
	r.clear()
	r.set_text(FileAccess.get_file_as_string("res://demo/replays/shop_wares.oui"), true)
	r.render_now()
	r.render_now()
	t.check(_find(r, "Label", "Map of the Marsh") != null, "shop table is filled from get_shop")
	var pick := _find(r, "OptionButton") as OptionButton
	for i in pick.item_count:
		if pick.get_item_text(i) == "Iron Sword":
			pick.select(i)
			pick.item_selected.emit(i)
	(_find(r, "Button", "Buy") as Button).pressed.emit()
	r.render_now()
	t.check(shop.get("gold") == 60 and shop.get("bag") == {"Iron Sword": 1}, "Buy runs the buy tool on game state", "gold=%s bag=%s" % [shop.get("gold"), shop.get("bag")])
	t.check(_find(r, "Label", "Sold!") != null, "mutation status shows the success callout")
	r.set_text(FileAccess.get_file_as_string("res://demo/replays/shop_haggle.oui"), true)
	r.render_now()
	var slider := _find(r, "HSlider") as HSlider
	slider.value = 15
	r.render_now()
	(_find(r, "Button", "Make the offer") as Button).pressed.emit()
	r.render_now()
	t.check(shop.get("gold") == 60 and _has_text(r, "Not for less than 20"), "a low offer is refused with the tool's error")
	slider.value = 21
	r.render_now()
	t.check(_has_text(r, "I can live with that"), "slider binding feeds $offer[0] into the verdict")
	(_find(r, "Button", "Make the offer") as Button).pressed.emit()
	r.render_now()
	t.check(shop.get("gold") == 39, "a fair offer buys at the offered price", "gold=%s" % shop.get("gold"))
	tree.root.remove_child(shop)
	shop.free()
