class_name OpenUIRenderContext
extends RefCounted
## Passed to every component builder during a render. Gives access to the
## state store, two way bindings, forms, actions and child reconciliation.

const KEY_META := &"openui_key"
const TYPE_META := &"openui_type"

## The OpenUIRenderer doing the render.
var renderer: Control
var library: OpenUILibrary
var store: OpenUIStore
var evaluator: OpenUIEvaluator
## True while the program is still streaming in.
var streaming := false
## The element being built or updated right now.
var current: Dictionary = {}
var animate := true
var appear_time := 0.22

## form name -> {"values": {}, "errors": {}, "fields": {name: {"rules": Array, "get": Callable}}}
var forms: Dictionary = {}
var _form_stack: PackedStringArray = []
var _fallback := OpenUIFallbackBuilder.new()


# ---------------------------------------------------------------------------
# Children

## Reconciles the OpenUI-managed children of [param container] with
## [param items] (elements, strings or numbers). Existing nodes are reused by
## component id, new ones are created (with an appear tween) and nodes for
## items that went away are freed.
func sync_children(container: Node, items: Variant) -> void:
	var list: Array = []
	_flatten(items, list)
	var existing := {}
	for child in container.get_children():
		if child.has_meta(KEY_META):
			existing[child.get_meta(KEY_META)] = child
	var seen := {}
	var index := 0
	for i in list.size():
		var item: Variant = list[i]
		var key := _key_for(item, i, seen)
		var type_key := _type_key(item)
		var node: Control = existing.get(key)
		if node != null and node.get_meta(TYPE_META) != type_key:
			existing.erase(key)
			container.remove_child(node)
			node.queue_free()
			node = null
		if node == null:
			node = _create(item)
			node.set_meta(KEY_META, key)
			node.set_meta(TYPE_META, type_key)
			container.add_child(node)
			_appear(node)
		else:
			existing.erase(key)
		_update(node, item)
		container.move_child(node, index)
		index += 1
	for leftover in existing.values():
		container.remove_child(leftover)
		leftover.queue_free()


## Renders a single item (or nothing for null) into [param container].
func sync_child(container: Node, item: Variant) -> void:
	sync_children(container, [] if item == null else [item])


func _flatten(items: Variant, out: Array) -> void:
	if items is Array:
		for it in items:
			_flatten(it, out)
	elif items != null and not (items is Dictionary and not OpenUIValues.is_element(items)):
		out.append(items)


func _key_for(item: Variant, index: int, seen: Dictionary) -> String:
	var base := ""
	if OpenUIValues.is_element(item):
		var cid: Variant = item.get("componentId")
		base = ("c:" + str(cid)) if cid != null else ("i:%d:%s" % [index, item["typeName"]])
	else:
		base = "t:%d" % index
	if seen.has(base):
		base += "#%d" % index
	seen[base] = true
	return base


func _type_key(item: Variant) -> String:
	if not OpenUIValues.is_element(item):
		return "#text"
	var b := builder_for(item["typeName"])
	return item["typeName"] + ":" + b.variant_key(item["props"])


func builder_for(type_name: String) -> OpenUIComponentBuilder:
	var b: Object = library.get_builder(type_name)
	return b if b is OpenUIComponentBuilder else _fallback


func _create(item: Variant) -> Control:
	if not OpenUIValues.is_element(item):
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return label
	var prev := current
	current = item
	var node := builder_for(item["typeName"]).create(item["props"], self)
	current = prev
	node.name = item["typeName"]
	return node


func _update(node: Control, item: Variant) -> void:
	if not OpenUIValues.is_element(item):
		(node as Label).text = OpenUIValues.display(item)
		return
	var prev := current
	current = item
	builder_for(item["typeName"]).update(node, item["props"], self)
	current = prev


