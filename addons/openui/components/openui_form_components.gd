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
	ctx.register_field(field_name, props.get("rules"), binding)
	var v: Variant
	if ctx.is_binding(binding):
		v = ctx.field_value(field_name, binding)
		if v == null and default != null:
			v = default
			if not ctx.streaming:
				ctx.set_field_value(form, field_name, OpenUIValues.deep_copy(default), binding)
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
	if streaming:
		return initial
	if initial == null:
		values.erase(field_name)
		seeds.erase(field_name)
	else:
		values[field_name] = OpenUIValues.deep_copy(initial)
		seeds[field_name] = OpenUIValues.deep_copy(initial)
	return initial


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
	var err := OpenUIFieldRules.validate(ctx.field_value(f["name"], f["binding"], null, f["form"]), field["rules"])
	if err == form["errors"].get(f["name"], ""):
		return
	if err == "":
		form["errors"].erase(f["name"])
	else:
		form["errors"][f["name"]] = err
	if is_instance_valid(ctx.renderer):
		ctx.renderer.call("queue_render")


## Elements' props of a list prop, skipping anything still streaming in.
static func items_of(props: Dictionary, key: String) -> Array:
	var out: Array = []
	for it in OpenUIComponentBuilder.array_prop(props, key):
		if OpenUIValues.is_element(it):
			out.append(it["props"])
		elif it is Dictionary:
			out.append(it)
	return out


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
		le.text_changed.connect(func(t: String) -> void: OpenUIFormComponents.commit(le, ctx, t, false))
		le.focus_exited.connect(func() -> void: OpenUIFormComponents.check(le, ctx))
		le.text_submitted.connect(func(_t: String) -> void: le.release_focus())
		return le

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var le := node as LineEdit
		var type := str_prop(props, "type", "text")
		le.placeholder_text = str_prop(props, "placeholder")
		le.secret = type == "password"
		le.virtual_keyboard_type = {"email": LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS, "number": LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL,
			"url": LineEdit.KEYBOARD_TYPE_URL, "password": LineEdit.KEYBOARD_TYPE_PASSWORD}.get(type, LineEdit.KEYBOARD_TYPE_DEFAULT)
		var v: Variant = OpenUIFormComponents.init_field(le, props, ctx)
		var text := "" if v == null else OpenUIValues.display(v)
		if le.text != text and not le.has_focus():
			le.text = text


class TextAreaBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var te := TextEdit.new()
		te.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		te.text_changed.connect(func() -> void: OpenUIFormComponents.commit(te, ctx, te.text, false))
		te.focus_exited.connect(func() -> void: OpenUIFormComponents.check(te, ctx))
		return te

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var te := node as TextEdit
		te.placeholder_text = str_prop(props, "placeholder")
		te.custom_minimum_size.y = clampf(num_prop(props, "rows", 3.0), 1.0, 20.0) * 24.0 + 12.0
		var v: Variant = OpenUIFormComponents.init_field(te, props, ctx)
		var text := "" if v == null else OpenUIValues.display(v)
		if te.text != text and not te.has_focus():
			te.text = text


class SelectBuilder extends OpenUIComponentBuilder:
	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var ob := OptionButton.new()
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ob.fit_to_longest_item = false
		ob.item_selected.connect(func(i: int) -> void: OpenUIFormComponents.commit(ob, ctx, ob.get_item_metadata(i)))
		return ob

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var ob := node as OptionButton
		var items := OpenUIFormComponents.items_of(props, "items")
		var placeholder := str_prop(props, "placeholder", "Select…")
		var sig := JSON.stringify(items) + placeholder
		if ob.get_meta(&"openui_sig", "") != sig:
			ob.set_meta(&"openui_sig", sig)
			ob.clear()
			ob.add_item(placeholder)
			ob.set_item_disabled(0, true)
			ob.set_item_metadata(0, null)
			for it in items:
				ob.add_item(OpenUIValues.display(it.get("label", it.get("value"))))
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
			pick.pressed.connect(func() -> void:
				OpenUICalendarPopup.open(pick, le.text, func(date: String) -> void:
					le.text = date
					_commit(row, ctx, range_mode)))
		return row

	func _commit(row: Control, ctx: OpenUIRenderContext, range_mode: bool) -> void:
		if range_mode:
			var from := (row.get_node("From") as LineEdit).text
			var to := (row.get_node("To") as LineEdit).text
			# An empty range is no value, so a required rule catches it.
			OpenUIFormComponents.commit(row, ctx, null if from == "" and to == "" else {"from": from, "to": to})
		else:
			OpenUIFormComponents.commit(row, ctx, (row.get_node("Date") as LineEdit).text)

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var v: Variant = OpenUIFormComponents.init_field(node, props, ctx)
		if node.has_node("Date"):
			_set_text(node.get_node("Date") as LineEdit, v)
		else:
			var dates: Dictionary = v if v is Dictionary else {}
			_set_text(node.get_node("From") as LineEdit, dates.get("from"))
			_set_text(node.get_node("To") as LineEdit, dates.get("to"))

	func _set_text(le: LineEdit, v: Variant) -> void:
		var text := "" if v == null else OpenUIValues.display(v)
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
			if i < vals.size() and OpenUIValues.is_number(vals[i]) and not s.has_focus():
				s.set_value_no_signal(float(vals[i]))
		node.set_meta(&"openui_updating", false)
		_readout(node, sliders.map(func(s: HSlider) -> float: return s.value))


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
		# Items the stored map lacks (late ones, or a bound map that names only
		# some) use defaultChecked, and the form sends what is shown.
		if not ctx.streaming and v is Dictionary and v != state:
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


