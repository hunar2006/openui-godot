extends RefCounted
## Progressive streaming control identity and malformed data regression tests.
## Exercises long streamed tables, editable tables, charts, cards, dynamic
## roots, and malformed runtime data through public renderer and chart APIs.

var t: Object
var tree: SceneTree


func run(runner: Object) -> void:
	t = runner
	tree = runner as SceneTree
	OpenUIRemoteImage.allow_network = false
	_test_stream_table_identity_and_paging()
	_test_completed_table_updates()
	_test_stream_editable_table_identity_and_edits()
	_test_stream_cards_and_each_identity()
	_test_stream_chart_identity_and_height()
	_test_chart_data()
	_test_query_chart()
	_test_dynamic_root_and_clear_reuse()
	_test_malformed_data_regressions()


func _renderer(animate: bool = false) -> OpenUIRenderer:
	var r := OpenUIRenderer.new()
	r.size = Vector2(900, 700)
	r.animate_appear = animate
	r.open_urls = false
	tree.root.add_child(r)
	return r


func _done(r: OpenUIRenderer) -> void:
	tree.root.remove_child(r)
	r.free()


func _find(node: Node, cls: String, text: String = "") -> Node:
	if cls == "OpenUIChart":
		for control in node.find_children("*", "Control", true, false):
			if control is OpenUIChart:
				return control
		return null
	for c in node.find_children("*", cls, true, false):
		if text == "" or (c.get("text") != null and str(c.get("text")).contains(text)):
			return c
	return null


func _has_text(node: Node, text: String) -> bool:
	for c in node.find_children("*", "Control", true, false):
		if (c is Label and (c as Label).text.contains(text)) or (c is RichTextLabel and (c as RichTextLabel).get_parsed_text().contains(text)):
			return true
	return false


func _test_stream_table_identity_and_paging() -> void:
	var r := _renderer()
	var names: PackedStringArray = []
	var tags: PackedStringArray = []
	var scores: PackedStringArray = []
	for i in range(1, 26):
		names.append('"Item %d"' % i)
		tags.append('Tag("T%d")' % i)
		scores.append(str(i * 10))
	var head := 'root = Table([Col("Name", names), Col("Badge", tags), Col("Score", scores, "number")])\n'
	# Column 0 arrives first with 5 rows (still streaming).
	var p1 := head + "names = [" + ", ".join(names.slice(0, 5))
	r.set_text(p1, false)
	r.render_now()
	var grid := _find(r, "GridContainer") as GridContainer
	t.check(grid != null and grid.columns == 1 and grid.get_child_count() == 6, "table starts with column 0 header and 5 rows")
	var col0_header: Node = grid.get_child(0)
	var col0_row1: Node = grid.get_child(1)

	# Column 0 finishes with 25 rows and column 1 (with Tag elements) starts streaming.
	var p2 := head + "names = [" + ", ".join(names) + "]\n" + "tags = [" + ", ".join(tags.slice(0, 12))
	r.set_text(p2, false)
	r.render_now()
	t.check(grid.columns == 2, "table expands to 2 columns as second column streams")
	t.check(is_instance_valid(col0_header) and grid.get_child(0) == col0_header, "column 0 header cell keeps identity when column 1 arrives")
	t.check(is_instance_valid(col0_row1) and grid.get_child(2) == col0_row1, "column 0 row 1 cell keeps identity when column 1 arrives")
	var tag1 := _find(grid, "Label", "T1")
	t.check(tag1 != null, "embedded Tag renders inside table cell")

	# Column 1 finishes and column 2 arrives; stream completes.
	var full := head + "names = [" + ", ".join(names) + "]\n" + "tags = [" + ", ".join(tags) + "]\n" + "scores = [" + ", ".join(scores) + "]\n"
	r.set_text(full, true)
	r.render_now()
	t.check(grid.columns == 3 and grid.get_child_count() == 33, "long table paginates to 10 visible rows plus header across 3 columns")
	t.check(is_instance_valid(col0_header) and grid.get_child(0) == col0_header, "column 0 header cell keeps identity after column 2 arrives")
	t.check(is_instance_valid(col0_row1) and grid.get_child(3) == col0_row1, "column 0 row 1 cell keeps identity after column 2 arrives")
	t.check(is_instance_valid(tag1) and _find(grid, "Label", "T1") == tag1, "embedded Tag control keeps identity when column 2 arrives")
	var page_label := _find(r, "Label", "1 / 3") as Label
	t.check(page_label != null, "pager shows 3 pages for 25 rows")
	var next_btn := r.find_child("Next", true, false) as Button
	t.check(next_btn != null and not next_btn.disabled, "next page button is enabled")
	next_btn.pressed.emit()
	r.render_now()
	t.check(_find(r, "Label", "2 / 3") != null and _find(grid, "Label", "Item 11") != null, "paging advances to page 2 and shows row 11")
	_done(r)


