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
## [param key_prop] identifies items that have a semantic id, e.g. a tab value.
func sync_children(container: Node, items: Variant, key_prop := "") -> void:
	if container == null:
		return
	var list: Array = []
	_flatten(items, list, 0)
	var existing := {}
	var stale: Array[Node] = []
	var unmanaged_prefix := 0
	var saw_managed := false
	for child in container.get_children():
		if child.is_queued_for_deletion():
			continue
		if child.has_meta(KEY_META):
			saw_managed = true
			var k: Variant = child.get_meta(KEY_META)
			if k is String and child is Control and not existing.has(k):
				existing[k] = child
			else:
				stale.append(child)
		elif not saw_managed:
			unmanaged_prefix += 1
	var occ := {}
	var used := {}
	var entries: Array[Dictionary] = []
	for item in list:
		var key := _key_for(item, occ, used, key_prop)
		var type_key := _type_key(item)
		entries.append({"item": item, "key": key, "type_key": type_key, "replaced": false})
	for k in existing.keys():
		if not used.has(k):
			stale.append(existing[k])
			existing.erase(k)
	for entry in entries:
		var key: String = entry["key"]
		var node: Control = existing.get(key)
		if node != null and not OpenUIValues.str_is(node.get_meta(TYPE_META, ""), entry["type_key"]):
			stale.append(node)
			existing.erase(key)
			entry["replaced"] = true
	for dead in stale:
		if dead.get_parent() == container:
			container.remove_child(dead)
		dead.queue_free()
	var index := unmanaged_prefix
	for entry in entries:
		var item: Variant = entry["item"]
		var key: String = entry["key"]
		var type_key: String = entry["type_key"]
		var node: Control = existing.get(key)
		if node == null:
			node = _create(item)
			node.set_meta(KEY_META, key)
			node.set_meta(TYPE_META, type_key)
			container.add_child(node)
			if not bool(entry["replaced"]):
				_appear(node)
		else:
			existing.erase(key)
		_update(node, item)
		var target := mini(index, container.get_child_count() - 1)
		if target >= 0 and node.get_index() != target:
			container.move_child(node, target)
		index += 1


## Renders a single item (or nothing for null) into [param container].
func sync_child(container: Node, item: Variant) -> void:
	sync_children(container, [] if item == null else [item])


## True when [param v] is a well-formed element Dictionary with a non-empty typeName.
func is_valid_element(v: Variant) -> bool:
	return OpenUIValues.is_element(v) and v.get("typeName") is String and String(v["typeName"]) != ""


static func _element_props(el: Dictionary) -> Dictionary:
	var p: Variant = el.get("props")
	return p if p is Dictionary else {}


func _flatten(items: Variant, out: Array, depth: int = 0) -> void:
	if depth > 32:
		return
	if items is Array:
		for it in items:
			_flatten(it, out, depth + 1)
	elif items != null and not (items is Dictionary and not is_valid_element(items)):
		out.append(items)


func _key_for(item: Variant, occ: Dictionary, used: Dictionary, key_prop: String) -> String:
	var base := "t"
	if is_valid_element(item):
		var cid: Variant = item.get("componentId")
		var sid: Variant = item.get("statementId")
		var id: Variant = _element_props(item).get(key_prop) if key_prop != "" else null
		if id is String and id != "":
			base = "p:" + id
		elif cid is String and cid != "":
			base = "c:" + cid
			# Inline ids are numbered across the whole statement. The offset
			# within a moved tab stays stable even when that number changes.
			var parent_id: Variant = current.get("componentId")
			if parent_id is String and parent_id.contains(".") and cid.contains(".") \
					and cid.get_slice(".", 0) == parent_id.get_slice(".", 0):
				base = "i:" + str(int(cid.get_slice(".", 1)) - int(parent_id.get_slice(".", 1)))
		elif sid is String and sid != "":
			base = "s:" + sid
		else:
			base = "e:" + String(item["typeName"])
	var count: int = int(occ.get(base, 0))
	occ[base] = count + 1
	var key := base if count == 0 else "%s#%d" % [base, count]
	while used.has(key):
		count += 1
		key = "%s#%d" % [base, count]
	used[key] = true
	return key


func _type_key(item: Variant) -> String:
	if not is_valid_element(item):
		return "#text"
	var type_name: String = item["typeName"]
	var b := builder_for(type_name)
	return type_name + ":" + b.variant_key(_element_props(item))


