extends RefCounted
## Form fields through the public renderer: defaults that arrive late,
## literal values, rules, bound sliders and IconButton.

var t: Object
var tree: SceneTree


func run(runner: Object) -> void:
	t = runner
	tree = runner as SceneTree
	_test_streamed_defaults()
	_test_edit_while_streaming()
	_test_bound_default_arrives_late()
	_test_toggle_defaults()
	_test_literal_values()
	_test_cleared_chip()
	_test_bound_slider()
	_test_rules()
	_test_date_range_required()
	_test_icon_button()
	_test_binding_expression()
	_test_locked_while_streaming()
	_test_focused_field_follows_stream()
	await _test_shown_text_is_not_an_edit()
	_test_bound_null_shows_default()
	_test_choice_defaults()
	_test_empty_choices()
	_test_number_input()
	_test_focus_clears_error()
	_test_typed_dates()
	_test_date_range_order()
	_test_slider_readout()


func _test_binding_expression() -> void:
	var r := _renderer()
	_show(r, '$name = ""\nroot = Input("name", "Name", "text", {}, $name = "Hi " + $value)')
	var input := _all(r, "LineEdit")[0] as LineEdit
	_type(input, "Ada")
	t.check(r.get_state().get("$name") == "Hi Ada", "a binding can transform the submitted value")
	_done(r)


func _renderer() -> OpenUIRenderer:
	var r := OpenUIRenderer.new()
	r.size = Vector2(900, 700)
	r.animate_appear = false
	r.open_urls = false
	tree.root.add_child(r)
	return r


func _show(r: OpenUIRenderer, text: String, complete := true) -> void:
	r.set_text(text, complete)
	r.render_now()


func _done(r: OpenUIRenderer) -> void:
	tree.root.remove_child(r)
	r.free()


func _all(r: Node, cls: String) -> Array:
	return r.find_children("*", cls, true, false)


func _type(input: LineEdit, text: String) -> void:
	input.text = text
	input.text_changed.emit(text)


func _has_error(r: Node, text: String) -> bool:
	return _all(r, "Label").any(func(l: Label) -> bool: return l.visible and l.text.contains(text))


func _test_streamed_defaults() -> void:
	var program := 'root = Form("trip", Buttons([Button("Go")]), [vol, name, chips])\nvol = Slider("volume", "discrete", 0, 100, 1, [42], "Volume")\nname = Input("name", "Name", "text", {}, "Ada Lovelace")\nchips = Chips("tags", "multiple", [ChipItem("a", "A"), ChipItem("b", "B")], {}, ["a", "b"])'
	var r := _renderer()
	for i in range(1, program.length()):
		_show(r, program.substr(0, i), false)
	_show(r, program)
	var want := {"volume": [42.0], "name": "Ada Lovelace", "tags": ["a", "b"]}
	t.check(r.get_form_values("trip") == want, "streaming leaves only final names and defaults in the form", str(r.get_form_values("trip")))
	t.check((_all(r, "HSlider")[0] as HSlider).value == 42.0, "slider ends on its full default")
	_done(r)


func _test_edit_while_streaming() -> void:
	var r := _renderer()
	_show(r, 'root = Form("f", Buttons([Button("Go")]), [Input("name", "Name", "text", {}, "Ad")])', false)
	_type(_all(r, "LineEdit")[0], "Grace")
	_show(r, 'root = Form("f", Buttons([Button("Go")]), [Input("name", "Name", "text", {}, "Ada")])')
	t.check(r.get_form_values("f") == {"name": "Grace"}, "a user edit survives a later default", str(r.get_form_values("f")))
	_done(r)


func _test_bound_default_arrives_late() -> void:
	var r := _renderer()
	var program := 'root = Stack([Slider("vol", "discrete", 0, 10, 1, [3], "Volume", {}, $vol)])\n'
	_show(r, program, false)
	t.check((_all(r, "HSlider")[0] as HSlider).value == 3.0, "bound slider shows defaultValue while streaming")
	_show(r, program + "$vol = [7]")
	t.check(r.get_state().get("$vol") == [7.0] and (_all(r, "HSlider")[0] as HSlider).value == 7.0, "a late $variable default beats defaultValue", str(r.get_state()))
	_done(r)


