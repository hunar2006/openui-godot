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
	t.check(r.get_state().get("$opts") == {"email": true, "push": false}, "a bound map fills missing items from defaultChecked", str(r.get_state()))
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
