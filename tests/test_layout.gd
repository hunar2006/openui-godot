extends RefCounted
## Layout component tests: streaming follow and click preservation for Tabs and
## Accordion, clickable StepsItem links, Carousel navigation and Modal scroll
## and dismissal.

var t: Object
var tree: SceneTree


func run(runner: Object) -> void:
	t = runner
	tree = runner as SceneTree
	OpenUIRemoteImage.allow_network = false
	_test_tabs_streaming_and_clicks()
	_test_accordion_single_open_and_streaming()
	_test_steps_item_links()
	await _test_distributed_spacing()
	await _test_card_activation()
	await _test_card_layout()
	await _test_card_content()
	await _test_carousel_nav()
	await _test_modal_scroll_and_dismiss()


func _renderer(viewport: Viewport = null) -> OpenUIRenderer:
	var r := OpenUIRenderer.new()
	r.size = Vector2(900, 700)
	r.animate_appear = false
	r.open_urls = false
	if viewport == null:
		viewport = tree.root
	viewport.add_child(r)
	return r


func _done(r: OpenUIRenderer) -> void:
	tree.root.remove_child(r)
	r.free()


func _find(node: Node, cls: String, text := "") -> Node:
	for c in node.find_children("*", cls, true, false):
		if text == "" or (c.get("text") != null and str(c.get("text")).contains(text)):
			return c
	return null


func _test_distributed_spacing() -> void:
	var r := _renderer()
	for container in ["Stack", "Card"]:
		for mode in ["between", "around", "evenly"]:
			var args := ', "clear"' if container == "Card" else ""
			r.set_text('root = %s([Button("A"), Button("A much wider label"), Button("OK")]%s, "row", "none", "center", "%s")' % [container, args, mode], true)
			r.render_now()
			await tree.process_frame
			await tree.process_frame
			var buttons := r.find_children("*", "Button", true, false)
			var first := buttons[0] as Button
			var middle := buttons[1] as Button
			var last := buttons[2] as Button
			var left := first.position.x
			var right := (first.get_parent() as Control).size.x - last.get_rect().end.x
			var gap := middle.position.x - first.get_rect().end.x
			var gap2 := last.position.x - middle.get_rect().end.x
			var factor: float = {"between": 0.0, "around": 0.5, "evenly": 1.0}[mode]
			t.check(gap > 0 and absf(gap - gap2) < 2 and absf(left - right) < 2 and absf(left - gap * factor) < 2,
					"%s distributes free space for %s regardless of button widths" % [container, mode],
					str([left, gap, gap2, right]))
	_done(r)


func _accordion_headers(r: OpenUIRenderer) -> Array[Button]:
	var out: Array[Button] = []
	for c in r.find_children("Header", "Button", true, false):
		if c is Button and c.get_parent().has_node("Content"):
			out.append(c as Button)
	return out


func _open_indices(headers: Array[Button]) -> Array[int]:
	var out: Array[int] = []
	for i in headers.size():
		var h := headers[i]
		var content := h.get_parent().get_node("Content") as Control
		if h.button_pressed and content.visible:
			out.append(i)
	return out