func _test_toggle_defaults() -> void:
	var r := _renderer()
	var head := 'root = Form("f", Buttons([Button("Go")]), [CheckBoxGroup("extras", [CheckBoxItem("Wax", "", "wax", true)'
	_show(r, head + '])])', false)
	(_all(r, "CheckBox")[0] as CheckBox).button_pressed = false
	_show(r, head + ', CheckBoxItem("Tint", "", "tint", true)])])')
	t.check(r.get_form_values("f") == {"extras": {"wax": false, "tint": true}}, "a late item keeps defaultChecked after an edit", str(r.get_form_values("f")))
	_done(r)
	r = _renderer()
	_show(r, '$opts = {push: false}\nroot = SwitchGroup("opts", [SwitchItem("Email", "", "email", true), SwitchItem("Push", "", "push", true)], "clear", $opts)')
	t.check(r.get_form_values()["opts"] == {"email": true, "push": false}, "a bound map displays and submits missing defaults")
	t.check(r.get_state()["$opts"] == {"push": false}, "displaying a missing toggle does not write into the binding", str(r.get_state()))
	(_all(r, "CheckButton")[1] as CheckButton).button_pressed = true
	t.check(r.get_state()["$opts"] == {"email": true, "push": true}, "a user change writes the full toggle map")
	_done(r)


func _test_literal_values() -> void:
	var r := _renderer()
	_show(r, 'root = Form("f", Buttons([Button("Go")]), [Input("name", "", "text", {}, "Ada"), TextArea("bio", "", 3, {}, "Maths"), Select("size", [SelectItem("s", "Small"), SelectItem("m", "Medium")], "", {}, "m"), RadioGroup("plan", [RadioItem("Free", "", "free"), RadioItem("Pro", "", "pro")], "free", {}, "pro")])')
	var want := {"name": "Ada", "bio": "Maths", "size": "m", "plan": "pro"}
	t.check(r.get_form_values("f") == want, "literal values start the fields", str(r.get_form_values("f")))
	t.check((_all(r, "LineEdit")[0] as LineEdit).text == "Ada" and (_all(r, "TextEdit")[0] as TextEdit).text == "Maths", "literal text is shown")
	_type(_all(r, "LineEdit")[0], "")
	r.render_now()
	t.check(r.get_form_values("f")["name"] == "" and (_all(r, "LineEdit")[0] as LineEdit).text == "", "a cleared literal stays cleared")
	_done(r)


func _test_cleared_chip() -> void:
	var r := _renderer()
	_show(r, 'root = Form("f", Buttons([Button("Go")]), [Chips("size", "single", [ChipItem("s", "Small")], {}, "s")])')
	var chip := _all(r, "Button").filter(func(b: Button) -> bool: return b.toggle_mode)[0] as Button
	t.check(chip.button_pressed, "chip default is selected")
	chip.button_pressed = false
	r.render_now()
	t.check(not chip.button_pressed and r.get_form_values("f")["size"] == null, "clearing a default chip sticks")
	_done(r)


func _test_bound_slider() -> void:
	var r := _renderer()
	_show(r, '$range = [20, 80]\nroot = Stack([Slider("price", "discrete", 0, 100, 1, null, "Price", {}, $range), Button("One", Action([@Set($range, [5])]))])')
	var handles := _all(r, "HSlider")
	t.check(handles.size() == 2 and handles[0].value == 20.0 and handles[1].value == 80.0, "a bound pair makes a range slider")
	if handles.size() == 2:
		handles[1].value = 60.0
		t.check(r.get_state().get("$range") == [20.0, 60.0], "moving a handle writes the pair", str(r.get_state()))
	(_all(r, "Button")[0] as Button).pressed.emit()
	r.render_now()
	handles = _all(r, "HSlider")
	t.check(handles.size() == 1 and handles[0].value == 5.0, "one bound number goes back to one handle")
	_done(r)


