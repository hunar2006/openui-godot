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
## name -> {"params": Dictionary, "returns": Variant, "description": String, "fn": Callable}
var _functions: Dictionary = {}
## name -> {"params": Dictionary, "description": String}
var _actions: Dictionary = {}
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
	lib.root = str(data.get("root", "Stack"))
	lib.component_groups = data["component_groups"] if data.get("component_groups") is Array else []
	lib.prompt_options = data["prompt_options"] if data.get("prompt_options") is Dictionary else {}
	var schema_doc: Dictionary = data["schema"] if data.get("schema") is Dictionary else {}
	var defs: Dictionary = schema_doc["$defs"] if schema_doc.get("$defs") is Dictionary else {}
	var meta := {}
	if data.get("components") is Array:
		for c in data["components"]:
			if c is Dictionary and c.get("name") is String:
				meta[c["name"]] = c
	for name in defs:
		if not (defs[name] is Dictionary):
			continue
		if meta.has(name):
			var def: Dictionary = (defs[name] as Dictionary).duplicate(true)
			var description: String = str(def.get("description", meta[name].get("description", "")))
			def.erase("description")
			var reactive: Array = meta[name]["reactive"] if meta[name].get("reactive") is Array else []
			lib._components[name] = {"schema": def, "description": description, "reactive": reactive}
		else:
			lib._shared_defs[name] = defs[name]
	if schema_doc.get("functions") is Dictionary:
		for fn_name in schema_doc["functions"]:
			var f: Variant = schema_doc["functions"][fn_name]
			if f is Dictionary and f.get("params") is Dictionary:
				lib._functions[fn_name] = {
					"params": (f["params"] as Dictionary).duplicate(true),
					"returns": (f["returns"] as Dictionary).duplicate(true) if f.get("returns") is Dictionary else null,
					"description": str(f.get("description", "")),
					"fn": Callable(),
				}
	if schema_doc.get("actions") is Dictionary:
		for act_name in schema_doc["actions"]:
			var a: Variant = schema_doc["actions"][act_name]
			if a is Dictionary and a.get("params") is Dictionary:
				lib._actions[act_name] = {
					"params": (a["params"] as Dictionary).duplicate(true),
					"description": str(a.get("description", "")),
				}
	return lib


## A copy that can be changed without touching the shared default library.
func duplicate_library() -> OpenUILibrary:
	var lib := OpenUILibrary.new()
	lib.root = root
	lib.component_groups = component_groups.duplicate(true)
	lib.prompt_options = prompt_options.duplicate(true)
	lib._components = _components.duplicate(true)
	lib._shared_defs = _shared_defs.duplicate(true)
	for fn_name in _functions:
		var f: Dictionary = _functions[fn_name]
		lib._functions[fn_name] = {
			"params": (f["params"] as Dictionary).duplicate(true),
			"returns": (f["returns"] as Dictionary).duplicate(true) if f["returns"] is Dictionary else null,
			"description": f["description"],
			"fn": f["fn"],
		}
	lib._actions = _actions.duplicate(true)
	lib._builders = _builders.duplicate()
	return lib


## Adds or replaces a component.
## [param props] maps argument names, in positional order, to JSON schemas.
## Reference other components with {"$ref": "#/$defs/Name"}.
## [param reactive] lists props that accept a $binding (two way state).
## [param builder] renders it; see OpenUIComponentBuilder.
func register_component(name: String, props: Dictionary, required: Array = [], description: String = "",
		builder: Object = null, reactive: Array = [], group: String = "") -> void:
	if name == "" or OpenUIBuiltins.is_builtin(name) or OpenUIBuiltins.is_reserved(name) \
			or _functions.has(name) or _actions.has(name):
		push_error("OpenUILibrary: component \"%s\" collides with a built-in, function, or action" % name)
		return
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


## Adds or replaces a custom @function (like lang-core's defineFunction).
## [param params] maps argument names, in positional order, to JSON schemas.
## [param fn] is `func(args: Dictionary) -> Variant`.
## [param returns] is an optional JSON schema for validating the return value.
func register_function(name: String, params: Dictionary, required: Array = [], description: String = "",
		fn: Callable = Callable(), returns: Variant = null) -> void:
	if name == "" or OpenUIBuiltins.is_builtin(name) or OpenUIBuiltins.is_reserved(name) \
			or _components.has(name) or _actions.has(name):
		push_error("OpenUILibrary: function \"%s\" collides with a built-in, component, or action" % name)
		return
	var params_schema := {
		"type": "object",
		"properties": params.duplicate(true),
		"required": required.duplicate(),
		"additionalProperties": false,
	}
	var returns_schema: Variant = (returns as Dictionary).duplicate(true) if returns is Dictionary else null
	_functions[name] = {
		"params": params_schema,
		"returns": returns_schema,
		"description": description,
		"fn": fn,
	}
	_parser = null


## Replaces the runtime handler for an already-registered custom @function.
func set_function_handler(name: String, fn: Callable) -> void:
	if _functions.has(name):
		_functions[name]["fn"] = fn


func remove_function(name: String) -> void:
	_functions.erase(name)
	_parser = null


func has_function(name: String) -> bool:
	return _functions.has(name)


func function_names() -> Array:
	return _functions.keys()


func get_function(name: String) -> Dictionary:
	return _functions.get(name, {})