func _test_tabs_streaming_and_clicks() -> void:
	# Complete render opens on the first tab.
	var r := _renderer()
	r.set_text('root = Tabs([TabItem("a", "First", [TextContent("One")]), TabItem("b", "Second", [TextContent("Two")])])', true)
	r.render_now()
	var tabs := _find(r, "TabContainer") as TabContainer
	t.check(tabs != null and tabs.get_tab_count() == 2 and tabs.current_tab == 0, "complete Tabs starts on first tab")
	_done(r)

	# Forward ref streaming follows whichever tab receives new content.
	r = _renderer()
	var p1 := 'root = Tabs([t1, t2])\nt1 = TabItem("a", "React", [c1])\n'
	var p2 := p1 + 't2 = TabItem("b", "Vue", [c2])\n'
	var p3 := p2 + 'c1 = TextContent("React body")\n'
	var p4 := p3 + 'c2 = TextContent("Vue body")\n'
	r.set_text(p1, false)
	r.render_now()
	tabs = _find(r, "TabContainer") as TabContainer
	t.check(tabs != null and tabs.current_tab == 0, "Tabs selects first tab as it streams")
	r.set_text(p2, false)
	r.render_now()
	t.check(tabs.current_tab == 1, "Tabs follows newly streamed tab header")
	r.set_text(p3, false)
	r.render_now()
	t.check(tabs.current_tab == 0, "Tabs follows first tab when its content streams in")
	r.set_text(p4, false)
	r.render_now()
	t.check(tabs.current_tab == 1, "Tabs follows second tab when its content streams in")
	r.set_text(p4, true)
	r.render_now()
	t.check(tabs.current_tab == 1, "Tabs keeps active tab when stream finishes")
	_done(r)

	# Clicking a tab while streaming locks selection and never steals clicks.
	r = _renderer()
	r.set_text('root = Tabs([TabItem("a", "First", [TextContent("One")]), TabItem("b", "Second", [TextContent("Tw")])])', false)
	r.render_now()
	tabs = _find(r, "TabContainer") as TabContainer
	t.check(tabs.current_tab == 1, "Tabs follows second tab while streaming inline")
	tabs.current_tab = 0
	r.set_text('root = Tabs([TabItem("a", "First", [TextContent("One")]), TabItem("b", "Second", [TextContent("Two")]), TabItem("c", "Third", [TextContent("Three")])])', false)
	r.render_now()
	t.check(tabs.get_tab_count() == 3 and tabs.current_tab == 0, "Tabs does not steal user tab selection while streaming")
	_done(r)

	# Clicking the already active tab pins it against later streamed tabs.
	r = _renderer()
	r.set_text('root = Tabs([TabItem("a", "First", [TextContent("One")]), TabItem("b", "Second", [TextContent("Two")])])', false)
	r.render_now()
	tabs = _find(r, "TabContainer") as TabContainer
	tabs.tab_clicked.emit(tabs.current_tab)
	r.set_text('root = Tabs([TabItem("a", "First", [TextContent("One")]), TabItem("b", "Second", [TextContent("Two")]), TabItem("c", "Third", [TextContent("Three")])])', false)
	r.render_now()
	t.check(tabs.current_tab == 1, "clicking the active tab pins it while streaming")
	_done(r)


func _test_accordion_single_open_and_streaming() -> void:
	# Complete render opens only the first section, and toggles keep at most one open.
	var r := _renderer()
	r.set_text('root = Accordion([AccordionItem("q1", "One", [TextContent("A")]), AccordionItem("q2", "Two", [TextContent("B")]), AccordionItem("q3", "Three", [TextContent("C")])])', true)
	r.render_now()
	var headers := _accordion_headers(r)
	t.check(headers.size() == 3 and _open_indices(headers) == [0], "complete Accordion opens only the first section")
	headers[1].button_pressed = true
	t.check(_open_indices(headers) == [1], "opening a second Accordion section closes the first")
	headers[1].button_pressed = false
	t.check(_open_indices(headers).is_empty(), "clicking the open Accordion section collapses all")
	r.render_now()
	t.check(_open_indices(headers).is_empty(), "re-render keeps Accordion collapsed after user closed it")
	_done(r)

	# Streaming follows new content and stops once the user clicks.
	r = _renderer()
	var s1 := 'root = Accordion([a1, a2, a3])\na1 = AccordionItem("1", "First", [c1])\n'
	var s2 := s1 + 'a2 = AccordionItem("2", "Second", [c2])\n'
	var s3 := s2 + 'c1 = TextContent("First body")\n'
	var s4 := s3 + 'c2 = TextContent("Second body")\n'
	var s5 := s4 + 'a3 = AccordionItem("3", "Third", [TextContent("Third body")])\n'
	r.set_text(s1, false)
	r.render_now()
	t.check(_open_indices(_accordion_headers(r)) == [0], "Accordion opens first streamed section")
	r.set_text(s2, false)
	r.render_now()
	t.check(_open_indices(_accordion_headers(r)) == [1], "Accordion follows newly streamed section")
	r.set_text(s3, false)
	r.render_now()
	t.check(_open_indices(_accordion_headers(r)) == [0], "Accordion follows section receiving streamed content")
	r.set_text(s4, false)
	r.render_now()
	t.check(_open_indices(_accordion_headers(r)) == [1], "Accordion switches to next section receiving content")
	# User picks section 0; streaming section 3 must not steal focus.
	_accordion_headers(r)[0].button_pressed = true
	r.set_text(s5, false)
	r.render_now()
	t.check(_open_indices(_accordion_headers(r)) == [0], "Accordion does not steal user click when new sections stream")
	r.set_text(s5, true)
	r.render_now()
	t.check(_open_indices(_accordion_headers(r)) == [0], "Accordion preserves user choice after stream completes")
	_done(r)