func _test_rules() -> void:
	var r := _renderer()
	_show(r, 'root = Form("f", Buttons([Button("Go")]), [FormControl("Email", Input("email", "", "email", {required: true, email: true}), "Work address"), FormControl("Extras", CheckBoxGroup("extras", [CheckBoxItem("Wax", "", "wax", true)], {required: true}))])')
	var input := _all(r, "LineEdit")[0] as LineEdit
	t.check(_has_error(r, "Email *"), "required fields show a visible marker")
	_type(input, "ada")
	r.render_now()
	t.check(not _has_error(r, "valid email"), "no error while typing")
	input.focus_exited.emit()
	r.render_now()
	t.check(_has_error(r, "valid email") and not _has_error(r, "Work address"), "leaving a text field checks it and swaps the hint for the error")
	_type(input, "ada@example.com")
	input.focus_exited.emit()
	r.render_now()
	t.check(not _has_error(r, "valid email") and _has_error(r, "Work address"), "a fixed field drops its error")
	(_all(r, "CheckBox")[0] as CheckBox).button_pressed = false
	r.render_now()
	t.check(_has_error(r, "At least one option"), "a choice field is checked on change")
	_done(r)


func _test_date_range_required() -> void:
	var r := _renderer()
	_show(r, 'root = Form("f", Buttons([Button("Go")]), [FormControl("Dates", DatePicker("dates", "range", {required: true}))])')
	var from := _all(r, "LineEdit")[0] as LineEdit
	_type(from, "2026-12-12")
	_type(from, "")
	r.render_now()
	t.check(_has_error(r, "This field is required"), "an emptied date range fails required")
	_done(r)


func _test_icon_button() -> void:
	var r := _renderer()
	var sent: Array = []
	r.assistant_message.connect(func(msg: String, _c: Variant, form: Variant) -> void: sent.append([msg, form]))
	_show(r, 'root = Form("f", Buttons([Button("Go")]), [Input("q", "", "text", {required: true}), IconButton("Search", Icon("search"), @ToAssistant("Find it"), "primary", "medium", "circle")])')
	var button := _all(r, "Button").filter(func(b: Button) -> bool: return b.tooltip_text == "Search")[0] as Button
	button.pressed.emit()
	t.check(sent.size() == 1 and sent[0] == ["Find it", {"q": null}], "IconButton sends the form without validating, like React", str(sent))
	var box := button.get_theme_stylebox("normal") as StyleBoxFlat
	t.check(box != null and box.corner_radius_top_left == 18, "circle shape rounds the button")
	_done(r)


func _toggles(r: Node) -> Array:
	return _all(r, "Button").filter(func(b: Button) -> bool: return b.toggle_mode)


