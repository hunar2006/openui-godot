class_name OpenUIFormComponents
extends RefCounted
## Builders for forms, inputs and buttons. Every input registers itself with
## the enclosing Form so values are collected, validated against its rules
## and sent with the action. Inputs with a $binding read and write state.

const FIELD_META := &"openui_field"
const SIZES := {"extra-small": 24, "small": 30, "medium": 36, "large": 44}
const FONT_SIZES := {"extra-small": 12, "small": 13, "medium": 15, "large": 17}


## Registers a field and returns the value to show. The starting value is a
## literal [code]value[/code] prop, else [param default]. It is only stored
## once the stream has ended, so half received names and defaults never reach
## the form, and it follows the program until the user edits the field.
static func init_field(node: Control, props: Dictionary, ctx: OpenUIRenderContext, default: Variant = null) -> Variant:
	var field_name := OpenUIComponentBuilder.str_prop(props, "name")
	var binding: Variant = props.get("value")
	var form := ctx.current_form()
	ctx.register_field(field_name, props.get("rules"), binding, default)
	var v: Variant
	if ctx.is_binding(binding):
		v = ctx.field_value(field_name, binding)
		if v == null:
			# Like React, null state shows the default and stays null until the
			# user edits. The form keeps what is shown, so it can be sent.
			v = default
			if field_name != "" and not ctx.streaming:
				_store_initial(ctx.forms[form], field_name, default)
	else:
		v = default if binding == null else binding
		if field_name != "":
			v = _follow_initial(ctx.forms[form], field_name, v, ctx.streaming)
	node.set_meta(FIELD_META, {"form": form, "name": field_name, "binding": binding, "value": v})
	return v


## The user's value when there is one, else [param initial]. "seeds" keeps the
## starting values that were stored, to tell them apart from user input.
static func _follow_initial(form: Dictionary, field_name: String, initial: Variant, streaming: bool) -> Variant:
	var values: Dictionary = form["values"]
	if not form.has("seeds"):
		form["seeds"] = {}
	var seeds: Dictionary = form["seeds"]
	if values.has(field_name):
		var cur: Variant = values[field_name]
		var untouched: bool = seeds.has(field_name) and typeof(cur) == typeof(seeds[field_name]) and cur == seeds[field_name]
		if not untouched:
			return cur
	if not streaming:
		_store_initial(form, field_name, initial)
	return initial


static func _store_initial(form: Dictionary, field_name: String, initial: Variant) -> void:
	if not form.has("seeds"):
		form["seeds"] = {}
	if initial == null:
		form["values"].erase(field_name)
		form["seeds"].erase(field_name)
	else:
		form["values"][field_name] = OpenUIValues.deep_copy(initial)
		form["seeds"][field_name] = OpenUIValues.deep_copy(initial)


## Writes a user edit for the field registered on [param node]. Text fields
## pass [param validate] = false and call [method check] on blur instead.
static func commit(node: Control, ctx: OpenUIRenderContext, value: Variant, validate: bool = true) -> void:
	var f: Dictionary = node.get_meta(FIELD_META, {})
	if f.is_empty() or f["name"] == "":
		return
	f["value"] = value
	if ctx.forms.has(f["form"]) and ctx.forms[f["form"]].has("seeds"):
		ctx.forms[f["form"]]["seeds"].erase(f["name"])
	ctx.set_field_value(f["form"], f["name"], value, f["binding"])
	if validate:
		check(node, ctx)


## Runs the rules of one field inside a Form and shows or clears its error.
static func check(node: Control, ctx: OpenUIRenderContext) -> void:
	var f: Dictionary = node.get_meta(FIELD_META, {})
	if ctx.streaming or f.is_empty() or f["form"] == "" or not ctx.forms.has(f["form"]):
		return
	var form: Dictionary = ctx.forms[f["form"]]
	var field: Dictionary = form["fields"].get(f["name"], {})
	if field.is_empty() or (field["rules"] as Array).is_empty():
		return
	var err := OpenUIFieldRules.validate(ctx.field_value(f["name"], f["binding"], form["values"].get(f["name"]), f["form"]), field["rules"])
	if err == form["errors"].get(f["name"], ""):
		return
	if err == "":
		form["errors"].erase(f["name"])
	else:
		form["errors"][f["name"]] = err
	if is_instance_valid(ctx.renderer):
		ctx.renderer.call("queue_render")


