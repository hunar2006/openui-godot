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
	_test_editable_table_stable_id_and_key_reorders()
	_test_editable_table_standalone_save_reset_and_form()
	_test_editable_table_date_and_url_cells()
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
	var row1_date_cell := grid.get_child(5) as Control
	t.check(row1_name != null and row1_name.text == "Al", "first partial row value appears in LineEdit")
	var changes_bar := r.find_child("ChangesBar", true, false) as Control
	t.check(changes_bar == null or not changes_bar.visible, "standalone changes bar stays hidden while streaming")

	# Prefix 2: row 1 completes while data.size() is still 1.
	var with_r1 := base + 'r1 = { id: "1", values: ["Alex Kim", "eng", "2024-01-15"] }\n'
	r.set_text(with_r1, false)
	r.render_now()
	t.check(is_instance_valid(row1_name) and grid.get_child(3) == row1_name, "row 1 LineEdit keeps identity as row 1 values complete")
	t.check(is_instance_valid(row1_role) and grid.get_child(4) == row1_role, "row 1 OptionButton keeps identity as row 1 values complete")
	t.check(is_instance_valid(row1_date_cell) and grid.get_child(5) == row1_date_cell, "row 1 date cell keeps identity as row 1 values complete")
	t.check(row1_name.text == "Alex Kim", "completed row 1 text is not dropped when row count stays 1", "got: " + row1_name.text)
	t.check(row1_role.selected == 0 and row1_role.get_item_text(row1_role.selected) == "Engineering", "completed row 1 select value is applied")
	var row1_date := _find(row1_date_cell, "LineEdit") as LineEdit
	t.check(row1_date != null and row1_date.text == "2024-01-15", "completed row 1 third cell is populated")

	# User edits row 1 name before remaining rows arrive.
	row1_name.text = "Alex Rivera"
	row1_name.text_changed.emit("Alex Rivera")
	t.check(changes_bar == null or not changes_bar.visible, "changes bar stays hidden until stream finishes")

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
	t.check(is_instance_valid(row1_date_cell) and grid.get_child(5) == row1_date_cell, "row 1 date cell keeps identity as rows 2 to 5 stream in")
	t.check(row1_name.text == "Alex Rivera", "user edit to row 1 survives later streamed rows")
	var last_name := grid.get_child(3 + 4 * 3) as LineEdit
	t.check(last_name != null and last_name.text == "Taylor Cruz", "final streamed row renders cleanly")
	var vals := r.get_form_values()
	var roster: Variant = vals.get("roster")
	t.check(roster is Array and (roster as Array).size() == 5 and roster[0]["values"][0] == "Alex Rivera", "form values preserve user edit alongside streamed rows")
	t.check(changes_bar != null and changes_bar.visible and _has_text(changes_bar, "1 change made"), "pre-completion edit appears in standalone changes bar after stream completes")
	_done(r)