func _test_completed_table_updates() -> void:
	var r := _renderer()
	var source := 'root = Stack([table, notes])\ntable = Table([Col("Item", rows)])\nrows = [1,2,3,4,5,6,7,8,9,10,"Old"]\nnotes = TextContent("Still'
	r.set_text(source)
	r.render_now()
	var grid := _find(r, "GridContainer") as GridContainer
	var cell := grid.get_child(1)
	(r.find_child("Next", true, false) as Button).pressed.emit()
	r.render_now()
	t.check(_has_text(grid, "Old"), "changing page updates a finished table during the stream")
	r.append_text(" streaming")
	r.render_now()
	t.check(grid.get_child(1) == cell and _has_text(grid, "Old"), "unrelated text leaves the page and cells in place")
	r.append_text('")\nrows = [1,2,3,4,5,6,7,8,9,10,"New"]', true)
	r.render_now()
	t.check(_has_text(grid, "New") and not _has_text(grid, "Old"), "rewriting a dependency refreshes the visible page")
	_done(r)


func _test_stream_editable_table_identity_and_edits() -> void:
	var r := _renderer()
	var lines: PackedStringArray = [
		'root = Stack([tbl])',
		'tbl = EditableTable("roster", [c1, c2, c3], [r1, r2, r3, r4, r5])',
		'c1 = { type: "text", key: "name", header: "Name" }',
		'c2 = { type: "select", key: "role", header: "Role", options: [{ value: "eng", label: "Engineering" }, { value: "design", label: "Design" }] }',
		'c3 = { type: "date-single", key: "start", header: "Start" }',
	]
	var base := "\n".join(lines) + "\n"
	# Prefix 1: row 1 arrives with partial values only.
	r.set_text(base + 'r1 = { id: "1", values: ["Al', false)
	r.render_now()
	var grid := _find(r, "GridContainer") as GridContainer
	t.check(grid != null and grid.get_child_count() == 6, "editable table renders 3 headers and 3 editors for first row")
	var row1_name := grid.get_child(3) as LineEdit
	var row1_role := grid.get_child(4) as OptionButton
	t.check(row1_name != null and row1_name.text == "Al", "first partial row value appears in LineEdit")

	# Prefix 2: row 1 completes while data.size() is still 1.
	var with_r1 := base + 'r1 = { id: "1", values: ["Alex Kim", "eng", "2024-01-15"] }\n'
	r.set_text(with_r1, false)
	r.render_now()
	t.check(is_instance_valid(row1_name) and grid.get_child(3) == row1_name, "row 1 LineEdit keeps identity as row 1 values complete")
	t.check(is_instance_valid(row1_role) and grid.get_child(4) == row1_role, "row 1 OptionButton keeps identity as row 1 values complete")
	t.check(row1_name.text == "Alex Kim", "completed row 1 text is not dropped when row count stays 1", "got: " + row1_name.text)
	t.check(row1_role.selected == 0 and row1_role.get_item_text(row1_role.selected) == "Engineering", "completed row 1 select value is applied")
	var row1_date := grid.get_child(5) as LineEdit
	t.check(row1_date != null and row1_date.text == "2024-01-15", "completed row 1 third cell is populated")

	# User edits row 1 name before remaining rows arrive.
	row1_name.text = "Alex Rivera"
	row1_name.text_changed.emit("Alex Rivera")

	# Remaining rows stream in one by one.
	var acc := with_r1
	var extra_rows: PackedStringArray = [
		'r2 = { id: "2", values: ["Jamie Lee", "design", "2024-03-02"] }',
		'r3 = { id: "3", values: ["Sam Patel", "eng", "2024-04-10"] }',
		'r4 = { id: "4", values: ["Morgan Wu", "design", "2024-05-18"] }',
		'r5 = { id: "5", values: ["Taylor Cruz", "eng", "2024-06-22"] }',
	]
	for i in extra_rows.size():
		acc += extra_rows[i] + "\n"
		r.set_text(acc, i == extra_rows.size() - 1)
		r.render_now()
	t.check(is_instance_valid(row1_name) and grid.get_child(3) == row1_name, "row 1 LineEdit keeps identity as rows 2 to 5 stream in")
	t.check(is_instance_valid(row1_role) and grid.get_child(4) == row1_role, "row 1 OptionButton keeps identity as rows 2 to 5 stream in")
	t.check(row1_name.text == "Alex Rivera", "user edit to row 1 survives later streamed rows")
	var last_name := grid.get_child(3 + 4 * 3) as LineEdit
	t.check(last_name != null and last_name.text == "Taylor Cruz", "final streamed row renders cleanly")
	var vals := r.get_form_values()
	var roster: Variant = vals.get("roster")
	t.check(roster is Array and (roster as Array).size() == 5 and roster[0]["values"][0] == "Alex Rivera", "form values preserve user edit alongside streamed rows")
	_done(r)


