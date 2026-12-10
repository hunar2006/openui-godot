class_name OpenUILibrary
extends RefCounted
## A component library: the schema the parser validates against, the
## signatures listed in the system prompt, and the builders that turn parsed
## elements into Control nodes.
##
## [codeblock]
## var lib := OpenUILibrary.default_library().duplicate_library()
## lib.register_component("Rating", {
##     "stars": {"type": "number"},
##     "label": {"type": "string"},
## }, ["stars"], "Star rating from 0 to 5", RatingBuilder.new())
## renderer.library = lib
## [/codeblock]

const DEFAULT_LIBRARY_PATH := "res://addons/openui/library/openui_default_library.json"

## Name of the component the program's root statement must call.
var root := "Stack"
## Component prompt groups: [{name, components, notes}].
var component_groups: Array = []
## Default prompt options (examples, additionalRules) used by [method prompt].
var prompt_options: Dictionary = {}

## name -> {"schema": Dictionary, "description": String, "reactive": Array}
var _components: Dictionary = {}
## Shared non-component definitions, such as ActionExpression.
var _shared_defs: Dictionary = {}
## name -> builder (an object with build(ctx) / update(node, ctx) methods).
var _builders: Dictionary = {}
var _parser: OpenUIParser

static var _default: OpenUILibrary


## The OpenUI default library (82 components from @openuidev/react-ui), with
## the built in Godot builders registered. Shared: duplicate before changing.
static func default_library() -> OpenUILibrary:
	if _default == null:
		_default = from_json_file(DEFAULT_LIBRARY_PATH)
		OpenUIDefaultBuilders.register_all(_default)
	return _default


## Loads a library exported by tools/export_library.mjs.
static func from_json_file(path: String) -> OpenUILibrary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(data is Dictionary, "OpenUI: cannot read library " + path)
	return from_json(data)


static func from_json(data: Dictionary) -> OpenUILibrary:
	var lib := OpenUILibrary.new()
	lib.root = data.get("root", "Stack")
	lib.component_groups = data.get("component_groups", [])
	lib.prompt_options = data.get("prompt_options", {})
	var defs: Dictionary = data["schema"]["$defs"]
	var meta := {}
	for c in data.get("components", []):
		meta[c["name"]] = c
	for name in defs:
		if meta.has(name):
			var def: Dictionary = defs[name].duplicate(true)
			var description: String = def.get("description", meta[name].get("description", ""))
			def.erase("description")
			lib._components[name] = {"schema": def, "description": description, "reactive": meta[name].get("reactive", [])}
		else:
			lib._shared_defs[name] = defs[name]
	return lib


## A copy that can be changed without touching the shared default library.
func duplicate_library() -> OpenUILibrary:
	var lib := OpenUILibrary.new()
	lib.root = root
	lib.component_groups = component_groups.duplicate(true)
	lib.prompt_options = prompt_options.duplicate(true)
	lib._components = _components.duplicate(true)
	lib._shared_defs = _shared_defs.duplicate(true)
	lib._builders = _builders.duplicate()
	return lib


## Adds or replaces a component.
## [param props] maps argument names, in positional order, to JSON schemas.
## Reference other components with {"$ref": "#/$defs/Name"}.
## [param reactive] lists props that accept a $binding (two way state).
## [param builder] renders it; see OpenUIComponentBuilder.
func register_component(name: String, props: Dictionary, required: Array = [], description: String = "",
		builder: Object = null, reactive: Array = [], group: String = "") -> void:
	var schema := {"type": "object", "properties": props, "required": required, "additionalProperties": false}
	_components[name] = {"schema": schema, "description": description, "reactive": reactive}
	if builder != null:
		_builders[name] = builder
	if group != "":
		var found := false
		for g in component_groups:
			if g["name"] == group:
				if not (g["components"] as Array).has(name):
					g["components"].append(name)
				found = true
		if not found:
			component_groups.append({"name": group, "components": [name]})
	_parser = null


## Sets the builder used for an existing component, to restyle or replace how
## a default component renders.
func set_builder(name: String, builder: Object) -> void:
	_builders[name] = builder


func get_builder(name: String) -> Object:
	return _builders.get(name)


func remove_component(name: String) -> void:
	_components.erase(name)
	_builders.erase(name)
	_parser = null


func has_component(name: String) -> bool:
	return _components.has(name)


func component_names() -> Array:
	return _components.keys()


func get_description(name: String) -> String:
	return _components[name]["description"] if _components.has(name) else ""


## Names of the props that accept a $binding, as {prop: true}.
func reactive_props(name: String) -> Dictionary:
	var out := {}
	if _components.has(name):
		for p in _components[name]["reactive"]:
			out[p] = true
	return out


## Positional argument names of a component.
func param_names(name: String) -> Array:
	if not _components.has(name):
		return []
	return (_components[name]["schema"]["properties"] as Dictionary).keys()


## The library as a JSON Schema document, the same shape as lang-core's
## library.toJSONSchema().
func to_json_schema() -> Dictionary:
	var defs := {}
	var props := {}
	for name in _components:
		var def: Dictionary = _components[name]["schema"].duplicate(true)
		if _components[name]["description"] != "":
			def["description"] = _components[name]["description"]
		defs[name] = def
		props[name] = {"$ref": "#/$defs/" + name}
	for name in _shared_defs:
		defs[name] = _shared_defs[name]
	return {"type": "object", "properties": props, "required": [], "additionalProperties": false, "$defs": defs}