func _test_steps_item_links() -> void:
	var r := _renderer()
	var urls: Array[String] = []
	r.url_requested.connect(func(u: String) -> void: urls.append(u))
	r.set_text('root = Steps([StepsItem("Install", "See [OpenUI docs](https://www.openui.com)")])', true)
	r.render_now()
	var details := _find(r, "RichTextLabel") as RichTextLabel
	t.check(details != null and details.get_parsed_text().contains("OpenUI docs"), "StepsItem renders markdown link text")
	if details != null:
		details.meta_clicked.emit("https://www.openui.com")
	t.check(urls == ["https://www.openui.com"], "StepsItem link click emits url_requested", str(urls))
	_done(r)


func _click(control: Control) -> void:
	var viewport := control.get_viewport()
	var center := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = center
	motion.global_position = center
	viewport.push_input(motion, true)
	if control is BaseButton:
		t.check(control.is_hovered(), "the simulated pointer reaches the footer button")
	_mouse(viewport, center, true)
	_mouse(viewport, center, false)


func _mouse(viewport: Viewport, at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	viewport.push_input(event, true)


func _test_card_activation() -> void:
	# A standalone viewport computes hover from injected coordinates rather
	# than the desktop cursor. Godot 4.5 checks hover on button down.
	var viewport := SubViewport.new()
	viewport.size = Vector2i(900, 700)
	tree.root.add_child(viewport)
	if viewport.has_method("notify_mouse_entered"):
		viewport.call("notify_mouse_entered")
	var r := _renderer(viewport)
	var messages: Array = []
	r.assistant_message.connect(func(message: String, context: Variant, _form: Variant) -> void:
		messages.append([message, context]))
	var program := 'root = VisualCardBlock([VisualCardItem(BoldText("text", "Harbor", "Lisbon", "text", "sm"), "sea", null, Tag("View"))], "grid", true, @ToAssistant("Details", "Trip"))'
	r.set_text(program)
	r.render_now()
	await tree.process_frame
	await tree.process_frame
	var card := r.find_child("Items", true, false).get_child(0) as Control
	var body := card.get_node("Col/BodyPanel") as Control
	_click(body)
	t.check(messages.is_empty(), "a click through the panel cannot run an unfinished card action")
	r.finish()
	r.render_now()
	_click(body)
	var expected := {"itemIndex": 0.0, "itemId": "sea", "itemTag": "View", "itemBody": "Harbor", "itemBodySubtext": "Lisbon"}
	t.check(messages.size() == 1 and messages[0][0] == "Details" and messages[0][1].begins_with("Trip\nSelected item: ") and
			JSON.parse_string(messages[0][1].trim_prefix("Trip\nSelected item: ")) == expected,
			"a nested panel click carries visual card details and preserves the original context", str(messages))
	# Pressing alone does nothing. Releasing elsewhere cancels the click.
	var inside := body.get_global_rect().get_center()
	_mouse(viewport, inside, true)
	t.check(messages.size() == 1, "pressing a card waits for release")
	_mouse(viewport, card.get_global_rect().end + Vector2(20, 20), false)
	t.check(messages.size() == 1, "dragging off a card cancels the click")
	_mouse(viewport, inside, false)
	t.check(messages.size() == 1, "a stray release does not activate a card")
	_mouse(viewport, inside, true)
	_mouse(viewport, card.get_global_rect().position + Vector2(30, 60), false)
	t.check(messages.size() == 2, "releasing on another part of the same card activates it")
	messages.resize(1)
	card.grab_focus()
	var accept := InputEventAction.new()
	accept.action = &"ui_accept"
	accept.pressed = true
	viewport.push_input(accept, true)
	t.check(messages.size() == 2 and messages[1] == messages[0], "keyboard activation sends the same card context once")

	messages.clear()
	r.set_text('root = CompositeCardBlock([CompositeCardItem("tour", Text("text", "Walking tour", "Central", "text", "sm"), [Image("Bridge", "")], {price: BoldText("number", "12"), button: Button("Book")})], "grid", true, @ToAssistant("Details"))', true)
	r.render_now()
	await tree.process_frame
	await tree.process_frame
	_click(_find(r, "OpenUIRemoteImage") as Control)
	t.check(messages.size() == 1 and messages[0][0] == "Details" and
			JSON.parse_string(messages[0][1].trim_prefix("Selected item: ")) == {
				"itemIndex": 0.0, "itemId": "tour", "itemHeaderTitle": "Walking tour", "itemHeaderSubtitle": "Central",
				"itemBodyCount": 1.0, "itemFooterPrice": "12", "itemFooterButtonLabel": "Book"},
			"image clicks include the composite header and footer", str(messages))
	messages.clear()
	_click(_find(r, "Button", "Book") as Control)
	t.check(messages == [["Book", null]], "a footer button does not also activate the card", str(messages))
	messages.clear()
	(_find(r, "Button", "Book") as Control).grab_focus()
	viewport.push_input(accept, true)
	var release := accept.duplicate() as InputEventAction
	release.pressed = false
	viewport.push_input(release, true)
	t.check(messages == [["Book", null]], "keyboard activation of a footer button leaves the card alone", str(messages))

	# A link opens on its own. Plain text beside it still activates the card.
	messages.clear()
	var urls: Array[String] = []
	r.url_requested.connect(func(u: String) -> void: urls.append(u))
	r.set_text('root = ContextCardBlock([ContextCardItem("g", "Guide", "[Reference manual](https://example.com) with plain words after it")], "grid", true, @ToAssistant("Open"))', true)
	r.render_now()
	await tree.process_frame
	await tree.process_frame
	var rich := _find(r, "RichTextLabel") as RichTextLabel
	var line := rich.get_global_rect().position + Vector2(0, rich.size.y / 2.0)
	for pressed: bool in [true, false]:
		_mouse(viewport, line + Vector2(12, 0), pressed)
	t.check(urls == ["https://example.com"] and messages.is_empty(), "a link in a card body opens without activating the card", "%s %s" % [urls, messages])
	for pressed: bool in [true, false]:
		_mouse(viewport, line + Vector2(rich.get_content_width() - 12, 0), pressed)
	t.check(urls.size() == 1 and messages.size() == 1, "plain text beside a link activates the card", "%s %s" % [urls, messages])
	viewport.free()


func _test_card_layout() -> void:
	var r := _renderer()
	var cards: PackedStringArray = []
	for i in 5:
		cards.append('OverviewCardItem(null, Text("text", "Card %d"), MetricIndicatorInline("%d"))' % [i, i])
	var four := 'root = OverviewCardBlock([%s], "grid", %s)'
	r.set_text(four % [", ".join(cards.slice(0, 4)), "true"], true)
	r.render_now()
	t.check(await _card_rows(r) == [2, 2], "four cards split into two even rows", str(await _card_rows(r)))
	r.set_text(four % [", ".join(cards), "true"], true)
	r.render_now()
	t.check(await _card_rows(r) == [3, 2], "five cards use rows of three and two")
	r.size.x = 600
	t.check(await _card_rows(r) == [2, 2, 1], "a narrow grid falls back to two columns")
	var items := r.find_child("Items", true, false) as Control
	t.check(absf((items.get_child(4) as Control).size.x - items.size.x) < 2.0, "the odd last card fills its row")
	r.size.x = 400
	t.check(await _card_rows(r) == [1, 1, 1, 1, 1], "a phone width grid stacks its cards")
	r.set_text(four % [", ".join(cards), "false"], true)
	r.render_now()
	t.check(await _card_rows(r) == [3, 2], "responsive false keeps the full column count")
	r.size.x = 900
	r.set_text('root = OverviewCardBlock([%s], "carousel")' % ", ".join(cards), true)
	r.render_now()
	await tree.process_frame
	items = r.find_child("Items", true, false) as Control
	t.check((items.get_child(0) as Control).custom_minimum_size.x == 240.0, "overview carousel cards use the React width")
	r.size.x = 400
	await tree.process_frame
	await tree.process_frame
	t.check((items.get_child(0) as Control).custom_minimum_size.x == 200.0, "narrow carousels use smaller cards")
	_done(r)


func _card_rows(r: OpenUIRenderer) -> Array[int]:
	for i in 4:
		await tree.process_frame
	var rows := {}
	for c in r.find_child("Items", true, false).get_children():
		var y := roundi((c as Control).position.y)
		rows[y] = int(rows.get(y, 0)) + 1
	var out: Array[int] = []
	out.assign(rows.values())
	return out


func _test_card_content() -> void:
	var r := _renderer()
	var program := 'root = CompositeCardBlock([CompositeCardItem("a", null, [Text("text", "Body", null, "text", "lg"), BarChart(["A", "B"], [Series("S", [1, 2])], "grouped", "", "", 360), ListBlock([ListItem("Step", "Details")]), EntityList([{left: "Seats", right: "4"}], "default", {left: "Head", right: "er"}), TagBlock(["New"], "lg")], {button: Button("Book")})])'
	for complete: bool in [false, true, true]:
		r.set_text(program, complete)
		r.render_now()
	var value := _find(r, "Label", "Body") as Label
	t.check(value.get_theme_font_size("font_size") == 12, "composite body text uses the smallest size")
	t.check((_find(r, "OpenUIChart") as Control).custom_minimum_size.y == 180.0, "composite charts are 180 pixels high")
	t.check(_find(r, "Label", "Head") == null, "composite entity lists drop their header")
	t.check((_find(r, "Label", "Details") as Control).is_visible_in_tree(), "compact lists keep their subtitles")
	t.check((_find(r, "Label", "New") as Label).get_theme_font_size("font_size") == 11, "composite tags are small")
	t.check((_find(r, "Button", "Book") as Control).custom_minimum_size.y == 30.0, "composite footer buttons are small")

	# The overrides work on copies, so shared elements keep their own props.
	var element := {"type": "element", "typeName": "Text", "partial": false, "props": {"value": "x", "size": "lg"}}
	var compact: Dictionary = OpenUICardComponents.with_props(element, {"size": "xs"})
	t.check(element["props"]["size"] == "lg" and compact["props"] == {"value": "x", "size": "xs"}, "compact props never change the source element")

	# Right hand text gets room, and a chevron marks clickable cards without it.
	var snippet := 'root = SnippetCardBlock([SnippetCardItem(null, IconText(Icon("star"), "info", "m", "Revenue"), Text("text", "Twelve")), SnippetCardItem(null, IconText(Icon("star"), "info", "m", "Open"))], "grid", true%s)'
	r.set_text(snippet % ', @ToAssistant("Go")', false)
	r.render_now()
	await tree.process_frame
	await tree.process_frame
	t.check((_find(r, "Label", "Twelve") as Control).size.x > 60.0, "snippet values have room to stay on one line")
	var chevrons := r.find_children("Chevron", "Label", true, false)
	t.check(chevrons.size() == 2 and not chevrons[0].visible and not chevrons[1].visible, "streaming cards show no chevron")
	r.finish()
	r.render_now()
	t.check(not chevrons[0].visible and chevrons[1].visible, "only the clickable snippet without a value shows a chevron")
	r.set_text(snippet % "", true)
	r.render_now()
	t.check(not (r.find_children("Chevron", "Label", true, false)[1] as Control).visible, "static cards show no chevron")
	_done(r)


func _test_carousel_nav() -> void:
	var r := _renderer()
	r.set_text('root = Carousel([[TextContent("Only")]])', true)
	r.render_now()
	var prev := r.find_child("Prev", true, false) as Button
	var next := r.find_child("Next", true, false) as Button
	t.check(prev != null and next != null and not prev.visible and not next.visible, "single slide Carousel hides prev and next buttons")
	_done(r)

	r = _renderer()
	r.set_text('root = Carousel([[TextContent("One")], [TextContent("Two")], [TextContent("Three")], [TextContent("Four")]])', true)
	r.render_now()
	await tree.process_frame
	await tree.process_frame
	var scroll := _find(r, "ScrollContainer") as ScrollContainer
	prev = r.find_child("Prev", true, false) as Button
	next = r.find_child("Next", true, false) as Button
	t.check(scroll != null and prev.visible and next.visible, "multi slide Carousel shows prev and next buttons")
	t.check(prev.disabled and not next.disabled, "Carousel starts with prev disabled and next enabled")
	next.pressed.emit()
	t.check(scroll.scroll_horizontal > 0 and not prev.disabled, "Carousel next button scrolls forward and enables prev")
	prev.pressed.emit()
	t.check(scroll.scroll_horizontal == 0 and prev.disabled, "Carousel prev button scrolls back to start")
	_done(r)


func _test_modal_scroll_and_dismiss() -> void:
	# Tall content lives inside a vertical ScrollContainer.
	var r := _renderer()
	var lines: PackedStringArray = []
	for i in 30:
		lines.append('TextContent("Line %d")' % i)
	r.set_text('root = Modal("Long", true, [%s], "md")' % ", ".join(lines), true)
	r.render_now()
	await tree.process_frame
	var popup := _find(r, "PopupPanel") as PopupPanel
	var scroll := _find(popup, "ScrollContainer") as ScrollContainer
	t.check(scroll != null and scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO and scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "Modal wraps content in a vertical ScrollContainer")
	t.check(scroll != null and scroll.custom_minimum_size.y <= 680.0, "Modal caps scroll viewport height for tall content")

	# Dismissing a Modal with literal true does not reopen on the next render.
	t.check(popup.visible, "Modal with literal true opens initially")
	var close := popup.find_child("Close", true, false) as Button
	close.pressed.emit()
	r.set_text('root = Modal("Long", true, [TextContent("Updated")], "md")', true)
	r.render_now()
	await tree.process_frame
	t.check(not popup.visible, "dismissed literal open Modal stays closed on render")

	# Turning literal open false and back to true allows it to open again.
	r.set_text('root = Modal("Long", false, [TextContent("Updated")], "md")', true)
	r.render_now()
	r.set_text('root = Modal("Long", true, [TextContent("Again")], "md")', true)
	r.render_now()
	await tree.process_frame
	t.check(popup.visible, "literal open Modal can open again after closing via prop")
	_done(r)

	# Reactive $open binding still writes false on close and reopens when set true.
	r = _renderer()
	r.set_text('$show = true\nroot = Modal("Bound", $show, [TextContent("Body")])', true)
	r.render_now()
	popup = _find(r, "PopupPanel") as PopupPanel
	close = popup.find_child("Close", true, false) as Button
	close.pressed.emit()
	r.render_now()
	t.check(r.get_state().get("$show") == false, "closing a bound Modal writes false to state")
	r.set_state("$show", true)
	r.render_now()
	await tree.process_frame
	t.check(popup.visible, "setting bound state true reopens Modal")
	_done(r)