func builder_for(type_name: String) -> OpenUIComponentBuilder:
	if library == null:
		return _fallback
	var b: Object = library.get_builder(type_name)
	return b if b is OpenUIComponentBuilder else _fallback


func _create(item: Variant) -> Control:
	if not is_valid_element(item):
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return label
	var type_name: String = item["typeName"]
	var prev := current
	current = item
	var node := builder_for(type_name).create(_element_props(item), self)
	current = prev
	if node == null:
		node = Control.new()
	node.name = type_name
	return node


func _update(node: Control, item: Variant) -> void:
	if not is_valid_element(item):
		if node is Label:
			var text := OpenUIValues.display(item)
			if (node as Label).text != text:
				(node as Label).text = text
		return
	var type_name: String = item["typeName"]
	var prev := current
	current = item
	builder_for(type_name).update(node, _element_props(item), self)
	current = prev


func _appear(node: Control) -> void:
	if not animate or renderer == null or not renderer.is_inside_tree() or not node.is_inside_tree():
		return
	node.modulate.a = 0.0
	var tween := node.create_tween()
	tween.tween_property(node, "modulate:a", 1.0, appear_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------------------
# Theme helpers

func gap(name: Variant, fallback: String = "m") -> int:
	if renderer == null:
		return 8
	var key: String = name if name is String and name != "" else fallback
	return renderer.get_theme_constant("gap_" + key, "OpenUI")


func color(name: String) -> Color:
	if renderer == null:
		return Color.WHITE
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
	if not is_binding(value):
		return
	var next: Variant = new_value
	if value.get("expr") is Dictionary:
		var scope := evaluator.extra_scope
		evaluator.extra_scope = scope.duplicate()
		evaluator.extra_scope["$value"] = new_value
		next = evaluator.evaluate(value["expr"])
		evaluator.extra_scope = scope
	store.set_value(value["target"], next)


# ---------------------------------------------------------------------------
# Forms

func current_form() -> String:
	return _form_stack[-1] if not _form_stack.is_empty() else ""


func push_form(form_name: String) -> void:
	_form_stack.append(form_name)
	_form(form_name)


func pop_form() -> void:
	if not _form_stack.is_empty():
		_form_stack.remove_at(_form_stack.size() - 1)


func _form(form_name: String) -> Dictionary:
	if not forms.has(form_name):
		forms[form_name] = {"values": {}, "errors": {}, "fields": {}}
	return forms[form_name]


## Called by input builders on every update. [param binding] is the field's
## value prop, so a bound field reads its value from the store.
func register_field(field_name: String, rules: Variant, binding: Variant = null, default: Variant = null) -> void:
	if field_name == "":
		return
	var form := _form(current_form())
	form["fields"][field_name] = {"rules": parse_rules(rules), "binding": binding}
	if default is Dictionary and is_binding(binding):
		form["fields"][field_name]["item_defaults"] = default


## The current value of a field: its $binding, else the value the user set.
func field_value(field_name: String, binding: Variant = null, fallback: Variant = null, form_name: Variant = null) -> Variant:
	var form := _form(current_form() if form_name == null else str(form_name))
	if is_binding(binding):
		var value: Variant = read(binding, fallback)
		var defaults: Variant = form["fields"].get(field_name, {}).get("item_defaults")
		if value is Dictionary and defaults is Dictionary:
			var result: Dictionary = defaults.duplicate()
			for key in result:
				if value.get(key) != null:
					result[key] = value[key]
			return result
		return value
	return form["values"].get(field_name, binding if binding != null else fallback)


## Called by input builders when the user edits a field.
func set_field_value(form_name: String, field_name: String, value: Variant, binding: Variant = null) -> void:
	var form := _form(form_name)
	form["values"][field_name] = value
	if form["errors"].has(field_name):
		form["errors"].erase(field_name)
		if is_instance_valid(renderer):
			renderer.call("queue_render")
	write(binding, value)


func field_error(field_name: String, form_name: Variant = null) -> String:
	var form := _form(current_form() if form_name == null else str(form_name))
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
			var key_str := str(k)
			var v: Variant = rules[k]
			if v is bool:
				if v:
					out.append({"type": key_str})
			elif v != null:
				out.append({"type": key_str, "arg": v})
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