## Hides the error of a text field when the user returns to it.
static func clear_error(node: Control, ctx: OpenUIRenderContext) -> void:
	var f: Dictionary = node.get_meta(FIELD_META, {})
	if f.is_empty() or not ctx.forms.has(f["form"]):
		return
	if ctx.forms[f["form"]]["errors"].erase(f["name"]) and is_instance_valid(ctx.renderer):
		ctx.renderer.call("queue_render")


## True while the user works in a text box or slider, so a render must not
## replace its value. A locked one can have focus but still follows the stream.
static func is_busy(node: Control) -> bool:
	return node.has_focus() and node.get("editable") == true


## Elements' props of a list prop, skipping anything still streaming in.
static func items_of(props: Dictionary, key: String) -> Array:
	var out: Array = []
	for it in OpenUIComponentBuilder.array_prop(props, key):
		if OpenUIValues.is_element(it):
			out.append(it["props"])
		elif it is Dictionary:
			out.append(it)
	return out


## Items of a Select, Chips or OptionCards. One without a value can't be picked.
static func choices_of(props: Dictionary) -> Array:
	return items_of(props, "items").filter(func(it: Dictionary) -> bool: return OpenUIValues.display(it.get("value")) != "")


static func needs_rebuild(node: Node, items: Array) -> bool:
	var sig := JSON.stringify(items)
	if node.get_meta(&"openui_sig", "") == sig:
		return false
	node.set_meta(&"openui_sig", sig)
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()
	return true


static func values_list(v: Variant) -> Array:
	if v is Array:
		return v
	if v == null or (v is String and v == ""):
		return []
	return [v]


class FormBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", ctx.gap("l"))
		var fields := VBoxContainer.new()
		fields.name = "Fields"
		fields.add_theme_constant_override("separation", ctx.gap("m"))
		box.add_child(fields)
		var buttons := VBoxContainer.new()
		buttons.name = "Buttons"
		box.add_child(buttons)
		return box

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		ctx.push_form(str_prop(props, "name", "form"))
		ctx.sync_children(node.get_node("Fields"), props.get("fields"))
		ctx.sync_child(node.get_node("Buttons"), props.get("buttons"))
		ctx.pop_form()


class FormControlBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", ctx.gap("xs"))
		var label := OpenUIContentComponents.make_label(&"OpenUIBold")
		label.name = "Label"
		box.add_child(label)
		var slot := VBoxContainer.new()
		slot.name = "Input"
		box.add_child(slot)
		var hint := OpenUIContentComponents.make_label(&"OpenUISmall")
		hint.name = "Hint"
		box.add_child(hint)
		var error := OpenUIContentComponents.make_label(&"OpenUIError")
		error.name = "Error"
		box.add_child(error)
		return box

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var input: Variant = props.get("input")
		ctx.sync_child(node.get_node("Input"), input)
		var rules: Variant = input["props"].get("rules") if OpenUIValues.is_element(input) else null
		var required := OpenUIRenderContext.parse_rules(rules).any(func(rule: Dictionary) -> bool: return rule.type == "required")
		(node.get_node("Label") as Label).text = str_prop(props, "label") + (" *" if required else "")
		var hint := node.get_node("Hint") as Label
		hint.text = str_prop(props, "hint")
		var field_name := str_prop(input["props"], "name") if OpenUIValues.is_element(input) else ""
		var error := node.get_node("Error") as Label
		error.text = ctx.field_error(field_name) if field_name != "" else ""
		error.visible = error.text != ""
		hint.visible = hint.text != "" and not error.visible


class InputBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var le := LineEdit.new()
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.text_changed.connect(func(t: String) -> void:
			OpenUIFormComponents.commit(le, ctx, _number_text(le) if _is_number(le) else t, false))
		le.focus_entered.connect(func() -> void: OpenUIFormComponents.clear_error(le, ctx))
		le.focus_exited.connect(func() -> void:
			if _is_number(le):
				# Drop an unfinished number such as "-", it has no value.
				le.text = OpenUIValues.display(OpenUIFormComponents._current(le, ctx))
			OpenUIFormComponents.check(le, ctx))
		le.text_submitted.connect(func(_t: String) -> void: le.release_focus())
		return le

	static func _is_number(le: LineEdit) -> bool:
		return le.virtual_keyboard_type == LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL

	## Like an HTML number input: drops characters no number has and returns ""
	## until the text is a complete number.
	static func _number_text(le: LineEdit) -> String:
		var clean := _number_chars(le.text)
		if clean != le.text:
			var caret := _number_chars(le.text.left(le.caret_column)).length()
			le.text = clean
			le.caret_column = caret
		return "" if is_nan(OpenUIValues.js_string_to_number(clean)) else clean

	static func _number_chars(text: String) -> String:
		var out := ""
		for ch in text:
			if "0123456789+-.eE".contains(ch):
				out += ch
		return out

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var le := node as LineEdit
		var type := str_prop(props, "type", "text")
		le.placeholder_text = str_prop(props, "placeholder")
		le.secret = type == "password"
		le.virtual_keyboard_type = {"email": LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS, "number": LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL,
			"url": LineEdit.KEYBOARD_TYPE_URL, "password": LineEdit.KEYBOARD_TYPE_PASSWORD}.get(type, LineEdit.KEYBOARD_TYPE_DEFAULT)
		var v: Variant = OpenUIFormComponents.init_field(le, props, ctx)
		var text := "" if v == null else OpenUIValues.display(v)
		if le.text != text and not OpenUIFormComponents.is_busy(le):
			le.text = text
		le.editable = not ctx.streaming


class TextAreaBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var te := TextEdit.new()
		te.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		te.text_changed.connect(func() -> void:
			# The signal can also come, late, from text set by a render.
			if te.text != OpenUIValues.display((te.get_meta(OpenUIFormComponents.FIELD_META, {}) as Dictionary).get("value")):
				OpenUIFormComponents.commit(te, ctx, te.text, false))
		te.focus_entered.connect(func() -> void: OpenUIFormComponents.clear_error(te, ctx))
		te.focus_exited.connect(func() -> void: OpenUIFormComponents.check(te, ctx))
		return te

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var te := node as TextEdit
		te.placeholder_text = str_prop(props, "placeholder")
		te.custom_minimum_size.y = clampf(num_prop(props, "rows", 3.0), 1.0, 20.0) * 24.0 + 12.0
		var v: Variant = OpenUIFormComponents.init_field(te, props, ctx)
		var text := "" if v == null else OpenUIValues.display(v)
		if te.text != text and not OpenUIFormComponents.is_busy(te):
			te.text = text
		te.editable = not ctx.streaming


class SelectBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var ob := OptionButton.new()
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ob.fit_to_longest_item = false
		ob.item_selected.connect(func(i: int) -> void: OpenUIFormComponents.commit(ob, ctx, ob.get_item_metadata(i)))
		return ob

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var ob := node as OptionButton
		ob.disabled = ctx.streaming
		var items := OpenUIFormComponents.choices_of(props)
		var placeholder := str_prop(props, "placeholder")
		if placeholder == "":
			placeholder = "Select…"
		var sig := JSON.stringify(items) + placeholder
		if ob.get_meta(&"openui_sig", "") != sig:
			ob.set_meta(&"openui_sig", sig)
			ob.clear()
			ob.add_item(placeholder)
			ob.set_item_disabled(0, true)
			ob.set_item_metadata(0, null)
			for it in items:
				var label := str_prop(it, "label")
				ob.add_item(label if label != "" else OpenUIValues.display(it.get("value")))
				ob.set_item_metadata(ob.item_count - 1, it.get("value"))
		ob.custom_minimum_size.y = OpenUIFormComponents.SIZES.get(str_prop(props, "size", "medium"), 36)
		var v: Variant = OpenUIFormComponents.init_field(ob, props, ctx)
		var index := 0
		for i in range(1, ob.item_count):
			if v != null and OpenUIValues.display(ob.get_item_metadata(i)) == OpenUIValues.display(v):
				index = i
		if ob.selected != index:
			ob.select(index)