func _test_stream_cards_and_each_identity() -> void:
	var r := _renderer()
	var item_defs: PackedStringArray = []
	for i in range(1, 13):
		item_defs.append('{title: "Card %d", body: "Summary %d"}' % [i, i])
	# banner is referenced BEFORE @Each cards and resolves AFTER them.
	var prefix := 'root = Stack([banner, @Each(items, "it", Card([CardHeader(it.title), TextContent(it.body)]))])\nitems = [' + ", ".join(item_defs) + ']\n'
	r.set_text(prefix, false)
	r.render_now()
	var stack := _find(r, "VBoxContainer")
	var cards_before: Array = r.find_children("*", "PanelContainer", true, false)
	t.check(stack != null and cards_before.size() == 12, "each renders 12 cards before late header resolves")
	var first_card: Node = cards_before[0]
	var second_card: Node = cards_before[1]
	var last_card: Node = cards_before[11]

	# Now late header resolves at index 0 ahead of all 12 @Each cards.
	r.set_text(prefix + 'banner = CardHeader("Late Banner", "Arrived last")\n', true)
	r.render_now()
	var cards_after: Array = r.find_children("*", "PanelContainer", true, false)
	t.check(cards_after.size() == 12, "all 12 cards remain after late banner inserts ahead of them")
	t.check(is_instance_valid(first_card) and cards_after[0] == first_card, "first @Each card keeps control identity when preceding sibling arrives")
	t.check(is_instance_valid(second_card) and cards_after[1] == second_card, "second @Each card keeps control identity when preceding sibling arrives")
	t.check(is_instance_valid(last_card) and cards_after[11] == last_card, "last @Each card keeps control identity when preceding sibling arrives")
	t.check(_has_text(r, "Late Banner"), "late banner renders ahead of @Each cards")
	_done(r)

	# CompositeCardBlock progressive streaming preserves earlier card controls.
	var r2 := _renderer()
	var refs: PackedStringArray = []
	var defs: PackedStringArray = []
	for i in range(1, 11):
		refs.append("c%d" % i)
		defs.append('c%d = CompositeCardItem("id%d", IconText(Icon("star"), "info", "m", "Title %d", "Sub %d", true), [Text("text", "Body %d")])' % [i, i, i, i, i])
	var header := "root = CompositeCardBlock([" + ", ".join(refs) + '], "grid", true)\n'
	r2.set_text(header + "\n".join(defs.slice(0, 3)) + "\n", false)
	r2.render_now()
	var items_box := r2.find_child("Items", true, false)
	t.check(items_box != null and items_box.get_child_count() == 3, "composite card block renders first 3 streamed items")
	var card1 := items_box.get_child(0)
	var card2 := items_box.get_child(1)
	r2.set_text(header + "\n".join(defs) + "\n", true)
	r2.render_now()
	t.check(items_box.get_child_count() == 10, "composite card block finishes with all 10 items")
	t.check(is_instance_valid(card1) and items_box.get_child(0) == card1, "first composite card item keeps control identity")
	t.check(is_instance_valid(card2) and items_box.get_child(1) == card2, "second composite card item keeps control identity")
	_done(r2)


