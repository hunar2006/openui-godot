extends RefCounted
## Regression tests for the gaps found in the PR #2 review: OptionCards rows
## and card layout, range values under min and max rules, scatter point
## conversion, and spreadsheet keys in EditableTable.

var t: Object
var tree: SceneTree


func run(runner: Object) -> void:
	t = runner
	tree = runner as SceneTree
	OpenUIRemoteImage.allow_network = false
	_test_option_card_rows()
	await _test_option_cards_render()
	_test_range_rules()
	_test_scatter_conversion()
	await _test_editable_table_keys()


func _renderer(width: float = 900.0) -> OpenUIRenderer:
	var r := OpenUIRenderer.new()
	r.size = Vector2(width, 600)
	r.animate_appear = false
	r.open_urls = false
	tree.root.add_child(r)
	return r


func _done(r: OpenUIRenderer) -> void:
	tree.root.remove_child(r)
	r.free()


func _test_option_card_rows() -> void:
	var G := OpenUIFormComponents.OptionCardGrid
	# Wide: React UI's getRowConfiguration(n, 3).
	var wide := {1: [1], 2: [2], 3: [3], 4: [2, 2], 5: [3, 2], 6: [3, 3], 7: [3, 2, 2], 8: [3, 2, 3], 10: [3, 3, 2, 2]}
	for n in wide:
		var got: Array = Array(G.row_sizes(n, 900.0))
		t.check(got == wide[n], "option card rows for %d wide" % n, str(got))
	t.check(Array(G.row_sizes(5, 600.0)) == [2, 2, 1], "option cards use two columns under 768 px")
	t.check(Array(G.row_sizes(3, 400.0)) == [1, 1, 1], "option cards stack under 480 px")
	t.check(G.row_sizes(0, 900.0).is_empty(), "no option cards, no rows")


func _test_option_cards_render() -> void:
	var r := _renderer()
	r.set_text('root = OptionCards("tier", "single", [a, b, c, d, e])\n'
		+ 'a = OptionCard("free", "**Free**", "For trying it out")\n'
		+ 'b = OptionCard("pro", "Pro", "For a small team with a much longer subtitle that wraps onto more lines")\n'
		+ 'c = OptionCard("biz", "Business")\n'
		+ 'd = OptionCard("ent", "Enterprise", "Talk to us")\n'
		+ 'e = OptionCard("edu", "Education")\n', true)
	r.render_now()
	await tree.process_frame
	await tree.process_frame
	var grid: Control = null
	for c in r.find_children("*", "Container", true, false):
		if c is OpenUIFormComponents.OptionCardGrid:
			grid = c
	t.check(grid != null, "OptionCards renders a card grid")
	if grid == null:
		_done(r)
		return
	var cards: Array = grid.get_children()
	t.check(cards.size() == 5, "five option cards render")
	if cards.size() == 5:
		var a := cards[0] as Control
		var b := cards[1] as Control
		var c := cards[2] as Control
		var d := cards[3] as Control
		t.check(is_equal_approx(a.position.y, b.position.y) and is_equal_approx(b.position.y, c.position.y), "first three cards share a row")
		t.check(d.position.y > a.position.y, "the last two cards start a new row")
		t.check(is_equal_approx(a.size.x, b.size.x) and is_equal_approx(a.size.y, b.size.y), "cards in a row share width and height")
		t.check(d.size.x > a.size.x, "a row of two gets wider cards", "%s vs %s" % [d.size.x, a.size.x])
		var title := a.find_children("*", "RichTextLabel", true, false)
		t.check(not title.is_empty() and (title[0] as RichTextLabel).text.contains("[b]"), "card titles keep inline markdown")
		t.check(grid.get_combined_minimum_size().y >= d.position.y + d.size.y - 1.0, "the grid reserves room for every row")
	_done(r)