class DatePickerBuilder extends OpenUIComponentBuilder:
	static var _date_pattern := RegEx.create_from_string("^[0-9]{4}-[0-9]{2}-[0-9]{2}$")

	func variant_key(props: Dictionary) -> String:
		return str_prop(props, "mode", "single")

	func create(props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var range_mode := str_prop(props, "mode") == "range"
		for part in (["from", "to"] if range_mode else ["date"]):
			var le := LineEdit.new()
			le.name = part.capitalize()
			le.placeholder_text = ("From " if part == "from" else ("To " if part == "to" else "")) + "YYYY-MM-DD"
			le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(le)
			var pick := Button.new()
			pick.text = OpenUIIcons.glyph("calendar")
			pick.tooltip_text = "Pick a date"
			pick.theme_type_variation = &"OpenUIButtonSecondary"
			row.add_child(pick)
			le.text_changed.connect(func(_t: String) -> void: _commit(row, ctx, range_mode))
			le.focus_exited.connect(func() -> void: _settle(row, ctx, range_mode))
			pick.pressed.connect(func() -> void:
				OpenUICalendarPopup.open(pick, le.text, func(date: String) -> void:
					le.text = date
					_commit(row, ctx, range_mode)
					_settle(row, ctx, range_mode)))
		return row

	func _texts(row: Control, range_mode: bool) -> Array:
		return (["From", "To"] if range_mode else ["Date"]).map(func(part: String) -> String: return (row.get_node(part) as LineEdit).text)

	## Stores real dates only. Half typed text counts as empty, and is not
	## checked against the rules until the user leaves the box.
	func _commit(row: Control, ctx: OpenUIRenderContext, range_mode: bool) -> void:
		var texts := _texts(row, range_mode)
		var dates := texts.map(func(text: String) -> String: return text if _is_date(text) else "")
		var value: Variant = dates[0]
		if range_mode:
			# An empty range is no value, so a required rule catches it.
			value = null if dates == ["", ""] else {"from": dates[0], "to": dates[1]}
		OpenUIFormComponents.commit(row, ctx, value, dates == texts)

	## Puts a reversed range in order and drops text that is not a date, so the
	## boxes show what is stored.
	func _settle(row: Control, ctx: OpenUIRenderContext, range_mode: bool) -> void:
		var texts := _texts(row, range_mode)
		var unfinished := texts.any(func(text: String) -> bool: return text != "" and not _is_date(text))
		if range_mode and not unfinished and texts[1] != "" and texts[0] > texts[1]:
			(row.get_node("From") as LineEdit).text = texts[1]
			(row.get_node("To") as LineEdit).text = texts[0]
			_commit(row, ctx, range_mode)
		if unfinished:
			_show(row, OpenUIFormComponents._current(row, ctx))
			OpenUIFormComponents.check(row, ctx)

	## True for a real calendar day written as YYYY-MM-DD.
	static func _is_date(text: String) -> bool:
		if _date_pattern.search(text) == null:
			return false
		var year := text.substr(0, 4).to_int()
		var month := text.substr(5, 2).to_int()
		var day := text.substr(8, 2).to_int()
		return OpenUICalendarPopup.valid_day(year, month, day)

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		_show(node, OpenUIFormComponents.init_field(node, props, ctx))

	func _show(row: Control, v: Variant) -> void:
		if row.has_node("Date"):
			_set_text(row.get_node("Date") as LineEdit, v)
		else:
			var dates: Dictionary = v if v is Dictionary else {}
			_set_text(row.get_node("From") as LineEdit, dates.get("from"))
			_set_text(row.get_node("To") as LineEdit, dates.get("to"))

	func _set_text(le: LineEdit, v: Variant) -> void:
		var text := OpenUIValues.display(v)
		if text.substr(10, 1) == "T" and _is_date(text.left(10)):
			text = text.left(10)
		if le.text != text and not le.has_focus():
			le.text = text


class SliderBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var head := HBoxContainer.new()
		head.name = "Head"
		var label := OpenUIContentComponents.make_label(&"OpenUIMuted")
		label.name = "Label"
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(label)
		var readout := OpenUIContentComponents.make_label(&"OpenUIBold", false)
		readout.name = "Value"
		head.add_child(readout)
		box.add_child(head)
		_add_slider(box, ctx)
		return box

	func _add_slider(box: Control, ctx: OpenUIRenderContext) -> void:
		var s := HSlider.new()
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.value_changed.connect(func(_v: float) -> void: _commit(box, ctx))
		box.add_child(s)

	func _sliders(box: Control) -> Array[HSlider]:
		var out: Array[HSlider] = []
		for c in box.get_children():
			if c is HSlider:
				out.append(c)
		return out

	func _commit(box: Control, ctx: OpenUIRenderContext) -> void:
		if box.get_meta(&"openui_updating", false):
			return
		var vals: Array = _sliders(box).map(func(s: HSlider) -> float: return s.value)
		if vals.size() == 2 and vals[0] > vals[1]:
			vals = [vals[1], vals[0]]
		_readout(box, vals)
		OpenUIFormComponents.commit(box, ctx, vals)

	func _readout(box: Control, vals: Array) -> void:
		(box.get_node("Head/Value") as Label).text = " – ".join(vals.map(func(v: Variant) -> String: return OpenUIValues.format_number(float(v))))

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var lo := num_prop(props, "min", 0.0)
		var hi := maxf(num_prop(props, "max", 100.0), lo)
		var discrete := str_prop(props, "variant", "continuous") == "discrete"
		var step := num_prop(props, "step", 1.0 if discrete else (hi - lo) / 100.0)
		(node.get_node("Head/Label") as Label).text = str_prop(props, "label", str_prop(props, "name"))
		var default := OpenUIFormComponents.values_list(props.get("defaultValue"))
		if default.is_empty():
			default = [lo]
		if OpenUIValues.is_number(props.get("value")):
			props = props.duplicate()
			props["value"] = [props["value"]]
		var v: Variant = OpenUIFormComponents.init_field(node, props, ctx, default)
		var vals := OpenUIFormComponents.values_list(v)
		if vals.is_empty():
			vals = default
		node.set_meta(&"openui_updating", true)
		# The value decides between one handle and a range, bound or not.
		var sliders := _sliders(node)
		if vals.size() >= 2 and sliders.size() < 2:
			_add_slider(node, ctx)
		elif vals.size() < 2 and sliders.size() > 1:
			node.remove_child(sliders[1])
			sliders[1].queue_free()
		sliders = _sliders(node)
		for i in sliders.size():
			var s := sliders[i]
			s.min_value = lo
			s.max_value = hi
			s.step = maxf(step, 0.0001)
			s.tick_count = int((hi - lo) / step) + 1 if discrete and (hi - lo) / step <= 20 else 0
			s.ticks_on_borders = discrete
			if i < vals.size() and OpenUIValues.is_number(vals[i]) and not OpenUIFormComponents.is_busy(s):
				s.set_value_no_signal(float(vals[i]))
			s.editable = not ctx.streaming
		node.set_meta(&"openui_updating", false)
		# The stored value, which can lie outside the track or between steps.
		_readout(node, vals.filter(func(x: Variant) -> bool: return OpenUIValues.is_number(x)))


## CheckBoxGroup and SwitchGroup: value is {item_name: bool}.
class ToggleGroupBuilder extends OpenUIComponentBuilder:
	var switches := false

	func _init(p_switches := false) -> void:
		switches = p_switches

	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var panel := PanelContainer.new()
		var box := VBoxContainer.new()
		box.name = "Items"
		box.add_theme_constant_override("separation", ctx.gap("s"))
		panel.add_child(box)
		return panel

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		node.theme_type_variation = OpenUILayoutComponents.CardBuilder.VARIANTS.get(str_prop(props, "variant", "clear"), &"OpenUICardClear")
		var items := OpenUIFormComponents.items_of(props, "items")
		var defaults := {}
		for it in items:
			if it.get("name") != null:
				defaults[str(it["name"])] = it.get("defaultChecked") == true
		node.set_meta(&"openui_defaults", defaults)
		var literal: Variant = props.get("value")
		if literal is Dictionary and not ctx.is_binding(literal):
			props = props.duplicate()
			props["value"] = _with_defaults(node, literal)
		var v: Variant = OpenUIFormComponents.init_field(node, props, ctx, defaults)
		var state := _with_defaults(node, v)
		# Extend local edits with late items. Bound maps use their defaults on
		# read instead: rendering the field must not emit a state change.
		if not ctx.streaming and not ctx.is_binding(literal) and v is Dictionary and v != state:
			ctx.set_field_value(ctx.current_form(), str_prop(props, "name"), state, props.get("value"))
		var box := node.get_node("Items")
		if OpenUIFormComponents.needs_rebuild(box, items):
			for it in items:
				var key := OpenUIValues.display(it.get("name"))
				var row := VBoxContainer.new()
				row.add_theme_constant_override("separation", 0)
				var toggle: BaseButton = CheckButton.new() if switches else CheckBox.new()
				toggle.name = "Toggle"
				toggle.text = OpenUIValues.display(it.get("label", key))
				toggle.set_meta(&"key", key)
				toggle.toggled.connect(func(on: bool) -> void:
					var next := _with_defaults(node, OpenUIFormComponents._current(node, ctx))
					next[key] = on
					OpenUIFormComponents.commit(node, ctx, next))
				row.add_child(toggle)
				if it.get("description") != null and str(it["description"]) != "":
					var desc := OpenUIContentComponents.make_label(&"OpenUISmall")
					desc.text = str(it["description"])
					row.add_child(desc)
				box.add_child(row)
		for row in box.get_children():
			var t := row.get_node("Toggle") as BaseButton
			t.set_pressed_no_signal(OpenUIValues.truthy(state.get(t.get_meta(&"key"))))
			t.disabled = ctx.streaming

	func _with_defaults(node: Control, value: Variant) -> Dictionary:
		var out: Dictionary = (node.get_meta(&"openui_defaults", {}) as Dictionary).duplicate()
		if value is Dictionary:
			out.merge(value, true)
		return out


## The stored value, or the one on screen when nothing is stored yet.
static func _current(node: Control, ctx: OpenUIRenderContext) -> Variant:
	var f: Dictionary = node.get_meta(FIELD_META, {})
	return ctx.field_value(f.get("name", ""), f.get("binding"), f.get("value"), f.get("form", ""))


class RadioGroupBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", ctx.gap("s"))
		return box

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var items := OpenUIFormComponents.items_of(props, "items")
		var v: Variant = OpenUIFormComponents.init_field(node, props, ctx, props.get("defaultValue"))
		if OpenUIFormComponents.needs_rebuild(node, items):
			var group := ButtonGroup.new()
			for it in items:
				var row := VBoxContainer.new()
				row.add_theme_constant_override("separation", 0)
				var radio := CheckBox.new()
				radio.name = "Toggle"
				radio.button_group = group
				radio.text = OpenUIValues.display(it.get("label", it.get("value")))
				var value: Variant = it.get("value")
				radio.set_meta(&"value", value)
				radio.toggled.connect(func(on: bool) -> void:
					if on:
						OpenUIFormComponents.commit(node, ctx, value))
				row.add_child(radio)
				if it.get("description") != null and str(it["description"]) != "":
					var desc := OpenUIContentComponents.make_label(&"OpenUISmall")
					desc.text = str(it["description"])
					row.add_child(desc)
				node.add_child(row)
		for row in node.get_children():
			var r := row.get_node("Toggle") as CheckBox
			r.set_pressed_no_signal(v != null and OpenUIValues.display(OpenUIComponentBuilder.meta(r, &"value")) == OpenUIValues.display(v))
			r.disabled = ctx.streaming


## Chips and OptionCards: single or multiple choice from toggle buttons.
class ChoiceBuilder extends OpenUIComponentBuilder:
	var cards := false

	func _init(p_cards := false) -> void:
		cards = p_cards

	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		if cards:
			var grid := OpenUIFormComponents.OptionCardGrid.new()
			grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.gap = ctx.gap("m")
			return grid
		var flow := HFlowContainer.new()
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.add_theme_constant_override("h_separation", ctx.gap("s"))
		flow.add_theme_constant_override("v_separation", ctx.gap("s"))
		return flow

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var multiple := str_prop(props, "type", "single" if cards else "multiple") == "multiple"
		var items := OpenUIFormComponents.choices_of(props)
		# One value for a single choice and a list for a multiple one.
		var default: Variant = props.get("defaultValue")
		if default != null:
			var list := OpenUIFormComponents.values_list(default)
			default = list if multiple else (null if list.is_empty() else list[0])
		var v: Variant = OpenUIFormComponents.init_field(node, props, ctx, default)
		node.set_meta(&"multiple", multiple)
		if OpenUIFormComponents.needs_rebuild(node, items):
			for it in items:
				node.add_child(_make(it, node, ctx))
		var selected := OpenUIFormComponents.values_list(v).map(func(x: Variant) -> String: return str(x))
		for b in node.get_children():
			(b as Button).set_pressed_no_signal(str(b.get_meta(&"value")) in selected)
			(b as Button).disabled = ctx.streaming or b.get_meta(&"locked")

	func _make(it: Dictionary, group: Control, ctx: OpenUIRenderContext) -> Button:
		var b := Button.new()
		b.toggle_mode = true
		b.set_meta(&"locked", it.get("disabled") == true)
		var value: Variant = it.get("value")
		b.set_meta(&"value", value)
		if cards:
			_fill_card(b, it, value)
		else:
			b.theme_type_variation = &"OpenUIChip"
			var icon_text := OpenUIIcons.glyph(it.get("icon")) + "  " if it.get("icon") != null else ""
			b.text = icon_text + OpenUIValues.display(it.get("label", value))
		b.toggled.connect(func(on: bool) -> void:
			var cur := OpenUIFormComponents.values_list(OpenUIFormComponents._current(group, ctx)).duplicate()
			if group.get_meta(&"multiple", false):
				if on and not cur.has(value):
					cur.append(value)
				elif not on:
					cur.erase(value)
				OpenUIFormComponents.commit(group, ctx, cur)
			else:
				OpenUIFormComponents.commit(group, ctx, value if on else null)
				for other in group.get_children():
					if other != b:
						(other as Button).set_pressed_no_signal(false))
		return b


	# Like React UI's option card: icon or image on top, then a bold title and a
	# muted subtitle, both inline markdown, all aligned to the start.
	func _fill_card(b: Button, it: Dictionary, value: Variant) -> void:
		b.theme_type_variation = &"OpenUIOptionCard"
		if it.get("disabled") == true:
			b.modulate.a = 0.5
		var margin := MarginContainer.new()
		margin.name = "Content"
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 10)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 12)
		margin.add_child(col)
		var top: Variant = it.get("topContent")
		if OpenUIValues.is_element(top) and top["typeName"] == "Image":
			var img := OpenUIRemoteImage.new()
			img.custom_minimum_size = Vector2(72, 72)
			img.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			img.url = OpenUIValues.display(top["props"].get("src"))
			img.alt = OpenUIValues.display(top["props"].get("alt"))
			col.add_child(img)
		elif OpenUIValues.is_element(top):
			var badge := PanelContainer.new()
			badge.theme_type_variation = &"OpenUICardSunk"
			badge.custom_minimum_size = Vector2(32, 32)
			badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			badge.add_theme_stylebox_override("panel", _badge_box(b))
			var icon := OpenUIContentComponents.make_label(&"OpenUIIcon", false)
			icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			icon.text = OpenUIIcons.glyph(top)
			badge.add_child(icon)
			col.add_child(badge)
		var text := VBoxContainer.new()
		text.add_theme_constant_override("separation", 2)
		col.add_child(text)
		var title := OpenUIContentComponents.make_rich_text(&"OpenUIText")
		title.selection_enabled = false
		title.text = "[b]" + OpenUIMarkdown.inline(OpenUIValues.display(it.get("title", value))) + "[/b]"
		text.add_child(title)
		if it.get("subtitle") != null and OpenUIValues.display(it["subtitle"]) != "":
			var sub := OpenUIContentComponents.make_rich_text(&"OpenUITextSmall")
			sub.selection_enabled = false
			sub.set_meta(&"openui_muted", true)
			sub.text = OpenUIMarkdown.inline(OpenUIValues.display(it["subtitle"]))
			text.add_child(sub)
		_ignore_mouse(margin)
		b.add_child(margin)
		b.theme_changed.connect(func() -> void: _tint(b))
		_tint(b)

	static func _ignore_mouse(n: Node) -> void:
		if n is Control:
			(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		for c in n.get_children():
			_ignore_mouse(c)

	static func _badge_box(b: Control) -> StyleBoxFlat:
		var box := StyleBoxFlat.new()
		box.bg_color = b.get_theme_color("font_color", &"OpenUIMuted") * Color(1, 1, 1, 0.12)
		box.set_corner_radius_all(6)
		return box

	static func _tint(b: Control) -> void:
		var muted := b.get_theme_color("font_color", &"OpenUIMuted")
		for rt in b.find_children("*", "RichTextLabel", true, false):
			if rt.get_meta(&"openui_muted", false):
				(rt as RichTextLabel).add_theme_color_override("default_color", muted)


## Lays option cards out like React UI: rows of up to three that avoid a lone
## last card, two columns under 768 px, one under 480. Every card in a row
## gets the same width and the height of its tallest neighbor.
class OptionCardGrid extends Container:
	var gap := 12
	var _height := 0.0

	func _notification(what: int) -> void:
		if what == NOTIFICATION_SORT_CHILDREN:
			_layout()

	func _get_minimum_size() -> Vector2:
		return Vector2(0, _height)

	static func row_sizes(n: int, width: float) -> Array[int]:
		var out: Array[int] = []
		if n <= 0:
			return out
		if width < 480.0:
			for i in n:
				out.append(1)
			return out
		if width < 768.0:
			for i in n / 2:
				out.append(2)
			if n % 2 == 1:
				out.append(1)
			return out
		if n == 1:
			out.append(1)
		elif n % 3 == 0:
			for i in n / 3:
				out.append(3)
		elif n % 3 == 2:
			for i in n / 3:
				out.append(3)
			out.insert(ceili(out.size() / 2.0), 2)
		else:
			for i in (n - 4) / 3:
				out.append(3)
			out.append_array([2, 2])
		return out

	func _layout() -> void:
		var cards: Array[Control] = []
		for c in get_children():
			if c is Control and (c as Control).visible:
				cards.append(c)
		var width := size.x
		var y := 0.0
		var index := 0
		for count in row_sizes(cards.size(), width):
			var w := (width - gap * (count - 1)) / count
			var row := cards.slice(index, index + count)
			index += count
			var h := 0.0
			for card in row:
				var content := card.get_node_or_null("Content") as Control
				if content != null:
					content.size = Vector2(w, content.size.y)
					h = maxf(h, content.get_combined_minimum_size().y)
				h = maxf(h, card.get_combined_minimum_size().y)
			var x := 0.0
			for card in row:
				fit_child_in_rect(card, Rect2(x, y, w, h))
				var content := card.get_node_or_null("Content") as Control
				if content != null:
					content.position = Vector2.ZERO
					content.size = Vector2(w, h)
				x += w + gap
			y += h + gap
		var total := maxf(y - gap, 0.0)
		if not is_equal_approx(total, _height):
			_height = total
			update_minimum_size()


class ButtonBuilder extends OpenUIComponentBuilder:
	const VARIANTS := {"primary": &"OpenUIButtonPrimary", "secondary": &"OpenUIButtonSecondary",
		"tertiary": &"OpenUIButtonTertiary", "ghost": &"OpenUIButtonTertiary"}

	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var b := Button.new()
		OpenUIContentComponents.set_compact(b)
		b.pressed.connect(func() -> void: _press(b, ctx))
		return b

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var b := node as Button
		var variant := str_prop(props, "variant", "primary")
		b.text = str_prop(props, "label")
		b.theme_type_variation = &"OpenUIButtonDestructive" if str_prop(props, "type") == "destructive" else VARIANTS.get(variant, &"OpenUIButtonPrimary")
		var size := str_prop(props, "size", "medium")
		b.custom_minimum_size.y = OpenUIFormComponents.SIZES.get(size, 36)
		b.add_theme_font_size_override("font_size", OpenUIFormComponents.FONT_SIZES.get(size, 15))
		b.disabled = ctx.streaming
		b.set_meta(&"openui_action", props.get("action"))
		b.set_meta(&"openui_form", ctx.current_form())
		b.set_meta(&"openui_primary", variant == "primary")
		b.set_meta(&"openui_label", b.text)

	## Same rule as the React library: primary buttons in a form validate it
	## before sending to the assistant, running a mutation or a custom action.
	static func _press(b: Button, ctx: OpenUIRenderContext) -> void:
		var action: Variant = OpenUIComponentBuilder.meta(b, &"openui_action")
		var form: String = b.get_meta(&"openui_form", "")
		var validate := false
		if form != "" and b.get_meta(&"openui_primary", true):
			validate = true
			if action is Dictionary and action.get("steps") is Array:
				validate = (action["steps"] as Array).any(func(s: Variant) -> bool:
					return s is Dictionary and (s.get("type") in ["continue_conversation", "custom_action"] or (s.get("type") == "run" and s.get("refType") == "mutation")))
		ctx.trigger(str(b.get_meta(&"openui_label", b.text)), action, form, validate)


class ButtonsBuilder extends OpenUIComponentBuilder:
	func variant_key(props: Dictionary) -> String:
		return str_prop(props, "direction", "row")

	func create(props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var box: Container
		if str_prop(props, "direction", "row") == "column":
			box = VBoxContainer.new()
			box.add_theme_constant_override("separation", ctx.gap("s"))
		else:
			box = HFlowContainer.new()
			box.add_theme_constant_override("h_separation", ctx.gap("s"))
			box.add_theme_constant_override("v_separation", ctx.gap("s"))
		return box

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		ctx.sync_children(node, props.get("buttons"))
		if node is VBoxContainer:
			for c in node.get_children():
				(c as Control).size_flags_horizontal = Control.SIZE_FILL


class IconButtonBuilder extends ButtonBuilder:
	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		super.update(node, {"label": props.get("name"), "action": props.get("action"),
			"variant": props.get("variant", "secondary"), "size": props.get("size")}, ctx)
		var b := node as Button
		b.set_meta(&"openui_label", b.text)
		b.tooltip_text = b.text
		b.text = OpenUIIcons.glyph(props.get("icon"))
		b.custom_minimum_size.x = b.custom_minimum_size.y
		# Like React, the click sends the form values but never validates.
		b.set_meta(&"openui_primary", false)
		_round(b, str_prop(props, "shape") == "circle")

	func _round(b: Button, circle: bool) -> void:
		if circle:
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			b.remove_theme_stylebox_override(state)
			var base := b.get_theme_stylebox(state) as StyleBoxFlat
			if circle and base != null:
				var box := base.duplicate() as StyleBoxFlat
				box.set_corner_radius_all(int(b.custom_minimum_size.y / 2.0))
				box.content_margin_left = 0.0
				box.content_margin_right = 0.0
				b.add_theme_stylebox_override(state, box)