func _test_editable_table_stable_id_and_key_reorders() -> void:
	var r := _renderer()
	var prog := '$cols = [\n' \
		+ '  { type: "text", key: "name", header: "Name" },\n' \
		+ '  { type: "select", key: "role", header: "Role", options: [{ value: "eng", label: "Engineering" }, { value: "design", label: "Design" }] },\n' \
		+ '  { type: "number", key: "score", header: "Score" }\n' \
		+ ']\n' \
		+ '$rows = [\n' \
		+ '  { id: "r1", values: ["Alex Kim", "eng", 10] },\n' \
		+ '  { id: "r2", values: ["Jamie Lee", "design", 20] },\n' \
		+ '  { id: "r3", values: ["Sam Patel", "eng", 30] }\n' \
		+ ']\n' \
		+ 'root = EditableTable("roster", $cols, $rows)\n'
	r.set_text(prog, true)
	r.render_now()
	var grid := _find(r, "GridContainer") as GridContainer
	t.check(grid != null and grid.get_child_count() == 12, "reorder test renders 3 headers and 9 editors")
	var r1_name := grid.get_child(3) as LineEdit
	var r2_role := grid.get_child(7) as OptionButton
	var r1_score := grid.get_child(5) as LineEdit
	t.check(r1_name != null and r2_role != null and r1_score != null, "initial editors resolve cleanly")

	# User edits row r1 name and score, plus row r2 role.
	r1_name.text = "Alex Rivera"
	r1_name.text_changed.emit("Alex Rivera")
	r1_score.text = "99.5"
	r1_score.text_changed.emit("99.5")
	r2_role.select(0)
	r2_role.item_selected.emit(0)
	var changes_bar := r.find_child("ChangesBar", true, false) as Control
	t.check(changes_bar != null and changes_bar.visible and _has_text(changes_bar, "3 changes made"), "three edits are tracked before reorder")

	# Reorder rows to [r3, r1, r2]: edits and control identity must follow row ids.
	r.set_state("$rows", [
		{"id": "r3", "values": ["Sam Patel", "eng", 30.0]},
		{"id": "r1", "values": ["Alex Kim", "eng", 10.0]},
		{"id": "r2", "values": ["Jamie Lee", "design", 20.0]},
	])
	r.render_now()
	var top_name := grid.get_child(3) as LineEdit
	t.check(top_name != null and top_name.text == "Sam Patel", "reordered row r3 at index 0 is not overwritten by r1 edit")
	t.check(is_instance_valid(r1_name) and grid.get_child(6) == r1_name and r1_name.text == "Alex Rivera", "row r1 name editor keeps identity and edit after row reorder")
	t.check(is_instance_valid(r1_score) and grid.get_child(8) == r1_score and r1_score.text == "99.5", "row r1 score editor keeps identity and edit after row reorder")
	t.check(is_instance_valid(r2_role) and grid.get_child(10) == r2_role and r2_role.selected == 0, "row r2 select editor keeps identity and edit after row reorder")
	var vals := r.get_form_values()
	var roster: Array = vals.get("roster", [])
	t.check(roster.size() == 3 and roster[0]["id"] == "r3" and roster[0]["values"][0] == "Sam Patel", "form values keep r3 untouched after row reorder")
	t.check(roster[1]["id"] == "r1" and roster[1]["values"][0] == "Alex Rivera" and roster[1]["values"][2] == 99.5, "form values keep r1 edits after row reorder")
	t.check(roster[2]["id"] == "r2" and roster[2]["values"][1] == "eng", "form values keep r2 role edit after row reorder")
	t.check(changes_bar.visible and _has_text(changes_bar, "3 changes made"), "changed cell count stays accurate across row reorder")

	# Reorder columns and insert a new leading column: edits and identity must follow column keys.
	r.set_state("$cols", [
		{"type": "text", "key": "note", "header": "Note"},
		{"type": "select", "key": "role", "header": "Role", "options": [{"value": "eng", "label": "Engineering"}, {"value": "design", "label": "Design"}]},
		{"type": "text", "key": "name", "header": "Name"},
		{"type": "number", "key": "score", "header": "Score"},
	])
	r.set_state("$rows", [
		{"id": "r3", "values": ["lead", "eng", "Sam Patel", 30.0]},
		{"id": "r1", "values": ["core", "eng", "Alex Kim", 10.0]},
		{"id": "r2", "values": ["ui", "design", "Jamie Lee", 20.0]},
	])
	r.render_now()
	t.check(grid.columns == 4 and grid.get_child_count() == 16, "column insert and reorder updates grid columns")
	# Row r1 is row index 1 -> header(4) + row0(4) = offset 8; cols are [note, role, name, score].
	t.check(is_instance_valid(r1_name) and grid.get_child(8 + 2) == r1_name and r1_name.text == "Alex Rivera", "row r1 name editor keeps identity and edit after column reorder")
	t.check(is_instance_valid(r1_score) and grid.get_child(8 + 3) == r1_score and r1_score.text == "99.5", "row r1 score editor keeps identity and edit after column reorder")
	# Row r2 is row index 2 -> offset 12; role is col 1.
	t.check(is_instance_valid(r2_role) and grid.get_child(12 + 1) == r2_role and r2_role.selected == 0, "row r2 select editor keeps identity and edit after column reorder")
	roster = r.get_form_values().get("roster", [])
	t.check(roster[1]["values"] == ["core", "eng", "Alex Rivera", 99.5], "form values align r1 edits with reordered column keys", str(roster[1]))
	t.check(roster[2]["values"] == ["ui", "eng", "Jamie Lee", 20.0], "form values align r2 edit with reordered column keys", str(roster[2]))
	t.check(changes_bar.visible and _has_text(changes_bar, "3 changes made"), "changed cell count stays accurate across column reorder")
	_done(r)

	# Streaming prepend: a late row referenced before an already-edited row must not steal its edit.
	var r2 := _renderer()
	var stream_head := 'root = EditableTable("stream_order", [c1], [late_row, first_row])\n' \
		+ 'c1 = { type: "text", key: "name", header: "Name" }\n' \
		+ 'first_row = { id: "first", values: ["Original"] }\n'
	r2.set_text(stream_head, false)
	r2.render_now()
	var g2 := _find(r2, "GridContainer") as GridContainer
	var first_edit := g2.get_child(1) as LineEdit
	t.check(first_edit != null and first_edit.text == "Original", "first resolved row mounts before late preceding row")
	first_edit.text = "Edited First"
	first_edit.text_changed.emit("Edited First")
	r2.set_text(stream_head + 'late_row = { id: "late", values: ["Arrived Later"] }\n', true)
	r2.render_now()
	var late_edit := g2.get_child(1) as LineEdit
	t.check(late_edit != null and late_edit.text == "Arrived Later", "late prepended row keeps its own value")
	t.check(is_instance_valid(first_edit) and g2.get_child(2) == first_edit and first_edit.text == "Edited First", "edited row keeps identity and edit when an earlier row streams in")
	_done(r2)