func _test_locked_while_streaming() -> void:
	var r := _renderer()
	var program := 'root = Form("f", Buttons([Button("Go")]), [Input("name"), TextArea("bio"), Select("size", [SelectItem("s", "Small")]), Slider("vol", "discrete", 0, 10), CheckBoxGroup("extras", [CheckBoxItem("Wax", "", "wax")]), SwitchGroup("opts", [SwitchItem("Push", "", "push")]), RadioGroup("plan", [RadioItem("Free", "", "free")]), Chips("tags", "multiple", [ChipItem("a", "A"), ChipItem("b", "B", null, true)]), OptionCards("kit", "single", [OptionCard("x", "X"), OptionCard("y", "Y", null, null, true)]), DatePicker("when")])'
	_show(r, program, false)
	var line := _all(r, "LineEdit")[0] as LineEdit
	var date := _all(r, "LineEdit")[1] as LineEdit
	var area := _all(r, "TextEdit")[0] as TextEdit
	var pick := _all(r, "OptionButton")[0] as OptionButton
	var slider := _all(r, "HSlider")[0] as HSlider
	var boxes := _all(r, "CheckBox") + _all(r, "CheckButton")
	var choices := _toggles(r).filter(func(b: Button) -> bool: return b.has_meta(&"value") and not b is CheckBox)
	t.check(boxes.size() == 3 and choices.size() == 4, "every choice is built while streaming", "%d %d" % [boxes.size(), choices.size()])
	t.check(not line.editable and not area.editable and not slider.editable and pick.disabled, "text, select and slider fields are locked while streaming")
	t.check((boxes + choices).all(func(b: BaseButton) -> bool: return b.disabled), "choice fields are locked while streaming")
	t.check(date.editable, "DatePicker stays editable while streaming, like React")
	_show(r, program)
	t.check(_all(r, "LineEdit")[0] == line and _all(r, "OptionButton")[0] == pick and _all(r, "HSlider")[0] == slider, "unlocking keeps the same nodes")
	t.check(line.editable and area.editable and slider.editable and not pick.disabled and boxes.all(func(b: BaseButton) -> bool: return not b.disabled), "fields unlock when the stream ends")
	t.check(choices.map(func(b: Button) -> bool: return b.disabled) == [false, true, false, true], "disabled chips and cards stay disabled")
	_done(r)


func _test_focused_field_follows_stream() -> void:
	var r := _renderer()
	var head := 'root = Form("f", Buttons([Button("Go")]), [Input("name", "", "text", {}, "Ad'
	_show(r, head + '")])', false)
	var line := _all(r, "LineEdit")[0] as LineEdit
	line.grab_focus()
	_show(r, head + 'a")])')
	t.check(line.text == "Ada" and r.get_form_values("f") == {"name": "Ada"}, "a focused locked field still shows the final default", line.text)
	_done(r)


func _test_shown_text_is_not_an_edit() -> void:
	var r := _renderer()
	_show(r, '$bio = null\nroot = Form("f", Buttons([Button("Go")]), [TextArea("a", "", 3, {}, "Ma"), TextArea("b", "", 3, {}, $bio)])', false)
	await tree.process_frame
	await tree.process_frame
	_show(r, '$bio = null\nroot = Form("f", Buttons([Button("Go")]), [TextArea("a", "", 3, {}, "Maths"), TextArea("b", "", 3, {}, $bio)])')
	await tree.process_frame
	await tree.process_frame
	t.check(r.get_form_values("f") == {"a": "Maths", "b": null} and r.get_state().get("$bio") == null, "showing text is not a user edit", str(r.get_form_values("f")))
	var area := _all(r, "TextEdit")[1] as TextEdit
	area.text = "Poet"
	area.text_changed.emit()
	t.check(r.get_state().get("$bio") == "Poet" and r.get_form_values("f")["b"] == "Poet", "typing in a text area writes the binding")
	_done(r)