func _test_range_rules() -> void:
	var min_rule := [{"type": "min", "arg": 15}]
	var max_rule := [{"type": "max", "arg": 25}]
	t.check(OpenUIFieldRules.validate([10, 20], min_rule) == "Must be at least 15", "min reads the first value of a range like parseFloat")
	t.check(OpenUIFieldRules.validate([20, 30], min_rule) == "", "a range whose first value passes min is valid")
	t.check(OpenUIFieldRules.validate([30, 40], max_rule) == "Must be no more than 25", "max reads the first value of a range")
	t.check(OpenUIFieldRules.validate("12abc", min_rule) == "Must be at least 15", "min parses a leading number from text")
	t.check(OpenUIFieldRules.validate("abc", min_rule) == "", "min ignores text with no leading number")
	t.check(OpenUIFieldRules.validate([10, 20], [{"type": "numeric"}]) == "Must be a number", "numeric rejects a list like lang-core")
	t.check(OpenUIFieldRules.validate(" 7 ", [{"type": "numeric"}]) == "", "numeric accepts padded number text")


func _test_scatter_conversion() -> void:
	var r := _renderer(420)
	# Typed props are checked by the parser, so loose values arrive through state
	# or a Query, the way React UI's toChartNumber sees them.
	r.set_text('$ds = [{name: "S", points: [{x: " 5 ", y: true}, {x: "", y: 3}, {x: 2, y: 3, z: "big"}, {x: "1e1", y: "0x10"}, {x: null, y: 1}]}]\n'
		+ 'root = ScatterChart($ds)\n', true)
	r.render_now()
	var chart: OpenUIChart = null
	for c in r.find_children("*", "Control", true, false):
		if c is OpenUIChart:
			chart = c
	t.check(chart != null and chart.datasets.size() == 1, "scatter chart mounts")
	if chart != null and chart.datasets.size() == 1:
		var pts: Array = chart.datasets[0]["points"]
		t.check(pts == [Vector3(5, 1, 0), Vector3(2, 3, 0), Vector3(10, 16, 0)],
			"scatter points convert like toChartNumber and skip missing coordinates", str(pts))
	_done(r)


func _key(target: Control, code: Key, shift := false) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = code
	ev.shift_pressed = shift
	target.gui_input.emit(ev)


func _test_editable_table_keys() -> void:
	var r := _renderer()
	r.set_text('root = EditableTable("inv", [c1, c2], [r1, r2])\n'
		+ 'c1 = { type: "text", key: "item", header: "Item" }\n'
		+ 'c2 = { type: "number", key: "qty", header: "Qty" }\n'
		+ 'r1 = { id: "p1", values: ["Potion", 3] }\n'
		+ 'r2 = { id: "p2", values: ["Antidote", 5] }\n', true)
	r.render_now()
	await tree.process_frame
	var grid: GridContainer = null
	for c in r.find_children("*", "GridContainer", true, false):
		grid = c
	t.check(grid != null and grid.get_child_count() == 6, "editable table renders two headers and four cells")
	if grid == null or grid.get_child_count() != 6:
		_done(r)
		return
	var item1 := grid.get_child(2) as LineEdit
	var qty1 := grid.get_child(3) as LineEdit
	var item2 := grid.get_child(4) as LineEdit
	item1.grab_focus()
	_key(item1, KEY_ENTER)
	t.check(item2.has_focus(), "Enter moves down a row")
	_key(item2, KEY_UP)
	t.check(item1.has_focus(), "Up moves back a row")
	_key(item1, KEY_TAB)
	t.check(qty1.has_focus(), "Tab moves to the next cell")
	_key(qty1, KEY_TAB, true)
	t.check(item1.has_focus(), "Shift+Tab moves back")
	_key(item1, KEY_UP)
	t.check(item1.has_focus(), "Up from the first row stays put instead of reaching the headers")
	item1.text = "Elixir"
	item1.text_changed.emit("Elixir")
	var bar := r.find_child("ChangesBar", true, false) as Control
	t.check(bar != null and bar.visible, "an edit shows the changes bar")
	_key(item1, KEY_ESCAPE)
	r.render_now()
	t.check(item1.text == "Potion", "Escape puts back the value from when the cell got focus", item1.text)
	t.check(bar != null and not bar.visible, "Escape leaves no pending change")
	_done(r)