func _appear(node: Control) -> void:
	if not animate or not renderer.is_inside_tree():
		return
	node.modulate.a = 0.0
	var tween := node.create_tween()
	tween.tween_property(node, "modulate:a", 1.0, appear_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------------------
# Theme helpers

func gap(name: Variant, fallback: String = "m") -> int:
	var key: String = name if name is String and name != "" else fallback
	return renderer.get_theme_constant("gap_" + key, "OpenUI")


func color(name: String) -> Color:
	return renderer.get_theme_color(name, "OpenUI")


# ---------------------------------------------------------------------------
# Bindings

## True when a prop value is a two way $binding.
func is_binding(value: Variant) -> bool:
	return OpenUIValues.is_reactive_assign(value)


## Reads a prop that may be a $binding. Returns [param fallback] for null.
func read(value: Variant, fallback: Variant = null) -> Variant:
	if is_binding(value):
		var v: Variant = store.get_value(value["target"])
		return fallback if v == null else v
	return fallback if value == null else value


## Writes through a $binding prop. Does nothing for plain values.
func write(value: Variant, new_value: Variant) -> void:
	if is_binding(value):
		store.set_value(value["target"], new_value)


# ---------------------------------------------------------------------------
# Forms

func current_form() -> String:
	return _form_stack[-1] if not _form_stack.is_empty() else ""


func push_form(form_name: String) -> void:
	_form_stack.append(form_name)
	_form(form_name)


func pop_form() -> void:
	_form_stack.remove_at(_form_stack.size() - 1)


func _form(form_name: String) -> Dictionary:
	if not forms.has(form_name):
		forms[form_name] = {"values": {}, "errors": {}, "fields": {}}
	return forms[form_name]


## Called by input builders on every update. [param binding] is the field's
## value prop, so a bound field reads its value from the store.
func register_field(field_name: String, rules: Variant, binding: Variant = null) -> void:
	if field_name == "":
		return
	var form := _form(current_form())
	form["fields"][field_name] = {"rules": parse_rules(rules), "binding": binding}


## The current value of a field: its $binding, else the value the user set.
func field_value(field_name: String, binding: Variant = null, fallback: Variant = null, form_name: Variant = null) -> Variant:
	var form := _form(current_form() if form_name == null else form_name)
	if is_binding(binding):
		return read(binding, fallback)
	return form["values"].get(field_name, fallback)


## Called by input builders when the user edits a field.
func set_field_value(form_name: String, field_name: String, value: Variant, binding: Variant = null) -> void:
	var form := _form(form_name)
	form["values"][field_name] = value
	if form["errors"].has(field_name):
		form["errors"].erase(field_name)
		renderer.call("queue_render")
	write(binding, value)


func field_error(field_name: String, form_name: Variant = null) -> String:
	var form := _form(current_form() if form_name == null else form_name)
	return form["errors"].get(field_name, "")


## Field values of a form, {name: value}.
func form_values(form_name: String) -> Dictionary:
	var form := _form(form_name)
	var out := {}
	for field_name in form["fields"]:
		out[field_name] = field_value(field_name, form["fields"][field_name]["binding"], form["values"].get(field_name), form_name)
	for field_name in form["values"]:
		if not out.has(field_name):
			out[field_name] = form["values"][field_name]
	return out


## Validates every registered field of a form. Errors show under the fields.
func validate_form(form_name: String) -> bool:
	var form := _form(form_name)
	var values := form_values(form_name)
	var errors := {}
	for field_name in form["fields"]:
		var err := OpenUIFieldRules.validate(values.get(field_name), form["fields"][field_name]["rules"])
		if err != "":
			errors[field_name] = err
	form["errors"] = errors
	renderer.call("queue_render")
	return errors.is_empty()


## Accepts the object syntax ({required: true, minLength: 8}) and the legacy
## list syntax (["required", "minLength:8"]); returns [{type, arg}].
static func parse_rules(rules: Variant) -> Array:
	var out: Array = []
	if rules is Dictionary:
		for k in rules:
			var v: Variant = rules[k]
			if v is bool:
				if v:
					out.append({"type": k})
			elif v != null:
				out.append({"type": k, "arg": v})
	elif rules is Array:
		for r in rules:
			if r is String:
				var i: int = r.find(":")
				if i < 0:
					out.append({"type": r})
				else:
					var arg: Variant = r.substr(i + 1)
					if r.substr(0, i) in ["min", "max", "minLength", "maxLength"] and (arg as String).is_valid_float():
						arg = (arg as String).to_float()
					out.append({"type": r.substr(0, i), "arg": arg})
	return out


# ---------------------------------------------------------------------------
# Actions

## Runs an action: an ActionPlan from @ToAssistant/@OpenUrl/@Set/@Reset/@Run
## or Action([...]), or null (sends [param label] to the assistant).
## Buttons inside a Form validate the form first.
func trigger(label: String, action: Variant, form_name: String = "", validate: bool = true) -> void:
	renderer.call("trigger_action", label, action, form_name, validate)