## Map ready for OpenUIEvaluator.functions: name -> {"params", "returns"?, "fn"}.
func evaluator_functions() -> Dictionary:
	var out := {}
	for name in _functions:
		var f: Dictionary = _functions[name]
		var fn: Variant = f.get("fn")
		if fn is Callable and (fn as Callable).is_valid():
			var entry := {"params": f["params"], "fn": fn}
			if f["returns"] is Dictionary:
				entry["returns"] = f["returns"]
			out[name] = entry
	return out


## Adds or replaces a custom @action step (like lang-core's defineAction).
## [param params] maps argument names, in positional order, to JSON schemas.
func register_action(name: String, params: Dictionary, required: Array = [], description: String = "") -> void:
	if name == "" or OpenUIBuiltins.is_builtin(name) or OpenUIBuiltins.is_reserved(name) \
			or _components.has(name) or _functions.has(name):
		push_error("OpenUILibrary: action \"%s\" collides with a built-in, component, or function" % name)
		return
	var params_schema := {
		"type": "object",
		"properties": params.duplicate(true),
		"required": required.duplicate(),
		"additionalProperties": false,
	}
	_actions[name] = {"params": params_schema, "description": description}
	_parser = null


func remove_action(name: String) -> void:
	_actions.erase(name)
	_parser = null


func has_action(name: String) -> bool:
	return _actions.has(name)


func action_names() -> Array:
	return _actions.keys()


func get_action(name: String) -> Dictionary:
	return _actions.get(name, {})


## Map ready for OpenUIEvaluator.actions: name -> {"params", "description"}.
func evaluator_actions() -> Dictionary:
	var out := {}
	for name in _actions:
		var a: Dictionary = _actions[name]
		out[name] = {"params": a["params"], "description": a["description"]}
	return out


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
	var out := {"type": "object", "properties": props, "required": [], "additionalProperties": false, "$defs": defs}
	if not _functions.is_empty():
		var fns := {}
		for name in _functions:
			var f: Dictionary = _functions[name]
			var entry := {"description": f["description"], "params": (f["params"] as Dictionary).duplicate(true)}
			if f["returns"] is Dictionary:
				entry["returns"] = (f["returns"] as Dictionary).duplicate(true)
			fns[name] = entry
		out["functions"] = fns
	if not _actions.is_empty():
		var acts := {}
		for name in _actions:
			var a: Dictionary = _actions[name]
			var params_copy: Dictionary = (a["params"] as Dictionary).duplicate(true)
			acts[name] = {"description": a["description"], "params": params_copy}
			if not defs.has(name):
				defs[name] = {
					"type": "object",
					"properties": {"type": {"const": name}, "params": params_copy.duplicate(true)},
					"required": ["type", "params"],
					"additionalProperties": false,
				}
		out["actions"] = acts
	return out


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
	if not _components.has(name):
		return ""
	return _call_signature(name, _components[name]["schema"], reactive_props(name))


## Prompt signature of a custom function, e.g. `Percent(value: number, total: number) → string`.
func function_signature(name: String) -> String:
	if not _functions.has(name):
		return ""
	var f: Dictionary = _functions[name]
	var sig := _call_signature(name, f["params"])
	if f["returns"] is Dictionary:
		sig += " → " + _type_of(f["returns"])
	return sig


## Prompt signature of a custom action step, e.g. `CopyToClipboard(text: string)`.
func action_signature(name: String) -> String:
	if not _actions.has(name):
		return ""
	return _call_signature(name, _actions[name]["params"])


func _call_signature(name: String, schema: Dictionary, reactive: Dictionary = {}) -> String:
	var required: Array = schema["required"] if schema.get("required") is Array else []
	var params := PackedStringArray()
	var properties: Dictionary = schema["properties"] if schema.get("properties") is Dictionary else {}
	for prop in properties:
		var ps: Dictionary = properties[prop] if properties[prop] is Dictionary else {}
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
	if not _functions.is_empty():
		var fns := {}
		for name in _functions:
			fns[name] = {"signature": function_signature(name), "description": _functions[name]["description"]}
		spec["functions"] = fns
	if not _actions.is_empty():
		var acts := {}
		for name in _actions:
			acts[name] = {"signature": action_signature(name), "description": _actions[name]["description"]}
		spec["actions"] = acts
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
		var ref_name := (schema["$ref"] as String).get_file()
		if not _components.has(ref_name) and (_actions.has(ref_name) or ref_name == "OpenUrl" or ref_name == "ToAssistant"):
			return "@" + ref_name
		return ref_name
	if schema.get("anyOf") is Array:
		var names := PackedStringArray()
		for o in schema["anyOf"]:
			if o is Dictionary and not OpenUIValues.str_is(o.get("type"), "null"):
				names.append(_type_of(o))
		return " | ".join(names)
	if schema.has("const"):
		var c: Variant = schema["const"]
		return "\"%s\"" % c if c is String else OpenUIValues.to_js_string(c)
	if schema.get("enum") is Array:
		var vals := PackedStringArray()
		for v in schema["enum"]:
			vals.append("\"%s\"" % v if v is String else OpenUIValues.to_js_string(v))
		return " | ".join(vals)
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
		return "string"
	if OpenUIValues.str_is(type, "number") or OpenUIValues.str_is(type, "integer"):
		return "number"
	if OpenUIValues.str_is(type, "boolean"):
		return "boolean"
	if OpenUIValues.str_is(type, "object"):
		var props: Variant = schema.get("properties")
		if props is Dictionary and not props.is_empty():
			var required: Array = schema["required"] if schema.get("required") is Array else []
			var fields := PackedStringArray()
			for k in props:
				var fs: Dictionary = props[k] if props[k] is Dictionary else {}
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