## Chips and OptionCards: single or multiple choice from toggle buttons.
class ChoiceBuilder extends OpenUIComponentBuilder:
	var cards := false

	func _init(p_cards := false) -> void:
		cards = p_cards

	func create(_props: Dictionary, ctx: OpenUIRenderContext) -> Control:
		var flow := HFlowContainer.new()
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.add_theme_constant_override("h_separation", ctx.gap("s"))
		flow.add_theme_constant_override("v_separation", ctx.gap("s"))
		return flow

	func update(node: Control, props: Dictionary, ctx: OpenUIRenderContext) -> void:
		var multiple := str_prop(props, "type", "single") == "multiple"
		var items := OpenUIFormComponents.items_of(props, "items")
		var v: Variant = OpenUIFormComponents.init_field(node, props, ctx, props.get("defaultValue"))
		node.set_meta(&"multiple", multiple)
		if OpenUIFormComponents.needs_rebuild(node, items):
			for it in items:
				node.add_child(_make(it, node, ctx))
		var selected := OpenUIFormComponents.values_list(v).map(func(x: Variant) -> String: return str(x))
		for b in node.get_children():
			(b as Button).set_pressed_no_signal(str(b.get_meta(&"value")) in selected)

	func _make(it: Dictionary, group: Control, ctx: OpenUIRenderContext) -> Button:
		var b := Button.new()
		b.toggle_mode = true
		b.disabled = it.get("disabled") == true
		var value: Variant = it.get("value")
		b.set_meta(&"value", value)
		if cards:
			b.theme_type_variation = &"OpenUIOptionCard"
			b.custom_minimum_size = Vector2(180, 84)
			var margin := MarginContainer.new()
			margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for side in ["left", "right", "top", "bottom"]:
				margin.add_theme_constant_override("margin_" + side, 10)
			var col := VBoxContainer.new()
			col.mouse_filter = Control.MOUSE_FILTER_IGNORE
			col.alignment = BoxContainer.ALIGNMENT_CENTER
			margin.add_child(col)
			var top: Variant = it.get("topContent")
			if OpenUIValues.is_element(top) and top["typeName"] == "Icon":
				var icon := OpenUIContentComponents.make_label(&"OpenUIIcon", false)
				icon.text = OpenUIIcons.glyph(top)
				col.add_child(icon)
			elif OpenUIValues.is_element(top) and top["typeName"] == "Image":
				var img := OpenUIRemoteImage.new()
				img.custom_minimum_size = Vector2(0, 64)
				img.url = OpenUIValues.display(top["props"].get("src"))
				img.alt = OpenUIValues.display(top["props"].get("alt"))
				img.mouse_filter = Control.MOUSE_FILTER_IGNORE
				col.add_child(img)
				b.custom_minimum_size.y = 150
			var title := OpenUIContentComponents.make_label(&"OpenUIBold", false)
			title.text = OpenUIValues.display(it.get("title", value))
			col.add_child(title)
			if it.get("subtitle") != null:
				var sub := OpenUIContentComponents.make_label(&"OpenUISmall")
				sub.text = str(it["subtitle"])
				col.add_child(sub)
			for c in col.get_children():
				(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(margin)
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