func _test_editable_table_standalone_save_reset_and_form() -> void:
	# Standalone EditableTable outside a Form: Reset and Save Changes workflow.
	var r := _renderer()
	var actions: Array = []
	var messages: Array = []
	r.action.connect(func(e: Dictionary) -> void: actions.append(e))
	r.assistant_message.connect(func(msg: String, _ctx: Variant, form: Variant) -> void: messages.append([msg, form]))
	var prog := '$tick = 0\n' \
		+ 'root = Stack([EditableTable("inventory", [c1, c2], [r1, r2]), TextContent("Tick: " + $tick)])\n' \
		+ 'c1 = { type: "text", key: "item", header: "Item" }\n' \
		+ 'c2 = { type: "number", key: "qty", header: "Qty" }\n' \
		+ 'r1 = { id: "p1", values: ["Potion", 3] }\n' \
		+ 'r2 = { id: "p2", values: ["Antidote", 5] }\n'
	r.set_text(prog, false)
	r.render_now()
	var bar := r.find_child("ChangesBar", true, false) as Control
	t.check(bar != null and not bar.visible, "standalone changes bar is hidden while streaming")

	r.set_text(prog, true)
	r.render_now()
	t.check(not bar.visible, "standalone changes bar stays hidden when no cells are changed")

	var grid := _find(r, "GridContainer") as GridContainer
	var item1 := grid.get_child(2) as LineEdit
	var qty2 := grid.get_child(5) as LineEdit
	item1.text = "Hi-Potion"
	item1.text_changed.emit("Hi-Potion")
	qty2.text = "8"
	qty2.text_changed.emit("8")
	t.check(bar.visible and _has_text(bar, "2 changes made"), "standalone changes bar shows count of modified cells")

	# Reverting one cell manually reduces the changed count.
	qty2.text = "5"
	qty2.text_changed.emit("5")
	t.check(bar.visible and _has_text(bar, "1 change made"), "reverting a cell back to baseline decrements changed count")

	# Clicking Reset restores baseline values and hides the bar.
	var reset_btn := bar.find_child("Reset", true, false) as Button
	var save_btn := bar.find_child("Save", true, false) as Button
	t.check(reset_btn != null and save_btn != null, "standalone changes bar provides Reset and Save Changes buttons")
	reset_btn.pressed.emit()
	t.check(item1.text == "Potion" and not bar.visible, "Reset restores editor text and hides changes bar")
	var inv: Array = r.get_form_values().get("inventory", [])
	t.check(inv.size() == 2 and inv[0]["values"][0] == "Potion", "Reset restores form values to baseline")

	# Edit and click Save Changes: emits action + assistant_message with formState and updates baseline.
	item1.text = "Elixir"
	item1.text_changed.emit("Elixir")
	t.check(bar.visible and _has_text(bar, "1 change made"), "changes bar reappears on new edit")
	save_btn.pressed.emit()
	t.check(not bar.visible, "Save Changes hides changes bar after saving")
	t.check(actions.size() == 1 and actions[0]["type"] == "continue_conversation" and actions[0]["humanFriendlyMessage"] == "Save Changes" and actions[0]["formName"] == "inventory", "Save Changes emits continue_conversation action with table formName", str(actions))
	t.check(actions.size() == 1 and actions[0]["formState"] is Dictionary and actions[0]["formState"]["inventory"][0]["values"][0] == "Elixir", "Save Changes action formState carries edited rows", str(actions))
	t.check(messages.size() == 1 and messages[0][0] == "Save Changes" and messages[0][1]["inventory"][0]["values"][0] == "Elixir", "Save Changes emits assistant_message with edited rows", str(messages))

	# Unrelated re-render preserves saved value without marking it dirty again.
	r.set_state("$tick", 1)
	r.render_now()
	t.check(item1.text == "Elixir" and not bar.visible, "saved edits survive unrelated re-render with clean baseline")

	# A further edit followed by Reset reverts to the saved baseline ("Elixir"), not the original ("Potion").
	item1.text = "Mega Elixir"
	item1.text_changed.emit("Mega Elixir")
	t.check(bar.visible and _has_text(bar, "1 change made"), "edit after Save marks table dirty against saved baseline")
	reset_btn.pressed.emit()
	t.check(item1.text == "Elixir" and not bar.visible, "Reset after Save reverts to last saved baseline")
	_done(r)

	# EditableTable inside a Form: preserves Form submission and hides standalone changes bar.
	var rf := _renderer()
	var form_msgs: Array = []
	rf.assistant_message.connect(func(msg: String, _ctx: Variant, form: Variant) -> void: form_msgs.append([msg, form]))
	var form_prog := 'root = Form("staff_form", Buttons([Button("Submit", @ToAssistant("Saved staff"))]), [EditableTable("roster", [c1], [r1])])\n' \
		+ 'c1 = { type: "text", key: "name", header: "Name" }\n' \
		+ 'r1 = { id: "1", values: ["Alex"] }\n'
	rf.set_text(form_prog, true)
	rf.render_now()
	var fgrid := _find(rf, "GridContainer") as GridContainer
	var fname := fgrid.get_child(1) as LineEdit
	fname.text = "Jordan"
	fname.text_changed.emit("Jordan")
	var fbar := rf.find_child("ChangesBar", true, false) as Control
	t.check(fbar == null or not fbar.visible, "standalone changes bar stays hidden when EditableTable is inside a Form")
	(_find(rf, "Button", "Submit") as Button).pressed.emit()
	t.check(form_msgs.size() == 1 and form_msgs[0][0] == "Saved staff" and form_msgs[0][1]["roster"][0]["values"][0] == "Jordan", "Form submission includes edited EditableTable rows", str(form_msgs))
	t.check(rf.get_form_values("staff_form")["roster"][0]["values"][0] == "Jordan", "get_form_values(form_name) returns edited table rows")
	_done(rf)