func _test_bound_null_shows_default() -> void:
	var r := _renderer()
	var sent: Array = []
	var changes: Array = []
	r.assistant_message.connect(func(_m: String, _c: Variant, form: Variant) -> void: sent.append(form))
	r.state_changed.connect(func(n: String, _v: Variant) -> void: changes.append(n))
	var program := '$plan = null\n$vol = null\n$opts = null\n$extras = null\nroot = Form("f", Buttons([Button("Go", @ToAssistant("Go")), Button("Clear", @Reset($plan, $vol, $opts, $extras), "secondary")]), [RadioGroup("plan", [RadioItem("Free", "", "free"), RadioItem("Pro", "", "pro")], "pro", {required: true}, $plan), Slider("vol", "discrete", 0, 10, 1, [3], "Volume", {required: true}, $vol), SwitchGroup("opts", [SwitchItem("Email", "", "email", true)], "clear", $opts), CheckBoxGroup("extras", [CheckBoxItem("Wax", "", "wax", true)], {required: true}, $extras)])'
	_show(r, program, false)
	_show(r, program)
	changes.clear()
	r.render_now()
	var want := {"plan": "pro", "vol": [3.0], "opts": {"email": true}, "extras": {"wax": true}}
	var empty := {"$plan": null, "$vol": null, "$opts": null, "$extras": null}
	var boxes := _all(r, "CheckBox")
	var slider := _all(r, "HSlider")[0] as HSlider
	t.check(r.get_state() == empty and changes.is_empty(), "showing a default leaves null state alone", str(r.get_state()))
	t.check(boxes[1].button_pressed and boxes[2].button_pressed and slider.value == 3.0 and (_all(r, "CheckButton")[0] as CheckButton).button_pressed, "null state shows the defaults")
	t.check(r.get_form_values("f") == want, "the form holds the defaults on screen", str(r.get_form_values("f")))
	var go := _all(r, "Button").filter(func(b: Button) -> bool: return b.text == "Go")[0] as Button
	go.pressed.emit()
	t.check(sent == [want], "shown defaults pass required and are sent", str(sent))
	boxes[0].button_pressed = true
	slider.value = 8.0
	r.render_now()
	t.check(r.get_state().get("$plan") == "free" and r.get_state().get("$vol") == [8.0] and r.get_state().get("$opts") == null, "an edit writes only its own variable", str(r.get_state()))
	(_all(r, "Button").filter(func(b: Button) -> bool: return b.text == "Clear")[0] as Button).pressed.emit()
	r.render_now()
	t.check(r.get_state() == empty and r.get_form_values("f") == want and slider.value == 3.0 and boxes[1].button_pressed, "a reset goes back to the defaults, not the last edit", str(r.get_form_values("f")))
	_done(r)


func _test_choice_defaults() -> void:
	var r := _renderer()
	_show(r, 'root = Form("f", Buttons([Button("Go")]), [Chips("one", "single", [ChipItem("a", "A"), ChipItem("b", "B")], {}, ["a", "b"]), Chips("many", "multiple", [ChipItem("c", "C"), ChipItem("d", "D")], {}, "c"), OptionCards("kit", "single", [OptionCard("x", "X"), OptionCard("y", "Y")], {}, ["y"])])')
	t.check(r.get_form_values("f") == {"one": "a", "many": ["c"], "kit": "y"}, "defaults take the shape of the selection type", str(r.get_form_values("f")))
	var b := _toggles(r)
	t.check(b.map(func(x: Button) -> bool: return x.button_pressed) == [true, false, true, false, false, true], "a single choice never shows two selections")
	b[3].button_pressed = true
	b[4].button_pressed = true
	r.render_now()
	t.check(r.get_form_values("f") == {"one": "a", "many": ["c", "d"], "kit": "x"} and not b[5].button_pressed, "chips and cards submit what is selected", str(r.get_form_values("f")))
	_done(r)


func _test_empty_choices() -> void:
	var r := _renderer()
	_show(r, 'root = Form("f", Buttons([Button("Go")]), [Select("size", [SelectItem("", "None"), SelectItem("m", "")], ""), Chips("tags", "multiple", [ChipItem("", "None"), ChipItem("a", "A")])])')
	var pick := _all(r, "OptionButton")[0] as OptionButton
	t.check(pick.item_count == 2 and pick.get_item_text(0) != "" and pick.get_item_text(1) == "m", "Select skips empty values and names unlabelled ones")
	t.check(_toggles(r).filter(func(b: Button) -> bool: return b.has_meta(&"value")).size() == 1, "Chips skip empty values")
	pick.select(1)
	pick.item_selected.emit(1)
	r.render_now()
	t.check(r.get_form_values("f")["size"] == "m" and pick.selected == 1, "a picked option is shown and stored")
	_done(r)