func _test_stream_chart_identity_and_height() -> void:
	var r := _renderer(true)
	var labels: PackedStringArray = []
	var s1_vals: PackedStringArray = []
	var s2_vals: PackedStringArray = []
	for i in range(1, 19):
		labels.append('"M%d"' % i)
		s1_vals.append(str(i * 15))
		s2_vals.append(str(i * 10 + 5))
	var head := 'root = BarChart(months, [s1, s2], "grouped", "Month", "Sales")\n'
	r.set_text(head + "months = [" + ", ".join(labels.slice(0, 4)) + "]\ns1 = Series(\"North\", [" + ", ".join(s1_vals.slice(0, 4)) + "])\n", false)
	r.render_now()
	var chart := _find(r, "OpenUIChart") as OpenUIChart
	t.check(chart != null and chart.labels.size() == 4 and chart.series.size() == 1, "chart mounts progressively with partial labels and first series")
	var initial_h := chart.custom_minimum_size.y

	for n in [8, 12, 18]:
		var txt := head + "months = [" + ", ".join(labels.slice(0, n)) + "]\n" \
			+ "s1 = Series(\"North\", [" + ", ".join(s1_vals.slice(0, n)) + "])\n" \
			+ "s2 = Series(\"South\", [" + ", ".join(s2_vals.slice(0, n)) + "])\n"
		r.set_text(txt, n == 18)
		r.render_now()
		t.check(is_instance_valid(chart) and _find(r, "OpenUIChart") == chart, "chart keeps control identity at %d labels" % n)
		t.check(chart.custom_minimum_size.y == initial_h, "chart minimum height stays stable during streaming at %d labels" % n)
	t.check(chart.labels.size() == 18 and chart.series.size() == 2, "streamed chart finishes with all 18 labels and 2 series")
	t.check(chart.get_tooltip(Vector2(200, 100)) is String, "chart tooltip resolves safely after streaming")

	# Explicit height applies and resets cleanly when omitted.
	r.set_text('root = BarChart(["A", "B"], [Series("S", [10, 20])], "grouped", "", "", 360)', true)
	r.render_now()
	var sized_chart := _find(r, "OpenUIChart") as OpenUIChart
	t.check(sized_chart != null and sized_chart.custom_minimum_size.y == 360.0, "explicit chart height applies")
	r.set_text('root = BarChart(["A", "B"], [Series("S", [10, 20])], "grouped")', true)
	r.render_now()
	t.check(sized_chart.custom_minimum_size.y == 220.0, "chart height resets to default when height prop is removed")
	_done(r)