func _test_editable_table_date_and_url_cells() -> void:
	var r := _renderer()
	var urls: Array[String] = []
	r.url_requested.connect(func(u: String) -> void: urls.append(u))
	var prog := 'root = EditableTable("schedule", [c_date, c_url], [r1, r2, r3])\n' \
		+ 'c_date = { type: "date-single", key: "when", header: "When" }\n' \
		+ 'c_url = { type: "url", key: "link", header: "Link" }\n' \
		+ 'r1 = { id: "1", values: ["2024-01-15T14:30:00.000Z", "https://www.openui.com/docs"] }\n' \
		+ 'r2 = { id: "2", values: ["not-a-date", "javascript:alert(1)"] }\n' \
		+ 'r3 = { id: "3", values: [1705276800000, "openui.com/guide"] }\n'
	r.set_text(prog, true)
	r.render_now()

	var grid := _find(r, "GridContainer") as GridContainer
	var bar := r.find_child("ChangesBar", true, false) as Control
	t.check(grid != null and grid.get_child_count() == 8, "date and url table renders 2 headers and 6 cells")
	t.check(bar != null and not bar.visible, "normalized date display does not trigger false dirty count")

	# Date parsing from ISO datetime, invalid string, and Unix ms timestamp.
	var r1_date_cell := grid.get_child(2) as Control
	var r2_date_cell := grid.get_child(4) as Control
	var r3_date_cell := grid.get_child(6) as Control
	var r1_date_in := _find(r1_date_cell, "LineEdit") as LineEdit
	var r2_date_in := _find(r2_date_cell, "LineEdit") as LineEdit
	var r3_date_in := _find(r3_date_cell, "LineEdit") as LineEdit
	t.check(r1_date_in != null and r1_date_in.text == "2024-01-15", "ISO datetime value displays as YYYY-MM-DD", "got: " + (r1_date_in.text if r1_date_in != null else "null"))
	t.check(r2_date_in != null and r2_date_in.text == "", "invalid incoming date displays empty without crashing")
	t.check(r3_date_in != null and r3_date_in.text == "2024-01-15", "Unix millisecond timestamp displays as YYYY-MM-DD", "got: " + (r3_date_in.text if r3_date_in != null else "null"))

	# Calendar popup picks a date and commits it.
	var pick_btn := r1_date_cell.find_child("Pick", true, false) as Button
	t.check(pick_btn != null, "date-single cell renders calendar picker button")
	pick_btn.pressed.emit()
	var popup := _find(pick_btn, "PopupPanel") as PopupPanel
	t.check(popup != null and _has_text(popup, "January 2024"), "calendar popup opens on parsed year and month")
	var day20: Button = null
	if popup != null:
		for b in popup.find_children("*", "Button", true, false):
			if (b as Button).text == "20":
				day20 = b as Button
				break
	t.check(day20 != null, "calendar popup renders day 20 button")
	if day20 != null:
		day20.pressed.emit()
	t.check(r1_date_in.text == "2024-01-20", "picking day 20 updates date LineEdit")
	var sched: Array = r.get_form_values().get("schedule", [])
	t.check(sched[0]["values"][0] == "2024-01-20", "picking day 20 commits ISO date to form values")
	t.check(bar.visible and _has_text(bar, "1 change made"), "picking a new date marks table dirty")

	# Invalid typed date does not overwrite stored value and reverts on focus exit; valid leap date commits.
	r1_date_in.text = "2024-02-30"
	r1_date_in.text_changed.emit("2024-02-30")
	t.check(r.get_form_values()["schedule"][0]["values"][0] == "2024-01-20", "invalid calendar date does not corrupt stored value")
	r1_date_in.focus_exited.emit()
	t.check(r1_date_in.text == "2024-01-20", "focus exit reverts invalid typed date to stored value")
	r1_date_in.text = "2024-02-29"
	r1_date_in.text_changed.emit("2024-02-29")
	t.check(r.get_form_values()["schedule"][0]["values"][0] == "2024-02-29", "valid leap year date commits cleanly")
	r1_date_in.text = ""
	r1_date_in.text_changed.emit("")
	t.check(r.get_form_values()["schedule"][0]["values"][0] == "", "clearing a date cell commits empty string")

	# URL cell handling: valid https link, dangerous scheme rejection, schemeless domain normalization, warning indicator.
	var r1_url_cell := grid.get_child(3) as Control
	var r2_url_cell := grid.get_child(5) as Control
	var r3_url_cell := grid.get_child(7) as Control
	var r1_open := r1_url_cell.find_child("OpenLink", true, false) as Button
	var r1_warn := r1_url_cell.find_child("Warning", true, false) as Label
	t.check(r1_open != null and not r1_open.disabled and r1_warn != null and not r1_warn.visible, "valid https URL enables open button and hides warning")
	r1_open.pressed.emit()
	t.check(urls == ["https://www.openui.com/docs"], "clicking open button on valid URL emits url_requested", str(urls))

	var r2_url_in := _find(r2_url_cell, "LineEdit") as LineEdit
	var r2_open := r2_url_cell.find_child("OpenLink", true, false) as Button
	var r2_warn := r2_url_cell.find_child("Warning", true, false) as Label
	t.check(r2_open != null and r2_open.disabled and r2_warn != null and r2_warn.visible and r2_warn.tooltip_text.contains("valid URL"), "dangerous javascript URL disables open button and shows warning tooltip")
	r2_open.pressed.emit()
	t.check(urls == ["https://www.openui.com/docs"], "pressing disabled open button on javascript URL never emits url_requested", str(urls))
	for bad_url in ["java\tscript:alert(1)", "file:///etc/passwd", "data:text/html,hi", "not a url"]:
		r2_url_in.text = bad_url
		r2_url_in.text_changed.emit(bad_url)
		t.check(r2_open.disabled and r2_warn.visible, "unsafe or invalid URL '%s' stays blocked with warning" % bad_url)
		r2_open.pressed.emit()
	t.check(urls == ["https://www.openui.com/docs"], "none of the unsafe or invalid URLs emit url_requested", str(urls))

	var r3_url_in := _find(r3_url_cell, "LineEdit") as LineEdit
	var r3_open := r3_url_cell.find_child("OpenLink", true, false) as Button
	var r3_warn := r3_url_cell.find_child("Warning", true, false) as Label
	t.check(r3_open != null and not r3_open.disabled and r3_warn != null and not r3_warn.visible, "valid schemeless domain enables open button without warning")
	r3_open.pressed.emit()
	t.check(urls == ["https://www.openui.com/docs", "https://openui.com/guide"], "schemeless domain opens with https scheme", str(urls))
	r3_url_in.text = ""
	r3_url_in.text_changed.emit("")
	t.check(r3_open.disabled and not r3_warn.visible, "empty URL disables open button and hides warning")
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

	var bad_edit := '$cols = [{type: 99, key: "k", header: "BadType", width: "wide"}, "bad-col", {type: "select", key: "s", header: "Opts", options: "bad-opts"}, {type: "date-single", key: "k", header: "DupKeyDate"}, {type: "url", key: "", header: "NoKeyUrl"}]\n' \
		+ '$rows = [{id: "1", values: "not-array"}, "bad-row", {id: "1", values: [null, 42, {}, []]}, {values: ["no-id", "opt", "bad-date", "javascript:alert(1)"]}]\n' \
		+ 'root = EditableTable("malformed", $cols, $rows)'
	r.set_text(bad_edit, true)
	r.render_now()
	t.check(_find(r, "GridContainer") != null, "EditableTable tolerates malformed columns, duplicate keys/ids, date/url junk, options, widths and non-array row values")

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
