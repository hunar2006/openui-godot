class_name OpenUIDataComponents
extends RefCounted
## Builders for tables and charts.

const PAGE_SIZE := 10


static func _clear_extra(node: Node, keep: int) -> void:
	while node.get_child_count() > keep:
		var last := node.get_child(node.get_child_count() - 1)
		node.remove_child(last)
		last.queue_free()


class TableBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var panel := PanelContainer.new()
		panel.name = "Frame"
		panel.theme_type_variation = &"OpenUICardSunk"
		box.add_child(panel)
		var scroll := ScrollContainer.new()
		scroll.name = "Scroll"
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		panel.add_child(scroll)
		var grid := GridContainer.new()
		grid.name = "Grid"
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 0)
		grid.add_theme_constant_override("v_separation", 0)
		scroll.add_child(grid)
		var pager := HBoxContainer.new()
		pager.name = "Pager"
		pager.alignment = BoxContainer.ALIGNMENT_END
		pager.visible = false
		var prev := Button.new()
		prev.name = "Prev"
		prev.text = OpenUIIcons.glyph("chevron-left", "‹")
		prev.theme_type_variation = &"OpenUIButtonSecondary"
		var label := Label.new()
		label.name = "Page"
		label.theme_type_variation = &"OpenUIMuted"
		var next := Button.new()
		next.name = "Next"
		next.text = OpenUIIcons.glyph("chevron-right", "›")
		next.theme_type_variation = &"OpenUIButtonSecondary"
		pager.add_child(prev)
		pager.add_child(label)
		pager.add_child(next)
		box.add_child(pager)
		prev.pressed.connect(func() -> void:
			box.set_meta(&"page", maxi(0, int(box.get_meta(&"page", 0)) - 1))
			_ctx.renderer.call("queue_render"))
		next.pressed.connect(func() -> void:
			box.set_meta(&"page", int(box.get_meta(&"page", 0)) + 1)
			_ctx.renderer.call("queue_render"))
		return box

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var cols: Array = []
		for c in array_prop(props, "columns"):
			if OpenUIValues.is_element(c):
				var data: Variant = c["props"].get("data")
				cols.append({"label": str_prop(c["props"], "label"), "type": str_prop(c["props"], "type", "string"),
					"data": data if data is Array else ([] if data == null else [data])})
		var grid := node.get_node("Frame/Scroll/Grid") as GridContainer
		var rows := 0
		for c in cols:
			rows = maxi(rows, (c["data"] as Array).size())
		var pages := maxi(1, ceili(rows / float(OpenUIDataComponents.PAGE_SIZE)))
		var page := clampi(int(node.get_meta(&"page", 0)), 0, pages - 1)
		node.set_meta(&"page", page)
		var start := page * OpenUIDataComponents.PAGE_SIZE
		var visible_rows := clampi(rows - start, 0, OpenUIDataComponents.PAGE_SIZE)
		grid.columns = maxi(1, cols.size())
		var needed := cols.size() * (visible_rows + 1)
		OpenUIDataComponents._clear_extra(grid, needed)
		var i := 0
		for r in visible_rows + 1:
			for ci in cols.size():
				var cell: PanelContainer
				if i < grid.get_child_count():
					cell = grid.get_child(i) as PanelContainer
				else:
					cell = _make_cell()
					grid.add_child(cell)
				var header := r == 0
				cell.theme_type_variation = &"OpenUITableHeader" if header else &"OpenUITableCell"
				var value: Variant = cols[ci]["label"] if header else (cols[ci]["data"] as Array)[start + r - 1] if start + r - 1 < (cols[ci]["data"] as Array).size() else ""
				_set_cell(cell, value, header, cols[ci]["type"] == "number", ctx)
				i += 1
		var pager := node.get_node("Pager") as HBoxContainer
		pager.visible = pages > 1
		(pager.get_node("Page") as Label).text = "%d / %d" % [page + 1, pages]
		(pager.get_node("Prev") as Button).disabled = page == 0
		(pager.get_node("Next") as Button).disabled = page >= pages - 1

	func _make_cell() -> PanelContainer:
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var box := HBoxContainer.new()
		box.name = "Box"
		cell.add_child(box)
		var label := Label.new()
		label.name = "Text"
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(label)
		return cell

	func _set_cell(cell: PanelContainer, value: Variant, header: bool, numeric: bool, ctx: OpenUIRenderContext) -> void:
		var label := cell.get_node("Box/Text") as Label
		var element := OpenUIValues.is_element(value)
		label.visible = not element
		if not element:
			label.text = OpenUIValues.display(value)
			label.theme_type_variation = &"OpenUIBold" if header else &""
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if numeric else HORIZONTAL_ALIGNMENT_LEFT
		ctx.sync_children(cell.get_node("Box"), [value] if element else [])


class EditableTableBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		var panel := PanelContainer.new()
		panel.theme_type_variation = &"OpenUICardSunk"
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var scroll := ScrollContainer.new()
		scroll.name = "Scroll"
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		panel.add_child(scroll)
		var grid := GridContainer.new()
		grid.name = "Grid"
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		scroll.add_child(grid)
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var field_name := str_prop(props, "name", "table")
		var form := ctx.current_form()
		var columns: Array = array_prop(props, "columns").filter(func(c: Variant) -> bool: return c is Dictionary)
		var data: Array = array_prop(props, "data").filter(func(d: Variant) -> bool: return d is Dictionary)
		ctx.register_field(field_name, null)
		# The user's edits win over the streamed data once they exist.
		var rows: Variant = ctx.field_value(field_name)
		if not rows is Array or (rows as Array).size() != data.size():
			rows = OpenUIValues.deep_copy(data)
			ctx.set_field_value(form, field_name, rows)
		var grid := node.get_node("Scroll/Grid") as GridContainer
		var signature := JSON.stringify(columns) + "|" + str(data.size())
		if grid.get_meta(&"sig", "") != signature:
			grid.set_meta(&"sig", signature)
			OpenUIDataComponents._clear_extra(grid, 0)
			grid.columns = maxi(1, columns.size())
			for c in columns:
				var h := Label.new()
				h.theme_type_variation = &"OpenUIBold"
				h.text = OpenUIValues.display(c.get("header", c.get("key", "")))
				grid.add_child(h)
			for r in data.size():
				for ci in columns.size():
					grid.add_child(_make_editor(columns[ci], r, ci, field_name, form, ctx))
		var idx := columns.size()
		for r in (rows as Array).size():
			var values: Array = rows[r].get("values", []) if rows[r] is Dictionary else []
			for ci in columns.size():
				if idx < grid.get_child_count():
					_set_editor(grid.get_child(idx) as Control, values[ci] if ci < values.size() else "")
				idx += 1

	func _make_editor(col: Dictionary, r: int, ci: int, field_name: String, form: String, ctx: OpenUIRenderContext) -> Control:
		var editor: Control
		var commit := func(v: Variant) -> void:
			var rows: Variant = ctx.field_value(field_name, null, null, form)
			if rows is Array and r < rows.size() and rows[r] is Dictionary:
				var values: Array = rows[r].get("values", [])
				while values.size() <= ci:
					values.append("")
				values[ci] = v
				rows[r]["values"] = values
				ctx.set_field_value(form, field_name, rows)
		match str(col.get("type", "text")):
			"select":
				var ob := OptionButton.new()
				for o in col.get("options", []) if col.get("options") is Array else []:
					if o is Dictionary:
						ob.add_item(OpenUIValues.display(o.get("label", o.get("value"))))
						ob.set_item_metadata(ob.item_count - 1, o.get("value"))
				ob.item_selected.connect(func(i: int) -> void: commit.call(ob.get_item_metadata(i)))
				editor = ob
			"number":
				var le := LineEdit.new()
				le.alignment = HORIZONTAL_ALIGNMENT_RIGHT
				le.text_changed.connect(func(t: String) -> void: commit.call(t.to_float() if t.is_valid_float() else t))
				editor = le
			_:
				var le := LineEdit.new()
				if col.get("type") == "date-single":
					le.placeholder_text = "YYYY-MM-DD"
				elif col.get("type") == "url":
					le.placeholder_text = "https://"
				le.text_changed.connect(func(t: String) -> void: commit.call(t))
				editor = le
		var width: Variant = col.get("width")
		editor.custom_minimum_size.x = float(width) if OpenUIValues.is_number(width) else 120.0
		editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return editor

	func _set_editor(editor: Control, value: Variant) -> void:
		if editor is LineEdit:
			var le := editor as LineEdit
			var text := OpenUIValues.display(value)
			if le.text != text and not le.has_focus():
				le.text = text
		elif editor is OptionButton:
			var ob := editor as OptionButton
			for i in ob.item_count:
				if str(ob.get_item_metadata(i)) == str(value):
					if ob.selected != i:
						ob.select(i)
					break


class ChartBuilder extends OpenUIComponentBuilder:
	var kind: OpenUIChart.Kind

	func _init(p_kind: OpenUIChart.Kind) -> void:
		kind = p_kind

	func create(_props: Dictionary, _ctx: OpenUIRenderContext) -> Control:
		var chart := OpenUIChart.new()
		chart.kind = kind
		if kind in [OpenUIChart.Kind.STACKED_BAR]:
			chart.custom_minimum_size.y = 90
		return chart

	func update(node: Control, props: Dictionary, _ctx: OpenUIRenderContext) -> void:
		var chart := node as OpenUIChart
		chart.variant = str_prop(props, "variant")
		chart.x_label = str_prop(props, "xLabel")
		chart.y_label = str_prop(props, "yLabel")
		chart.appearance = str_prop(props, "appearance", "circular")
		var h := num_prop(props, "height", 0.0)
		if h > 0:
			chart.custom_minimum_size.y = clampf(h, 80, 800)
		var labels := array_prop(props, "labels")
		match kind:
			OpenUIChart.Kind.PIE, OpenUIChart.Kind.RADIAL, OpenUIChart.Kind.STACKED_BAR:
				var values: Array = []
				var slice_labels: Array = []
				for v in array_prop(props, "values"):
					if OpenUIValues.is_element(v):
						slice_labels.append(v["props"].get("category", ""))
						values.append(v["props"].get("value", 0))
					else:
						values.append(v)
				chart.set_data(labels if slice_labels.is_empty() else slice_labels, [], values)
			OpenUIChart.Kind.SCATTER:
				var datasets: Array = []
				for d in array_prop(props, "datasets"):
					if not OpenUIValues.is_element(d):
						continue
					var pts: Array = []
					for p in d["props"].get("points", []) if d["props"].get("points") is Array else []:
						var pp: Dictionary = p["props"] if OpenUIValues.is_element(p) else (p if p is Dictionary else {})
						if OpenUIValues.is_number(pp.get("x")) and OpenUIValues.is_number(pp.get("y")):
							pts.append(Vector3(pp["x"], pp["y"], float(pp["z"]) if OpenUIValues.is_number(pp.get("z")) else 0.0))
					datasets.append({"name": str_prop(d["props"], "name"), "points": pts})
				chart.set_data([], [], [], datasets)
			_:
				var series: Array = []
				for s in array_prop(props, "series"):
					if OpenUIValues.is_element(s):
						var vals: Variant = s["props"].get("values")
						series.append({"name": str_prop(s["props"], "category"), "values": vals if vals is Array else []})
				chart.set_data(labels, series)