func _test_number_input() -> void:
	var r := _renderer()
	_show(r, 'root = Form("f", Buttons([Button("Go")]), [FormControl("Age", Input("age", "", "number", {required: true, min: 18}))])')
	var input := _all(r, "LineEdit")[0] as LineEdit
	_type(input, "1a2")
	t.check(input.text == "12" and r.get_form_values("f") == {"age": "12"}, "a number input drops letters", input.text)
	input.focus_exited.emit()
	r.render_now()
	t.check(_has_error(r, "at least 18"), "a number input is checked against min")
	_type(input, "-1.5e3")
	t.check(r.get_form_values("f") == {"age": "-1.5e3"}, "signs, decimals and exponents are numbers")
	_type(input, "-")
	t.check(input.text == "-" and r.get_form_values("f") == {"age": ""}, "an unfinished number has no value")
	input.focus_exited.emit()
	r.render_now()
	t.check(input.text == "" and _has_error(r, "This field is required"), "leaving an unfinished number clears it")
	_done(r)


func _test_focus_clears_error() -> void:
	var r := _renderer()
	_show(r, 'root = Form("f", Buttons([Button("Go")]), [FormControl("Bio", TextArea("bio", "", 3, {required: true}))])')
	var area := _all(r, "TextEdit")[0] as TextEdit
	area.focus_exited.emit()
	r.render_now()
	t.check(_has_error(r, "This field is required"), "leaving an empty required text area shows its error")
	area.focus_entered.emit()
	r.render_now()
	t.check(not _has_error(r, "This field is required"), "returning to a text field hides its error")
	_done(r)


func _test_typed_dates() -> void:
	var r := _renderer()
	_show(r, '$due = "2026-12-12T09:30:00.000Z"\nroot = Form("f", Buttons([Button("Go")]), [FormControl("When", DatePicker("when", "single", {required: true})), DatePicker("due", "single", {}, $due)])')
	var when := _all(r, "LineEdit")[0] as LineEdit
	var due := _all(r, "LineEdit")[1] as LineEdit
	t.check(due.text == "2026-12-12" and r.get_state().get("$due") == "2026-12-12T09:30:00.000Z", "a timestamp shows its date without changing state")
	for bad in ["2026-1", "2026-13-01", "2026-02-29", "2026-00-10", "12/25/2026"]:
		_type(when, bad)
		t.check(r.get_form_values("f")["when"] == "", "%s is not stored as a date" % bad, str(r.get_form_values("f")))
	r.render_now()
	t.check(not _has_error(r, "This field is required"), "no date error while typing")
	_type(when, "2026-1")
	when.focus_exited.emit()
	r.render_now()
	t.check(when.text == "" and _has_error(r, "This field is required"), "leaving an unfinished date clears and checks it")
	for good in ["2028-02-29", "2026-12-31"]:
		_type(when, good)
		when.focus_exited.emit()
		r.render_now()
		t.check(when.text == good and r.get_form_values("f")["when"] == good, "%s is stored" % good)
	t.check(not _has_error(r, "This field is required"), "a real date clears the error")
	_done(r)


func _test_date_range_order() -> void:
	var r := _renderer()
	_show(r, '$trip = null\nroot = Form("f", Buttons([Button("Go")]), [DatePicker("dates", "range", {}, $trip)])')
	var from := _all(r, "LineEdit")[0] as LineEdit
	var to := _all(r, "LineEdit")[1] as LineEdit
	_type(from, "2026-12-20")
	t.check(r.get_state().get("$trip") == {"from": "2026-12-20", "to": ""}, "half a range is kept", str(r.get_state()))
	_type(to, "2026-12-10")
	to.focus_exited.emit()
	r.render_now()
	t.check(r.get_state().get("$trip") == {"from": "2026-12-10", "to": "2026-12-20"}, "a reversed range is put in order", str(r.get_state()))
	t.check(from.text == "2026-12-10" and to.text == "2026-12-20", "the ordered range is shown")
	_done(r)


func _test_slider_readout() -> void:
	var r := _renderer()
	_show(r, 'root = Form("f", Buttons([Button("Go")]), [Slider("vol", "discrete", 0, 10, 1, [42], "Volume")])')
	t.check(r.get_form_values("f") == {"vol": [42.0]} and _has_error(r, "42"), "the slider readout matches the value that is sent")
	_done(r)