func _test_chart_data() -> void:
	var r := _renderer()
	r.set_text('root = LineChart(["Jan", "Feb", "Mar"], [Series("Views", [2, null, 0])])', true)
	r.render_now()
	var chart := _find(r, "OpenUIChart") as OpenUIChart
	chart.size = Vector2(420, 240)
	t.check(chart.get_tooltip(Vector2(220, 100)).contains("Views: No data"), "missing observations are not zero")
	t.check(chart.get_tooltip(Vector2(340, 100)).contains("Views: 0"), "a real zero stays visible")
	r.set_text('data = Query("share", {}, [{category: "Mobile", value: 62}, {category: "Desktop", value: 38}])\nroot = PieChart(data, [])', true)
	r.render_now()
	chart = _find(r, "OpenUIChart") as OpenUIChart
	t.check(chart.labels == PackedStringArray(["Mobile", "Desktop"]) and chart.values == [62.0, 38.0],
			"pie charts accept slices from query defaults")
	r.set_text('root = ScatterChart([ScatterSeries("Orders", [Point($x, $y)])])\n$x = "4.5"\n$y = "10"', true)
	r.render_now()
	chart = _find(r, "OpenUIChart") as OpenUIChart
	t.check(chart.datasets[0].points == [Vector3(4.5, 10, 0)], "scatter charts accept numeric text from state")
	_done(r)


func _test_query_chart() -> void:
	var r := _renderer()
	r.tool_handler = func(_tool: String, _args: Dictionary) -> Dictionary:
		return {
			"columns": ["Day", "Views", "Sales"],
			"results": [["Mon", " 12.5 ", 0], ["Tue", null, true], ["Wed", "invalid"], ["Thu", "", -3]],
		}
	r.set_text('root = AreaChart(report.columns, report.results)\nreport = Query("report", {}, {columns: ["Day", "Views"], results: [["Preview", 2]]})')
	r.render_now()
	var chart := _find(r, "OpenUIChart") as OpenUIChart
	t.check(chart != null and chart.labels == PackedStringArray(["Preview"]), "chart renders query defaults while streaming")
	r.finish()
	r.render_now()
	t.check(_find(r, "OpenUIChart") == chart and chart.labels == PackedStringArray(["Mon", "Tue", "Wed", "Thu"]),
			"query results replace the preview in the same chart")
	t.check(chart.series == [
		{"name": "Views", "values": [12.5, null, null, null]},
		{"name": "Sales", "values": [0.0, 1.0, null, -3.0]},
	], "columns become series without turning missing cells into zeros", str(chart.series))
	_done(r)


func _test_dynamic_root_and_clear_reuse() -> void:
	var r := _renderer()
	r.set_text('$view = "a"\nroot = $view == "a" ? Card([TextContent("View A")]) : Card([TextContent("View B")])', true)
	r.render_now()
	t.check(_has_text(r, "View A"), "rootExpression ternary renders initial branch")
	r.set_state("$view", "b")
	r.render_now()
	t.check(_has_text(r, "View B") and not _has_text(r, "View A"), "rootExpression ternary switches branch on state change")

	# Same-frame clear() followed immediately by set_text() + render_now() must not reuse queued-free nodes.
	r.clear()
	r.set_text('root = Card([TextContent("Fresh")])', true)
	r.render_now()
	var fresh_rt := _find(r, "RichTextLabel", "Fresh")
	t.check(fresh_rt != null and not fresh_rt.is_queued_for_deletion(), "same-frame clear and re-render produces live non-deleted controls")
	_done(r)


