class_name OpenUIDataComponents
extends RefCounted
## Builders for tables and charts.

const PAGE_SIZE := 10


class TableBuilder extends OpenUIComponentBuilder:
	const CELL_KEY_META := &"openui_cell_key"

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
			if is_instance_valid(_ctx.renderer):
				_ctx.renderer.call("queue_render"))
		next.pressed.connect(func() -> void:
			box.set_meta(&"page", int(box.get_meta(&"page", 0)) + 1)
			if is_instance_valid(_ctx.renderer):
				_ctx.renderer.call("queue_render"))
		return box

	static func _col_key(col_el: Dictionary, fallback_idx: int) -> String:
		var cid: Variant = col_el.get("componentId")
		if cid is String and cid != "":
			return "c:" + cid
		var sid: Variant = col_el.get("statementId")
		if sid is String and sid != "":
			return "s:" + sid
		return "i:%d" % fallback_idx

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		# A finished statement shares immutable props across chunks. Only skip
		# scalar pages: nested controls still need form registration and updates.
		var requested_page := int(node.get_meta(&"page", 0))
		if is_same(meta(node, &"openui_static_table"), props) and requested_page == node.get_meta(&"openui_static_page", 0):
			return
		var static_page: bool = ctx.current.get("hasDynamicProps", true) == false
		var cols: Array[Dictionary] = []
		var col_occ := {}
		for c in array_prop(props, "columns"):
			if not OpenUIValues.is_element(c):
				continue
			var cp_val: Variant = c.get("props")
			if not cp_val is Dictionary:
				continue
			var cp: Dictionary = cp_val
			var data: Variant = cp.get("data")
			var base_key := _col_key(c, cols.size())
			var count: int = int(col_occ.get(base_key, 0))
			col_occ[base_key] = count + 1
			var col_key := base_key if count == 0 else "%s#%d" % [base_key, count]
			cols.append({
				"key": col_key,
				"label": str_prop(cp, "label"),
				"type": str_prop(cp, "type", "string"),
				"data": data if data is Array else ([] if data == null else [data]),
			})
		var grid := node.get_node("Frame/Scroll/Grid") as GridContainer
		var rows := 0
		for c in cols:
			rows = maxi(rows, (c["data"] as Array).size())
		var pages := maxi(1, ceili(rows / float(OpenUIDataComponents.PAGE_SIZE)))
		var page := clampi(requested_page, 0, pages - 1)
		node.set_meta(&"page", page)
		var start := page * OpenUIDataComponents.PAGE_SIZE
		var visible_rows := clampi(rows - start, 0, OpenUIDataComponents.PAGE_SIZE)
		var desired_cols := maxi(1, cols.size())
		if grid.columns != desired_cols:
			grid.columns = desired_cols
		var existing := {}
		var stale: Array[Node] = []
		for child in grid.get_children():
			if child.is_queued_for_deletion():
				continue
			var ck: Variant = child.get_meta(CELL_KEY_META, "")
			if child is PanelContainer and ck is String and ck != "" and not existing.has(ck):
				existing[ck] = child
			else:
				stale.append(child)
		var needed_keys := {}
		if not cols.is_empty():
			for r in visible_rows + 1:
				for ci in cols.size():
					needed_keys["r:%d:%s" % [r, cols[ci]["key"]]] = true
		for k in existing.keys():
			if not needed_keys.has(k):
				stale.append(existing[k])
				existing.erase(k)
		for dead in stale:
			if dead.get_parent() == grid:
				grid.remove_child(dead)
			dead.queue_free()
		if not cols.is_empty():
			var idx := 0
			for r in visible_rows + 1:
				var header := r == 0
				for ci in cols.size():
					var col_info: Dictionary = cols[ci]
					var cell_key := "r:%d:%s" % [r, col_info["key"]]
					var cell: PanelContainer = existing.get(cell_key)
					if cell == null:
						cell = _make_cell()
						cell.set_meta(CELL_KEY_META, cell_key)
						grid.add_child(cell)
					else:
						existing.erase(cell_key)
					var variation: StringName = &"OpenUITableHeader" if header else &"OpenUITableCell"
					if cell.theme_type_variation != variation:
						cell.theme_type_variation = variation
					var col_data: Array = col_info["data"]
					var row_idx := start + r - 1
					var value: Variant = col_info["label"] if header else (col_data[row_idx] if row_idx < col_data.size() else "")
					if value is Array or value is Dictionary:
						static_page = false
					_set_cell(cell, value, header, col_info["type"] == "number", ctx)
					if cell.get_index() != idx:
						grid.move_child(cell, idx)
					idx += 1
		var pager := node.get_node("Pager") as HBoxContainer
		pager.visible = pages > 1
		var page_label := pager.get_node("Page") as Label
		var page_text := "%d / %d" % [page + 1, pages]
		if page_label.text != page_text:
			page_label.text = page_text
		(pager.get_node("Prev") as Button).disabled = page == 0
		(pager.get_node("Next") as Button).disabled = page >= pages - 1
		if static_page:
			node.set_meta(&"openui_static_table", props)
			node.set_meta(&"openui_static_page", page)
		elif node.has_meta(&"openui_static_table"):
			node.remove_meta(&"openui_static_table")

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
		var box := cell.get_node("Box") as HBoxContainer
		var label := box.get_node("Text") as Label
		var element: bool = ctx.is_valid_element(value) or (value is Array and value.any(ctx.is_valid_element))
		if label.visible != (not element):
			label.visible = not element
		if not element:
			var text := OpenUIValues.display(value)
			if label.text != text:
				label.text = text
			var text_var: StringName = &"OpenUIBold" if header else &""
			if label.theme_type_variation != text_var:
				label.theme_type_variation = text_var
			var align := HORIZONTAL_ALIGNMENT_RIGHT if numeric else HORIZONTAL_ALIGNMENT_LEFT
			if label.horizontal_alignment != align:
				label.horizontal_alignment = align
			if box.get_child_count() > 1:
				ctx.sync_children(box, [])
		else:
			ctx.sync_children(box, value)