## A parser for this library. Cached until the library changes.
func get_parser() -> OpenUIParser:
	if _parser == null:
		_parser = OpenUIParser.from_json_schema(to_json_schema(), root)
	return _parser


func create_stream_parser() -> OpenUIStreamParser:
	return OpenUIStreamParser.new(get_parser())


# ---------------------------------------------------------------------------
# Prompt

## Prompt signature of a component, e.g. `Button(label: string, action?: ActionExpression)`.
func signature(name: String) -> String:
	var schema: Dictionary = _components[name]["schema"]
	var reactive := reactive_props(name)
	var required: Array = schema.get("required", [])
	var params := PackedStringArray()
	var properties: Dictionary = schema.get("properties", {})
	for prop in properties:
		var ps: Dictionary = properties[prop]
		var optional := not required.has(prop) or ps.has("default") or _is_nullable(ps)
		var type := _type_of(ps)
		if reactive.has(prop):
			type = "$binding<%s>" % type
		params.append("%s%s: %s" % [prop, "?" if optional else "", type])
	return "%s(%s)" % [name, ", ".join(params)]


## The system prompt for this library, like lang-core's library.prompt().
## [param options] takes the PromptSpec option keys (examples, additionalRules,
## tools, toolCalls, bindings, preamble, editMode, inlineMode, ...). When
## [param use_default_options] is true the library's own examples and rules
## are included unless [param options] overrides them.
func prompt(options: Dictionary = {}, use_default_options: bool = true) -> String:
	var components := {}
	for name in _components:
		components[name] = {"signature": signature(name), "description": _components[name]["description"]}
	var spec := {"root": root, "components": components, "componentGroups": component_groups}
	if use_default_options:
		spec.merge(prompt_options, true)
	spec.merge(options, true)
	return OpenUIPrompt.generate(spec)


static func _is_nullable(schema: Dictionary) -> bool:
	if schema.get("type") is Array and (schema["type"] as Array).has("null"):
		return true
	if schema.get("anyOf") is Array:
		for o in schema["anyOf"]:
			if o is Dictionary and OpenUIValues.str_is(o.get("type"), "null"):
				return true
	return false


func _type_of(schema: Dictionary) -> String:
	if schema.get("$ref") is String:
		return (schema["$ref"] as String).get_file()
	if schema.get("anyOf") is Array:
		var names := PackedStringArray()
		for o in schema["anyOf"]:
			if o is Dictionary and not OpenUIValues.str_is(o.get("type"), "null"):
				names.append(_type_of(o))
		return " | ".join(names)
	if schema.has("const"):
		var c: Variant = schema["const"]
		return "\"%s\"" % c if c is String else OpenUIValues.to_js_string(c)
	var type: Variant = schema.get("type")
	if type is Array:
		var names := PackedStringArray()
		for t in type:
			if t != "null":
				var single := schema.duplicate()
				single["type"] = t
				names.append(_type_of(single))
		return " | ".join(names)
	if OpenUIValues.str_is(type, "array"):
		var items: Variant = schema.get("items")
		if not items is Dictionary:
			return "any[]"
		var inner := _type_of(items)
		var is_union: bool = (items.get("anyOf") is Array and _non_null_count(items["anyOf"]) > 1) \
				or (items.get("type") is Array and _non_null_count(items["type"]) > 1)
		return ("(%s)[]" % inner) if is_union else inner + "[]"
	if OpenUIValues.str_is(type, "string"):
		if schema.get("enum") is Array:
			var vals := PackedStringArray()
			for v in schema["enum"]:
				vals.append("\"%s\"" % v)
			return " | ".join(vals)
		return "string"
	if OpenUIValues.str_is(type, "number") or OpenUIValues.str_is(type, "integer"):
		return "number"
	if OpenUIValues.str_is(type, "boolean"):
		return "boolean"
	if OpenUIValues.str_is(type, "object"):
		var props: Variant = schema.get("properties")
		if props is Dictionary and not props.is_empty():
			var required: Array = schema.get("required", [])
			var fields := PackedStringArray()
			for k in props:
				var fs: Dictionary = props[k]
				var opt := not required.has(k) or fs.has("default") or _is_nullable(fs)
				fields.append("%s%s: %s" % [k, "?" if opt else "", _type_of(fs)])
			return "{%s}" % ", ".join(fields)
		if schema.get("additionalProperties") is Dictionary:
			var key := "string"
			if schema.get("propertyNames") is Dictionary:
				key = _type_of(schema["propertyNames"])
			var value: Dictionary = schema["additionalProperties"]
			return "Record<%s, %s>" % [key, "any" if value.is_empty() else _type_of(value)]
	return "any"


static func _non_null_count(options: Array) -> int:
	var n := 0
	for o in options:
		if (o is Dictionary and not OpenUIValues.str_is(o.get("type"), "null")) or (o is String and o != "null"):
			n += 1
	return n