func _test_malformed_data_regressions() -> void:
	var r := _renderer()
	# Malformed dynamic data for Table, EditableTable and Charts via state refs.
	var bad_table := '$d = "scalar"\n$n = null\nroot = Stack([Table([Col("One", $d), Col("Two", $n)]), Table([])])'
	r.set_text(bad_table, true)
	r.render_now()
	t.check(_has_text(r, "scalar"), "Table tolerates scalar, null and empty column data")

	var bad_edit := '$cols = [{type: 99, key: "k", header: "BadType", width: "wide"}, "bad-col", {type: "select", key: "s", header: "Opts", options: "bad-opts"}]\n' \
		+ '$rows = [{id: "1", values: "not-array"}, "bad-row", {id: "2", values: [null, 42]}]\n' \
		+ 'root = EditableTable("malformed", $cols, $rows)'
	r.set_text(bad_edit, true)
	r.render_now()
	t.check(_find(r, "GridContainer") != null, "EditableTable tolerates malformed columns, options, widths and non-array row values")

	var bad_charts := '$vals = ["oops", null, 15]\n' \
		+ 'root = Stack([' \
		+ 'BarChart(["A", "B", "C"], [Series("S", $vals)]),' \
		+ 'AreaChart(["A", "B", "C"], [Series("Zero", [0, 0, 0]), Series("Cross", [-5, 10, -3])]),' \
		+ 'PieChart(["Only"], [100], "donut"),' \
		+ 'RadarChart(["A", "B", "C"], [Series("Neg", [-5, 0, -1])]),' \
		+ 'HorizontalBarChart(["X", "Y"], [Series("Neg", [-4, 8])], "stacked"),' \
		+ 'ScatterChart([ScatterSeries("Bad", [Point(1, 2)])])' \
		+ '])'
	r.set_text(bad_charts, true)
	r.render_now()
	var charts := r.find_children("*", "Control", true, false).filter(func(c: Control) -> bool: return c is OpenUIChart)
	t.check(charts.size() == 6, "all six charts mount with partial, zero, negative and single slice data", str(r.get_result()["meta"]["errors"]))

	# Malformed action plan must not crash trigger_action.
	var before := r.get_state()
	r.trigger_action("Broken", {"steps": [null, 42, {"type": "set"}, {"type": "reset", "targets": "bad"}, {"type": "run", "refType": 123}, {"type": "custom_action", "params": "bad"}]})
	t.check(r.get_state() == before, "malformed action steps do not change state")

	# Direct OpenUIChart malformed data & extreme bounds across all chart kinds.
	var chart := OpenUIChart.new()
	tree.root.add_child(chart)
	var many_labels: Array = []
	for i in 30:
		many_labels.append("Series Label %d" % i)
	for k in [
		OpenUIChart.Kind.BAR, OpenUIChart.Kind.HORIZONTAL_BAR, OpenUIChart.Kind.LINE,
		OpenUIChart.Kind.AREA, OpenUIChart.Kind.RADAR, OpenUIChart.Kind.PIE,
		OpenUIChart.Kind.RADIAL, OpenUIChart.Kind.STACKED_BAR, OpenUIChart.Kind.SCATTER
	]:
		chart.kind = k
		chart.size = Vector2.ZERO
		chart.set_data(
			many_labels,
			[null, "bad", {"name": 123, "values": "not-array"}, {"name": "NaN", "values": [NAN, INF, -INF, "x", 5]}],
			[NAN, INF, -INF, null, "bad", 10],
			[null, "bad", {"name": "D", "points": ["bad", Vector3(NAN, INF, -INF), Vector3(1, 2, NAN)]}]
		)
		var tip0 := chart.get_tooltip(Vector2(5, 5))
		chart.size = Vector2(300, 180)
		var tip1 := chart.get_tooltip(Vector2(150, 100))
		t.check(tip0 is String and tip1 is String, "OpenUIChart kind %d handles malformed data and zero size safely" % int(k))
	tree.root.remove_child(chart)
	chart.free()

	# Malformed element dicts directly in OpenUIRenderContext.sync_children.
	var ctx := OpenUIRenderContext.new()
	ctx.renderer = r
	ctx.library = r.library
	ctx.animate = false
	var holder := VBoxContainer.new()
	tree.root.add_child(holder)
	ctx.sync_children(holder, [
		{"type": "element"},
		{"type": "element", "typeName": "", "props": "bad"},
		{"type": "element", "typeName": "Table", "props": null},
		{"type": "element", "typeName": "BarChart", "partial": false, "props": {"labels": ["A"], "series": [{"type": "element"}]}},
		"safe text",
	])
	t.check(holder.get_child_count() == 2 and holder.get_child(0) is OpenUIChart, "only the valid chart and text mount", "children=%d" % holder.get_child_count())
	tree.root.remove_child(holder)
	holder.free()

	# Truncated and empty programs complete cleanly without leaving stale controls.
	r.set_text("root = Card([TextContent(\"Temp\")])", false)
	r.render_now()
	r.set_text("not valid openui", true)
	r.render_now()
	t.check(not _has_text(r, "Temp"), "completing on invalid program clears previous controls")
	_done(r)