class EditableTableBuilder extends OpenUIComponentBuilder:
	const CELL_KEY_META := &"openui_edit_cell_key"
	const KIND_META := &"openui_editor_kind"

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

	static func _editor_kind(col: Dictionary) -> String:
		var t := str_prop(col, "type", "text")
		if t == "select" or t == "number":
			return t
		return "text"

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var field_name := str_prop(props, "name", "table")
		var form := ctx.current_form()
		var columns: Array[Dictionary] = []
		for c in array_prop(props, "columns"):
			if c is Dictionary:
				columns.append(c)
		var data: Array[Dictionary] = []
		for d in array_prop(props, "data"):
			if d is Dictionary:
				data.append(d)
		ctx.register_field(field_name, null)
		var edited_val: Variant = meta(node, &"openui_edited")
		var edited: Dictionary = edited_val if edited_val is Dictionary else {}
		if not node.has_meta(&"openui_edited"):
			node.set_meta(&"openui_edited", edited)
		if not OpenUIValues.str_is(node.get_meta(&"openui_field_name", ""), field_name):
			node.set_meta(&"openui_field_name", field_name)
			edited.clear()
		var existing_rows: Variant = ctx.field_value(field_name)
		var prev_rows: Array = existing_rows if existing_rows is Array else []
		var rows: Array = []
		var rows_changed := not (existing_rows is Array) or prev_rows.size() != data.size()
		for r in data.size():
			var merged_row: Dictionary = OpenUIValues.deep_copy(data[r])
			var raw_src_vals: Variant = merged_row.get("values")
			var vals: Array = raw_src_vals if raw_src_vals is Array else []
			merged_row["values"] = vals
			var prev_vals: Array = []
			if r < prev_rows.size() and prev_rows[r] is Dictionary:
				var raw_prev: Variant = prev_rows[r].get("values")
				if raw_prev is Array:
					prev_vals = raw_prev
			for ci in maxi(vals.size(), prev_vals.size()):
				var edit_key := "%d:%d" % [r, ci]
				if edited.has(edit_key) and ci < prev_vals.size():
					while vals.size() <= ci:
						vals.append("")
					vals[ci] = prev_vals[ci]
			if not rows_changed and r < prev_rows.size():
				if not (prev_rows[r] is Dictionary) or merged_row != prev_rows[r]:
					rows_changed = true
			rows.append(merged_row)
		if rows_changed:
			ctx.set_field_value(form, field_name, rows)
		var grid := node.get_node("Scroll/Grid") as GridContainer
		var desired_cols := maxi(1, columns.size())
		if grid.columns != desired_cols:
			grid.columns = desired_cols
		var existing := {}
		var stale: Array[Node] = []
		for child in grid.get_children():
			if child.is_queued_for_deletion():
				continue
			var ck: Variant = child.get_meta(CELL_KEY_META, "")
			if child is Control and ck is String and ck != "" and not existing.has(ck):
				existing[ck] = child
			else:
				stale.append(child)
		var needed := {}
		if not columns.is_empty():
			for ci in columns.size():
				needed["h:%d" % ci] = "header"
			for r in rows.size():
				for ci in columns.size():
					needed["e:%d:%d" % [r, ci]] = _editor_kind(columns[ci])
		for k in existing.keys():
			var cell_node: Control = existing[k]
			if not needed.has(k) or not OpenUIValues.str_is(cell_node.get_meta(KIND_META, ""), String(needed[k])):
				stale.append(cell_node)
				existing.erase(k)
		for dead in stale:
			if dead.get_parent() == grid:
				grid.remove_child(dead)
			dead.queue_free()
		if columns.is_empty():
			return
		var idx := 0
		for ci in columns.size():
			var hkey := "h:%d" % ci
			var h: Label = existing.get(hkey) as Label
			if h == null:
				h = Label.new()
				h.theme_type_variation = &"OpenUIBold"
				h.set_meta(CELL_KEY_META, hkey)
				h.set_meta(KIND_META, "header")
				grid.add_child(h)
			else:
				existing.erase(hkey)
			var htext := OpenUIValues.display(columns[ci].get("header", columns[ci].get("key", "")))
			if h.text != htext:
				h.text = htext
			if h.get_index() != idx:
				grid.move_child(h, idx)
			idx += 1
		for r in rows.size():
			var raw_vals: Variant = rows[r].get("values") if rows[r] is Dictionary else null
			var values: Array = raw_vals if raw_vals is Array else []
			for ci in columns.size():
				var ekey := "e:%d:%d" % [r, ci]
				var kind := _editor_kind(columns[ci])
				var editor: Control = existing.get(ekey)
				if editor == null:
					editor = _make_editor(node, kind, ctx)
					editor.set_meta(CELL_KEY_META, ekey)
					editor.set_meta(KIND_META, kind)
					grid.add_child(editor)
				else:
					existing.erase(ekey)
				_configure_editor(editor, columns[ci], r, ci, field_name, form)
				_set_editor(editor, values[ci] if ci < values.size() else "")
				if editor.get_index() != idx:
					grid.move_child(editor, idx)
				idx += 1

	func _make_editor(table_node: Control, kind: String, ctx: OpenUIRenderContext) -> Control:
		var editor: Control
		match kind:
			"select":
				var ob := OptionButton.new()
				ob.item_selected.connect(func(i: int) -> void: _commit_editor(table_node, ob, ob.get_item_metadata(i), ctx))
				editor = ob
			"number":
				var le := LineEdit.new()
				le.alignment = HORIZONTAL_ALIGNMENT_RIGHT
				le.text_changed.connect(func(t: String) -> void: _commit_editor(table_node, le, t.to_float() if t.is_valid_float() else t, ctx))
				editor = le
			_:
				var le := LineEdit.new()
				le.text_changed.connect(func(t: String) -> void: _commit_editor(table_node, le, t, ctx))
				editor = le
		editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return editor

	func _commit_editor(table_node: Control, editor: Control, v: Variant, ctx: OpenUIRenderContext) -> void:
		var meta_val: Variant = editor.get_meta(&"openui_cell_meta", {})
		if not meta_val is Dictionary:
			return
		var r: int = int(meta_val.get("r", -1))
		var ci: int = int(meta_val.get("ci", -1))
		var field_name: String = str(meta_val.get("field", ""))
		var form: String = str(meta_val.get("form", ""))
		if r < 0 or ci < 0 or field_name == "":
			return
		var rows_val: Variant = ctx.field_value(field_name, null, null, form)
		if not rows_val is Array:
			return
		var rows_arr: Array = rows_val
		if r >= rows_arr.size() or not (rows_arr[r] is Dictionary):
			return
		var raw_vals: Variant = rows_arr[r].get("values")
		var values: Array = raw_vals if raw_vals is Array else []
		while values.size() <= ci:
			values.append("")
		values[ci] = v
		rows_arr[r]["values"] = values
		var edited_val: Variant = meta(table_node, &"openui_edited")
		if edited_val is Dictionary:
			edited_val["%d:%d" % [r, ci]] = true
		ctx.set_field_value(form, field_name, rows_arr)

	func _configure_editor(editor: Control, col: Dictionary, r: int, ci: int, field_name: String, form: String) -> void:
		editor.set_meta(&"openui_cell_meta", {"r": r, "ci": ci, "field": field_name, "form": form})
		var width: Variant = col.get("width")
		var target_w := float(width) if OpenUIValues.is_number(width) and is_finite(float(width)) and float(width) > 0.0 else 120.0
		if editor.custom_minimum_size.x != target_w:
			editor.custom_minimum_size.x = target_w
		if editor is OptionButton:
			var ob := editor as OptionButton
			var raw_opts: Variant = col.get("options")
			var opts: Array = raw_opts if raw_opts is Array else []
			var opt_sig := JSON.stringify(opts)
			if not OpenUIValues.str_is(ob.get_meta(&"openui_opts_sig", ""), opt_sig):
				ob.set_meta(&"openui_opts_sig", opt_sig)
				ob.clear()
				for o in opts:
					if o is Dictionary:
						ob.add_item(OpenUIValues.display(o.get("label", o.get("value"))))
						ob.set_item_metadata(ob.item_count - 1, o.get("value"))
		elif editor is LineEdit:
			var le := editor as LineEdit
			var col_type := str_prop(col, "type", "text")
			var ph := "YYYY-MM-DD" if col_type == "date-single" else ("https://" if col_type == "url" else "")
			if le.placeholder_text != ph:
				le.placeholder_text = ph

	func _set_editor(editor: Control, value: Variant) -> void:
		if editor is LineEdit:
			var le := editor as LineEdit
			var text := OpenUIValues.display(value)
			if le.text != text and not le.has_focus():
				le.text = text
		elif editor is OptionButton:
			var ob := editor as OptionButton
			if value == null:
				return
			var wanted := OpenUIValues.display(value)
			for i in ob.item_count:
				var meta_v: Variant = ob.get_item_metadata(i)
				if meta_v != null and OpenUIValues.display(meta_v) == wanted:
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
		if kind == OpenUIChart.Kind.STACKED_BAR:
			chart.custom_minimum_size.y = 90.0
		return chart

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var chart := node as OpenUIChart
		chart.streaming = ctx.streaming
		chart.animate_changes = ctx.animate
		chart.variant = str_prop(props, "variant")
		chart.x_label = str_prop(props, "xLabel")
		chart.y_label = str_prop(props, "yLabel")
		chart.appearance = str_prop(props, "appearance", "circular")
		var h := num_prop(props, "height", 0.0)
		var default_h := 90.0 if kind == OpenUIChart.Kind.STACKED_BAR else 220.0
		var target_h := clampf(h, 80.0, 800.0) if is_finite(h) and h > 0.0 else default_h
		if chart.custom_minimum_size.y != target_h:
			chart.custom_minimum_size.y = target_h
		var labels := array_prop(props, "labels")
		match kind:
			OpenUIChart.Kind.PIE, OpenUIChart.Kind.RADIAL, OpenUIChart.Kind.STACKED_BAR:
				var values: Array = []
				var slice_labels: Array = []
				var has_slice_labels := false
				var raw_values := array_prop(props, "values")
				# A query may supply complete slices instead of parallel arrays.
				if not labels.is_empty() and labels[0] is Dictionary:
					raw_values = labels
				for i in raw_values.size():
					var v: Variant = raw_values[i]
					if OpenUIValues.is_element(v) and v.get("props") is Dictionary:
						var vp: Dictionary = v["props"]
						slice_labels.append(vp.get("category", ""))
						values.append(vp.get("value", 0))
						has_slice_labels = true
					elif v is Dictionary and (v.has("category") or v.has("value")):
						slice_labels.append(v.get("category", ""))
						values.append(v.get("value", 0))
						has_slice_labels = true
					else:
						slice_labels.append(labels[i] if i < labels.size() else "")
						values.append(v)
				chart.set_data(slice_labels if has_slice_labels else labels, [], values)
			OpenUIChart.Kind.SCATTER:
				var datasets: Array = []
				for d in array_prop(props, "datasets"):
					var dp: Dictionary
					if OpenUIValues.is_element(d) and d.get("props") is Dictionary:
						dp = d["props"]
					elif d is Dictionary and d.has("points"):
						dp = d
					else:
						continue
					var pts: Array = []
					var raw_pts: Variant = dp.get("points")
					if raw_pts is Array:
						for p in raw_pts:
							var pp: Dictionary = {}
							if OpenUIValues.is_element(p) and p.get("props") is Dictionary:
								pp = p["props"]
							elif p is Dictionary:
								pp = p
							var x := num_prop(pp, "x", NAN)
							var y := num_prop(pp, "y", NAN)
							var z := num_prop(pp, "z")
							if is_finite(x) and is_finite(y):
								pts.append(Vector3(x, y, z if is_finite(z) else 0.0))
					datasets.append({"name": str_prop(dp, "name"), "points": pts})
				chart.set_data([], [], [], datasets)
			_:
				var source := array_prop(props, "series")
				if not source.is_empty() and source[0] is Array:
					_set_query_rows(chart, labels, source)
					return
				var series: Array = []
				for s in source:
					var sp: Dictionary
					if OpenUIValues.is_element(s) and s.get("props") is Dictionary:
						sp = s["props"]
					elif s is Dictionary and s.has("values"):
						sp = s
					else:
						continue
					var vals: Variant = sp.get("values")
					series.append({"name": str_prop(sp, "category", str_prop(sp, "name")), "values": vals if vals is Array else []})
				chart.set_data(labels, series)

	# Query results put categories in column zero and measurements to the right.
	static func _set_query_rows(chart: OpenUIChart, columns: Array, rows: Array) -> void:
		var labels: Array = []
		var series: Array[Dictionary] = []
		for i in range(1, columns.size()):
			series.append({"name": OpenUIValues.display(columns[i]), "values": []})
		for row in rows:
			if not row is Array:
				continue
			labels.append(row[0] if not row.is_empty() else null)
			for i in series.size():
				var cell: Variant = row[i + 1] if i + 1 < row.size() else null
				series[i]["values"].append(_chart_number(cell))
		chart.set_data(labels, series)

	static func _chart_number(value: Variant) -> Variant:
		if value is bool:
			return 1.0 if value else 0.0
		if value is String and not value.strip_edges().is_empty():
			value = OpenUIValues.js_string_to_number(value)
		return float(value) if OpenUIValues.is_number(value) and is_finite(float(value)) else null
