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
	const STATE_META := &"openui_edit_state"

	var _iso_date_re: RegEx
	var _ctrl_re: RegEx
	var _dangerous_scheme_re: RegEx
	var _valid_url_re: RegEx
	var _http_scheme_re: RegEx

	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", ctx.gap("s"))
		var panel := PanelContainer.new()
		panel.name = "Frame"
		panel.theme_type_variation = &"OpenUICardSunk"
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(panel)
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
		var bar := HBoxContainer.new()
		bar.name = "ChangesBar"
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.add_theme_constant_override("separation", ctx.gap("s"))
		bar.visible = false
		var count_lbl := Label.new()
		count_lbl.name = "ChangesCount"
		count_lbl.theme_type_variation = &"OpenUIMuted"
		count_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.add_child(count_lbl)
		var reset_btn := Button.new()
		reset_btn.name = "Reset"
		reset_btn.theme_type_variation = &"OpenUIButtonSecondary"
		reset_btn.text = "Reset"
		reset_btn.pressed.connect(func() -> void: _reset_changes(box, ctx))
		bar.add_child(reset_btn)
		var save_btn := Button.new()
		save_btn.name = "Save"
		save_btn.theme_type_variation = &"OpenUIButtonPrimary"
		save_btn.text = "Save Changes"
		save_btn.pressed.connect(func() -> void: _save_changes(box, ctx))
		bar.add_child(save_btn)
		box.add_child(bar)
		return box

	static func _editor_kind(col: Dictionary) -> String:
		var t := str_prop(col, "type", "text")
		if t == "select" or t == "number" or t == "date-single" or t == "url":
			return t
		return "text"

	static func _header_icon_name(kind: String) -> String:
		match kind:
			"url":
				return "link"
			"date-single":
				return "calendar-days"
			"select":
				return "list"
		return "type"

	static func _col_width(col: Dictionary) -> float:
		var width: Variant = col.get("width")
		return float(width) if OpenUIValues.is_number(width) and is_finite(float(width)) and float(width) > 0.0 else 120.0

	# Length prefix keeps punctuation in ids distinct from the cell key separators.
	static func _stable_key(raw: Variant, fallback_idx: int, occ: Dictionary) -> String:
		var key := OpenUIValues.display(raw) if raw is String or OpenUIValues.is_number(raw) else ""
		var base := "%d:%s" % [key.length(), key] if key != "" else "i:%d" % fallback_idx
		var count: int = int(occ.get(base, 0))
		occ[base] = count + 1
		return "%s#%d" % [base, count]

	static func _state(node: Control) -> Dictionary:
		var st_val: Variant = meta(node, STATE_META)
		if st_val is Dictionary:
			return st_val
		var st := {
			"field_name": "",
			"form": "",
			"streaming": false,
			"edits": {},
			"baseline": {},
			"baseline_ready": false,
			"col_keys": [],
			"col_types": [],
			"row_keys": [],
			"raw_rows": [],
		}
		node.set_meta(STATE_META, st)
		return st

	static func _values_equal(a: Variant, b: Variant, depth: int = 0) -> bool:
		if depth > 16:
			return false
		if a == null or b == null:
			return a == null and b == null
		if OpenUIValues.is_number(a) and OpenUIValues.is_number(b):
			var fa := float(a)
			var fb := float(b)
			if is_nan(fa) and is_nan(fb):
				return true
			return fa == fb
		if (a is String or a is StringName) and (b is String or b is StringName):
			return String(a) == String(b)
		if a is bool and b is bool:
			return a == b
		if a is Array and b is Array:
			var aa := a as Array
			var bb := b as Array
			if aa.size() != bb.size():
				return false
			for i in aa.size():
				if not _values_equal(aa[i], bb[i], depth + 1):
					return false
			return true
		if a is Dictionary and b is Dictionary:
			var da := a as Dictionary
			var db := b as Dictionary
			if da.size() != db.size():
				return false
			for k in da:
				if not db.has(k) or not _values_equal(da[k], db[k], depth + 1):
					return false
			return true
		if typeof(a) != typeof(b):
			return false
		return a == b

	func _parse_date(value: Variant) -> String:
		if value == null:
			return ""
		if OpenUIValues.is_number(value):
			var f := float(value)
			if not is_finite(f) or absf(f) > 8.64e15:
				return ""
			var secs := int(floor(f / 1000.0))
			var d := Time.get_date_dict_from_unix_time(secs)
			var y := int(d.get("year", 0))
			var m := int(d.get("month", 0))
			var day := int(d.get("day", 0))
			if OpenUICalendarPopup.valid_day(y, m, day):
				return "%04d-%02d-%02d" % [y, m, day]
			return ""
		if not (value is String or value is StringName):
			return ""
		var s := String(value).strip_edges()
		if s == "":
			return ""
		if _iso_date_re == null:
			_iso_date_re = RegEx.create_from_string("^(\\d{4})-(\\d{2})-(\\d{2})(?:$|[T\\s]\\d{2}:\\d{2}(?::\\d{2}(?:\\.\\d+)?)?(?:Z|[+-]\\d{2}:?\\d{2})?)$")
		var m_res := _iso_date_re.search(s)
		if m_res == null:
			return ""
		var y := m_res.get_string(1).to_int()
		var m := m_res.get_string(2).to_int()
		var day := m_res.get_string(3).to_int()
		if not OpenUICalendarPopup.valid_day(y, m, day):
			return ""
		return "%04d-%02d-%02d" % [y, m, day]

	func _safe_url(raw: String) -> String:
		var trimmed := raw.strip_edges()
		if trimmed == "":
			return ""
		if _ctrl_re == null:
			_ctrl_re = RegEx.create_from_string("[\\x00-\\x1f\\x7f]")
		if _dangerous_scheme_re == null:
			_dangerous_scheme_re = RegEx.create_from_string("(?i)^\\s*(?:javascript|data|vbscript|file)\\s*:")
		var normalized := _ctrl_re.sub(trimmed, "", true)
		if _dangerous_scheme_re.search(normalized) != null:
			return ""
		return trimmed

	func _is_valid_url(raw: String) -> bool:
		var trimmed := raw.strip_edges()
		if trimmed == "":
			return false
		if _valid_url_re == null:
			_valid_url_re = RegEx.create_from_string("(?i)^(?:https?://)?(?:(?:[a-z\\d](?:[a-z\\d-]*[a-z\\d])*\\.)+[a-z]{2,}|(?:\\d{1,3}\\.){3}\\d{1,3})(?::\\d+)?(?:/[-a-z\\d%_.~+]*)*(?:\\?[;&a-z\\d%_.~+=-]*)?(?:#[-a-z\\d_]*)?$")
		return _valid_url_re.search(trimmed) != null

	func _openable_url(raw: String) -> String:
		var safe := _safe_url(raw)
		if safe == "" or not _is_valid_url(safe):
			return ""
		if _http_scheme_re == null:
			_http_scheme_re = RegEx.create_from_string("(?i)^https?://")
		var candidate := safe if _http_scheme_re.search(safe) != null else ("https://" + safe)
		return candidate if OpenUIRenderer.is_safe_url(candidate) else ""

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var field_name := str_prop(props, "name", "table")
		if field_name == "":
			field_name = "table"
		var form := ctx.current_form()
		var columns: Array[Dictionary] = []
		var col_keys: Array[String] = []
		var col_types: Array[String] = []
		var col_occ := {}
		for c in array_prop(props, "columns"):
			if c is Dictionary:
				columns.append(c)
				col_keys.append(_stable_key(c.get("key"), columns.size() - 1, col_occ))
				col_types.append(_editor_kind(c))
		var data: Array[Dictionary] = []
		var row_keys: Array[String] = []
		var row_occ := {}
		for d in array_prop(props, "data"):
			if d is Dictionary:
				data.append(d)
				row_keys.append(_stable_key(d.get("id"), data.size() - 1, row_occ))
		ctx.register_field(field_name, null)
		var st := _state(node)
		var edits: Dictionary = st["edits"]
		var baseline: Dictionary = st["baseline"]
		if not OpenUIValues.str_is(st.get("field_name", ""), field_name):
			st["field_name"] = field_name
			edits.clear()
			baseline.clear()
			st["baseline_ready"] = false
		st["form"] = form
		st["streaming"] = ctx.streaming
		if not ctx.streaming and not bool(st["baseline_ready"]):
			st["baseline_ready"] = true
		var baseline_ready: bool = bool(st["baseline_ready"])
		var raw_rows: Array[Dictionary] = []
		var rows: Array = []
		for r in data.size():
			var row_key: String = row_keys[r]
			var raw_row: Dictionary = OpenUIValues.deep_copy(data[r])
			var raw_src_vals: Variant = raw_row.get("values")
			var raw_vals: Array = raw_src_vals if raw_src_vals is Array else []
			raw_row["values"] = raw_vals
			raw_rows.append(raw_row)
			var row_edits_val: Variant = edits.get(row_key)
			var row_edits: Dictionary = row_edits_val if row_edits_val is Dictionary else {}
			if baseline_ready:
				if not baseline.has(row_key) or not (baseline[row_key] is Dictionary):
					baseline[row_key] = {}
				var base_row: Dictionary = baseline[row_key]
				for ci in columns.size():
					var col_key: String = col_keys[ci]
					if not base_row.has(col_key) or not row_edits.has(col_key):
						var base_val: Variant = OpenUIValues.deep_copy(raw_vals[ci]) if ci < raw_vals.size() else ""
						base_row[col_key] = base_val
			var merged_row: Dictionary = OpenUIValues.deep_copy(raw_row)
			var vals: Array = merged_row["values"]
			for ci in columns.size():
				var col_key: String = col_keys[ci]
				if row_edits.has(col_key):
					while vals.size() <= ci:
						vals.append("")
					vals[ci] = OpenUIValues.deep_copy(row_edits[col_key])
			rows.append(merged_row)
		st["col_keys"] = col_keys
		st["col_types"] = col_types
		st["row_keys"] = row_keys
		st["raw_rows"] = raw_rows
		var existing_rows: Variant = ctx.field_value(field_name)
		var rows_changed := not (existing_rows is Array) or not _values_equal(existing_rows, rows)
		if rows_changed:
			ctx.set_field_value(form, field_name, rows)
		var grid := node.get_node("Frame/Scroll/Grid") as GridContainer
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
				needed["h:" + col_keys[ci]] = "header"
			for r in rows.size():
				var row_key: String = row_keys[r]
				for ci in columns.size():
					needed["e:%s:%s" % [row_key, col_keys[ci]]] = col_types[ci]
		for k in existing.keys():
			var cell_node: Control = existing[k]
			if not needed.has(k) or not OpenUIValues.str_is(cell_node.get_meta(KIND_META, ""), String(needed[k])):
				stale.append(cell_node)
				existing.erase(k)
		for dead in stale:
			if dead.get_parent() == grid:
				grid.remove_child(dead)
			dead.queue_free()
		if not columns.is_empty():
			var idx := 0
			for ci in columns.size():
				var hkey := "h:" + col_keys[ci]
				var h: PanelContainer = existing.get(hkey) as PanelContainer
				if h == null:
					h = _make_header()
					h.set_meta(CELL_KEY_META, hkey)
					h.set_meta(KIND_META, "header")
					grid.add_child(h)
				else:
					existing.erase(hkey)
				_configure_header(h, columns[ci], col_types[ci])
				if h.get_index() != idx:
					grid.move_child(h, idx)
				idx += 1
			for r in rows.size():
				var row_key: String = row_keys[r]
				var raw_vals: Variant = (rows[r] as Dictionary).get("values") if rows[r] is Dictionary else null
				var values: Array = raw_vals if raw_vals is Array else []
				for ci in columns.size():
					var col_key: String = col_keys[ci]
					var ekey := "e:%s:%s" % [row_key, col_key]
					var kind: String = col_types[ci]
					var editor: Control = existing.get(ekey) as Control
					if editor == null:
						editor = _make_editor(node, kind, ctx)
						editor.set_meta(CELL_KEY_META, ekey)
						editor.set_meta(KIND_META, kind)
						grid.add_child(editor)
					else:
						existing.erase(ekey)
					_configure_editor(editor, columns[ci], r, ci, row_key, col_key, field_name, form)
					_set_editor(editor, kind, values[ci] if ci < values.size() else "")
					if editor.get_index() != idx:
						grid.move_child(editor, idx)
					idx += 1
		_update_changes_bar(node, ctx)

	func _make_header() -> PanelContainer:
		var cell := PanelContainer.new()
		cell.theme_type_variation = &"OpenUITableHeader"
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var box := HBoxContainer.new()
		box.name = "Box"
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_child(box)
		var title := Label.new()
		title.name = "Title"
		title.theme_type_variation = &"OpenUIBold"
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(title)
		var icon := Label.new()
		icon.name = "Icon"
		icon.theme_type_variation = &"OpenUIIcon"
		OpenUIIcons.use_icon_font(icon)
		box.add_child(icon)
		return cell

	func _configure_header(cell: PanelContainer, col: Dictionary, kind: String) -> void:
		var target_w := _col_width(col)
		if cell.custom_minimum_size.x != target_w:
			cell.custom_minimum_size.x = target_w
		var title := cell.get_node("Box/Title") as Label
		var htext := OpenUIValues.display(col.get("header", col.get("key", "")))
		if title.text != htext:
			title.text = htext
		var icon := cell.get_node("Box/Icon") as Label
		var glyph := OpenUIIcons.glyph(_header_icon_name(kind), "")
		if icon.text != glyph:
			icon.text = glyph
		icon.visible = glyph != ""

	func _make_editor(table_node: Control, kind: String, ctx: OpenUIRenderContext) -> Control:
		var editor: Control
		match kind:
			"select":
				var ob := OptionButton.new()
				ob.fit_to_longest_item = false
				ob.item_selected.connect(func(i: int) -> void: _commit_editor(table_node, ob, ob.get_item_metadata(i), ctx))
				editor = ob
			"number":
				var le := LineEdit.new()
				le.alignment = HORIZONTAL_ALIGNMENT_RIGHT
				le.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
				le.text_changed.connect(func(t: String) -> void:
					var s := t.strip_edges()
					var num_val: Variant = t
					if s.is_valid_float():
						var parsed := s.to_float()
						if is_finite(parsed):
							num_val = parsed
					_commit_editor(table_node, le, num_val, ctx))
				editor = le
			"date-single":
				var box := HBoxContainer.new()
				box.add_theme_constant_override("separation", 2)
				var le := LineEdit.new()
				le.name = "Date"
				le.placeholder_text = "YYYY-MM-DD"
				le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				box.add_child(le)
				var pick := Button.new()
				pick.name = "Pick"
				pick.text = OpenUIIcons.glyph("calendar", "📅")
				pick.tooltip_text = "Pick a date"
				pick.theme_type_variation = &"OpenUIButtonSecondary"
				box.add_child(pick)
				le.text_changed.connect(func(t: String) -> void:
					var stripped := t.strip_edges()
					if stripped == "":
						le.tooltip_text = ""
						_commit_editor(table_node, box, "", ctx)
					else:
						var parsed := _parse_date(stripped)
						if parsed != "":
							le.tooltip_text = ""
							_commit_editor(table_node, box, parsed, ctx)
						else:
							le.tooltip_text = "Use YYYY-MM-DD")
				le.focus_exited.connect(func() -> void:
					var stripped := le.text.strip_edges()
					if stripped == "":
						le.tooltip_text = ""
					else:
						var parsed := _parse_date(stripped)
						if parsed != "":
							le.tooltip_text = ""
							if le.text != parsed:
								le.text = parsed
						else:
							le.tooltip_text = ""
							le.text = _parse_date(_current_cell_value(table_node, box, ctx)))
				pick.pressed.connect(func() -> void:
					for child in pick.get_children():
						if child is OpenUICalendarPopup:
							pick.remove_child(child)
							child.queue_free()
					var seed_date := _parse_date(le.text)
					if seed_date == "":
						seed_date = _parse_date(_current_cell_value(table_node, box, ctx))
					OpenUICalendarPopup.open(pick, seed_date, func(date: String) -> void:
						le.tooltip_text = ""
						le.text = date
						_commit_editor(table_node, box, date, ctx)))
				editor = box
			"url":
				var box := HBoxContainer.new()
				box.add_theme_constant_override("separation", 2)
				var le := LineEdit.new()
				le.name = "Url"
				le.placeholder_text = "https://"
				le.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
				le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				box.add_child(le)
				var open_btn := Button.new()
				open_btn.name = "OpenLink"
				open_btn.text = OpenUIIcons.glyph("external-link", "↗")
				open_btn.tooltip_text = "Open link"
				open_btn.theme_type_variation = &"OpenUIButtonSecondary"
				open_btn.disabled = true
				box.add_child(open_btn)
				var warn := Label.new()
				warn.name = "Warning"
				warn.text = OpenUIIcons.glyph("info", "!")
				warn.theme_type_variation = &"OpenUIError"
				warn.tooltip_text = "This might not be a valid URL"
				warn.mouse_filter = Control.MOUSE_FILTER_PASS
				warn.visible = false
				OpenUIIcons.use_icon_font(warn)
				box.add_child(warn)
				le.text_changed.connect(func(t: String) -> void:
					_sync_url_controls(box, t)
					_commit_editor(table_node, box, t, ctx))
				open_btn.pressed.connect(func() -> void:
					var resolved := _openable_url(le.text)
					if resolved != "":
						ctx.trigger("", {"steps": [{"type": "open_url", "url": resolved}]}, "", false))
				editor = box
			_:
				var le := LineEdit.new()
				le.text_changed.connect(func(t: String) -> void: _commit_editor(table_node, le, t, ctx))
				editor = le
		editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_wire_keyboard(table_node, editor, kind, ctx)
		return editor

	# Spreadsheet keys, after React UI's useEditableCellKeyboard. Cells here are
	# always editable, so Left and Right stay with the caret: Enter saves and
	# moves down, Tab and Shift+Tab move across, Up and Down move between rows,
	# and Escape puts back the value the cell had when it got focus.
	func _wire_keyboard(table_node: Control, editor: Control, kind: String, ctx: OpenUIRenderContext) -> void:
		var target := _focus_control(editor)
		if target == null:
			return
		target.focus_entered.connect(func() -> void:
			editor.set_meta(&"openui_edit_start", _current_cell_value(table_node, editor, ctx)))
		target.gui_input.connect(func(event: InputEvent) -> void:
			var key := event as InputEventKey
			if key == null or not key.pressed:
				return
			if key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
				return
			var step := 0
			match key.keycode:
				KEY_ENTER, KEY_KP_ENTER:
					if target is OptionButton:
						return
					step = _row_step(editor)
				KEY_TAB:
					step = -1 if key.shift_pressed else 1
				KEY_UP:
					step = -_row_step(editor)
				KEY_DOWN:
					step = _row_step(editor)
				KEY_ESCAPE:
					if editor.has_meta(&"openui_edit_start"):
						var start: Variant = editor.get_meta(&"openui_edit_start")
						_set_editor(editor, kind, start, true)
						_commit_editor(table_node, editor, start, ctx)
					target.accept_event()
					return
				_:
					return
			target.accept_event()
			_move_focus(editor, step))

	static func _focus_control(editor: Control) -> Control:
		if editor is LineEdit or editor is OptionButton:
			return editor
		for c in editor.get_children():
			if c is LineEdit:
				return c
		return null

	static func _row_step(editor: Control) -> int:
		var grid := editor.get_parent() as GridContainer
		return grid.columns if grid != null else 0

	static func _move_focus(editor: Control, step: int) -> void:
		var grid := editor.get_parent() as GridContainer
		if grid == null or step == 0:
			return
		var i := editor.get_index() + step
		# The first row of the grid holds the headers.
		if i < grid.columns or i >= grid.get_child_count():
			return
		var next := _focus_control(grid.get_child(i) as Control)
		if next != null:
			next.grab_focus()
			if next is LineEdit:
				(next as LineEdit).select_all()

	func _sync_url_controls(box: Control, raw: String) -> void:
		var open_btn := box.get_node("OpenLink") as Button
		var warn := box.get_node("Warning") as Label
		var trimmed := raw.strip_edges()
		var resolved := _openable_url(trimmed)
		var valid := resolved != ""
		open_btn.disabled = not valid
		open_btn.tooltip_text = ("Open " + resolved) if valid else "Invalid URL"
		warn.visible = trimmed != "" and not valid

	func _current_cell_value(table_node: Control, editor: Control, ctx: OpenUIRenderContext) -> Variant:
		var meta_val: Variant = editor.get_meta(&"openui_cell_meta", {})
		if not meta_val is Dictionary:
			return ""
		var r: int = int(meta_val.get("r", -1))
		var ci: int = int(meta_val.get("ci", -1))
		var row_key: String = str(meta_val.get("row_key", ""))
		var col_key: String = str(meta_val.get("col_key", ""))
		var st := _state(table_node)
		var edits: Dictionary = st["edits"]
		if edits.has(row_key) and edits[row_key] is Dictionary and (edits[row_key] as Dictionary).has(col_key):
			return (edits[row_key] as Dictionary)[col_key]
		var field_name: String = str(meta_val.get("field", ""))
		var form: String = str(meta_val.get("form", ""))
		var rows_val: Variant = ctx.field_value(field_name, null, null, form)
		if rows_val is Array and r >= 0 and r < (rows_val as Array).size():
			var row_v: Variant = (rows_val as Array)[r]
			if row_v is Dictionary:
				var raw_vals: Variant = (row_v as Dictionary).get("values")
				if raw_vals is Array:
					var vals: Array = raw_vals
					if ci >= 0 and ci < vals.size():
						return vals[ci]
		return ""

	func _commit_editor(table_node: Control, editor: Control, v: Variant, ctx: OpenUIRenderContext) -> void:
		var meta_val: Variant = editor.get_meta(&"openui_cell_meta", {})
		if not meta_val is Dictionary:
			return
		var r: int = int(meta_val.get("r", -1))
		var ci: int = int(meta_val.get("ci", -1))
		var row_key: String = str(meta_val.get("row_key", ""))
		var col_key: String = str(meta_val.get("col_key", ""))
		var field_name: String = str(meta_val.get("field", ""))
		var form: String = str(meta_val.get("form", ""))
		if r < 0 or ci < 0 or row_key == "" or col_key == "" or field_name == "":
			return
		var st := _state(table_node)
		var edits: Dictionary = st["edits"]
		if not edits.has(row_key) or not (edits[row_key] is Dictionary):
			edits[row_key] = {}
		(edits[row_key] as Dictionary)[col_key] = OpenUIValues.deep_copy(v)
		var rows_val: Variant = ctx.field_value(field_name, null, null, form)
		if rows_val is Array:
			var rows_arr: Array = rows_val
			if r < rows_arr.size() and rows_arr[r] is Dictionary:
				var row_dict: Dictionary = rows_arr[r]
				var raw_vals: Variant = row_dict.get("values")
				var values: Array = raw_vals if raw_vals is Array else []
				while values.size() <= ci:
					values.append("")
				values[ci] = v
				row_dict["values"] = values
				ctx.set_field_value(form, field_name, rows_arr)
		_update_changes_bar(table_node, ctx)

	func _changed_cell_count(st: Dictionary) -> int:
		if not bool(st.get("baseline_ready", false)) or bool(st.get("streaming", false)):
			return 0
		var baseline: Dictionary = st["baseline"]
		var edits: Dictionary = st["edits"]
		var row_keys: Array = st["row_keys"]
		var col_keys: Array = st["col_keys"]
		var raw_rows: Array = st["raw_rows"]
		var count := 0
		for r in mini(row_keys.size(), raw_rows.size()):
			var row_key: String = str(row_keys[r])
			var base_row_val: Variant = baseline.get(row_key)
			if not base_row_val is Dictionary:
				continue
			var base_row: Dictionary = base_row_val
			var row_edits_val: Variant = edits.get(row_key)
			var row_edits: Dictionary = row_edits_val if row_edits_val is Dictionary else {}
			var raw_row: Dictionary = raw_rows[r]
			var raw_vals_v: Variant = raw_row.get("values")
			var raw_vals: Array = raw_vals_v if raw_vals_v is Array else []
			for ci in col_keys.size():
				var col_key: String = str(col_keys[ci])
				if not base_row.has(col_key):
					continue
				var cur_val: Variant = row_edits[col_key] if row_edits.has(col_key) else (raw_vals[ci] if ci < raw_vals.size() else "")
				if not _values_equal(cur_val, base_row[col_key]):
					count += 1
		return count

	func _update_changes_bar(table_node: Control, _ctx: OpenUIRenderContext) -> void:
		var bar := table_node.get_node("ChangesBar") as HBoxContainer
		var st := _state(table_node)
		var form: String = str(st.get("form", ""))
		var streaming: bool = bool(st.get("streaming", false))
		var count := _changed_cell_count(st) if form == "" else 0
		bar.visible = form == "" and not streaming and count > 0
		if bar.visible:
			var lbl := bar.get_node("ChangesCount") as Label
			var text := "1 change made" if count == 1 else "%d changes made" % count
			if lbl.text != text:
				lbl.text = text
		(bar.get_node("Reset") as Button).disabled = streaming
		(bar.get_node("Save") as Button).disabled = streaming

	func _reset_changes(table_node: Control, ctx: OpenUIRenderContext) -> void:
		var st := _state(table_node)
		if bool(st.get("streaming", false)) or not bool(st.get("baseline_ready", false)):
			return
		var field_name: String = str(st.get("field_name", "table"))
		var form: String = str(st.get("form", ""))
		var baseline: Dictionary = st["baseline"]
		var edits: Dictionary = st["edits"]
		var row_keys: Array = st["row_keys"]
		var col_keys: Array = st["col_keys"]
		var col_types: Array = st["col_types"]
		var raw_rows: Array = st["raw_rows"]
		edits.clear()
		var grid := table_node.get_node("Frame/Scroll/Grid") as GridContainer
		var editors_by_key := {}
		for child in grid.get_children():
			if child.is_queued_for_deletion():
				continue
			var ck: Variant = child.get_meta(CELL_KEY_META, "")
			if child is Control and ck is String and String(ck).begins_with("e:"):
				editors_by_key[ck] = child
		var restored_rows: Array = []
		for r in mini(row_keys.size(), raw_rows.size()):
			var row_key: String = str(row_keys[r])
			var base_row_val: Variant = baseline.get(row_key)
			var base_row: Dictionary = base_row_val if base_row_val is Dictionary else {}
			var merged_row: Dictionary = OpenUIValues.deep_copy(raw_rows[r])
			var raw_vals_v: Variant = merged_row.get("values")
			var vals: Array = raw_vals_v if raw_vals_v is Array else []
			merged_row["values"] = vals
			for ci in col_keys.size():
				var col_key: String = str(col_keys[ci])
				var raw_val: Variant = vals[ci] if ci < vals.size() else ""
				var target_val: Variant = OpenUIValues.deep_copy(base_row[col_key]) if base_row.has(col_key) else raw_val
				if base_row.has(col_key) and not _values_equal(target_val, raw_val):
					if not edits.has(row_key):
						edits[row_key] = {}
					(edits[row_key] as Dictionary)[col_key] = OpenUIValues.deep_copy(target_val)
					while vals.size() <= ci:
						vals.append("")
					vals[ci] = target_val
				var ekey := "e:%s:%s" % [row_key, col_key]
				var editor: Control = editors_by_key.get(ekey) as Control
				if editor != null and ci < col_types.size():
					_set_editor(editor, str(col_types[ci]), target_val, true)
			restored_rows.append(merged_row)
		ctx.set_field_value(form, field_name, restored_rows)
		_update_changes_bar(table_node, ctx)

	func _save_changes(table_node: Control, ctx: OpenUIRenderContext) -> void:
		var st := _state(table_node)
		if bool(st.get("streaming", false)) or not bool(st.get("baseline_ready", false)):
			return
		var field_name: String = str(st.get("field_name", "table"))
		var form: String = str(st.get("form", ""))
		var baseline: Dictionary = st["baseline"]
		var edits: Dictionary = st["edits"]
		var row_keys: Array = st["row_keys"]
		var col_keys: Array = st["col_keys"]
		var raw_rows: Array = st["raw_rows"]
		var saved_rows: Array = []
		for r in mini(row_keys.size(), raw_rows.size()):
			var row_key: String = str(row_keys[r])
			var merged_row: Dictionary = OpenUIValues.deep_copy(raw_rows[r])
			var raw_vals_v: Variant = merged_row.get("values")
			var vals: Array = raw_vals_v if raw_vals_v is Array else []
			merged_row["values"] = vals
			var row_edits_val: Variant = edits.get(row_key)
			var row_edits: Dictionary = row_edits_val if row_edits_val is Dictionary else {}
			if not baseline.has(row_key) or not (baseline[row_key] is Dictionary):
				baseline[row_key] = {}
			var base_row: Dictionary = baseline[row_key]
			for ci in col_keys.size():
				var col_key: String = str(col_keys[ci])
				var val: Variant
				if row_edits.has(col_key):
					val = OpenUIValues.deep_copy(row_edits[col_key])
					while vals.size() <= ci:
						vals.append("")
					vals[ci] = val
				else:
					val = vals[ci] if ci < vals.size() else ""
				base_row[col_key] = OpenUIValues.deep_copy(val)
			saved_rows.append(merged_row)
		ctx.set_field_value(form, field_name, saved_rows)
		var action_form := form if form != "" else field_name
		if action_form != form:
			ctx.set_field_value(action_form, field_name, OpenUIValues.deep_copy(saved_rows))
		_update_changes_bar(table_node, ctx)
		ctx.trigger("Save Changes", null, action_form, false)

	func _configure_editor(editor: Control, col: Dictionary, r: int, ci: int, row_key: String, col_key: String, field_name: String, form: String) -> void:
		editor.set_meta(&"openui_cell_meta", {
			"r": r,
			"ci": ci,
			"row_key": row_key,
			"col_key": col_key,
			"field": field_name,
			"form": form,
		})
		var target_w := _col_width(col)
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

	func _set_editor(editor: Control, kind: String, value: Variant, force: bool = false) -> void:
		match kind:
			"select":
				var ob := editor as OptionButton
				if value == null:
					if ob.selected != -1:
						ob.select(-1)
					return
				var wanted := OpenUIValues.display(value)
				var matched := -1
				for i in ob.item_count:
					var meta_v: Variant = ob.get_item_metadata(i)
					if meta_v != null and OpenUIValues.display(meta_v) == wanted:
						matched = i
						break
				if ob.selected != matched:
					ob.select(matched)
			"date-single":
				var le := editor.get_node("Date") as LineEdit
				var text := _parse_date(value)
				if force or not le.has_focus():
					if le.text != text:
						le.text = text
					le.tooltip_text = ""
			"url":
				var le := editor.get_node("Url") as LineEdit
				var text := OpenUIValues.display(value)
				if force or not le.has_focus():
					if le.text != text:
						le.text = text
				_sync_url_controls(editor, le.text)
			_:
				var le := editor as LineEdit
				var text := OpenUIValues.display(value)
				if (force or not le.has_focus()) and le.text != text:
					le.text = text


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
							# Same conversion as React UI's toChartNumber: skip a point until
							# both x and y arrive, and a bad z only drops the size.
							var x: Variant = OpenUIChart._chart_number(pp.get("x"))
							var y: Variant = OpenUIChart._chart_number(pp.get("y"))
							if x == null or y == null:
								continue
							var z: Variant = OpenUIChart._chart_number(pp.get("z"))
							pts.append(Vector3(x, y, z if z != null else 0.0))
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
		return OpenUIChart._chart_number(value)
