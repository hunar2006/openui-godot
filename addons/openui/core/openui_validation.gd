class_name OpenUIValidation
extends RefCounted
## Schema validation of component arguments, ported from lang-core's
## validation.ts. Values that do not fit a slot are replaced by the slot's
## default, dropped when optional, or make the whole component invalid when
## required. Every problem is recorded as a structured error.

const MAX_DEPTH := 64

## Marks a value that failed validation.
static var INVALID: RefCounted = RefCounted.new()
## Marks "no value" (JavaScript undefined), distinct from null.
static var UNDEFINED: RefCounted = RefCounted.new()


static func is_invalid(v: Variant) -> bool:
	return v is RefCounted and is_same(v, INVALID)


static func is_undefined(v: Variant) -> bool:
	return v is RefCounted and is_same(v, UNDEFINED)


## Identity for containers, value equality for primitives (JavaScript ===).
static func same(a: Variant, b: Variant) -> bool:
	if a is Object or b is Object:
		return a is Object and b is Object and is_same(a, b)
	return OpenUIValues.strict_equals(a, b)


static func schema_default(property: Variant) -> Variant:
	if property is Dictionary and property.has("default"):
		return property["default"]
	return UNDEFINED


static func _ref_name(s: Dictionary) -> Variant:
	var r: Variant = s.get("$ref")
	if r is String and r != "":
		var rs: String = r
		var name := rs.get_slice("/", rs.get_slice_count("/") - 1)
		return name if name != "" else null
	return null


static func _is_composite(s: Dictionary) -> bool:
	return s.has("$ref") or s.has("anyOf") or s.has("oneOf") or s.has("allOf")


## Returns {"expected": "string"|"number"|"boolean"} or {"enum": [...]} or {}.
static func scalar_info(s: Dictionary) -> Dictionary:
	if s.get("enum") is Array:
		return {"enum": s["enum"]}
	if s.has("const"):
		return {"enum": [s["const"]]}
	match s.get("type"):
		"string":
			return {"expected": "string"}
		"number", "integer":
			return {"expected": "number"}
		"boolean":
			return {"expected": "boolean"}
	return {}


static func js_type(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "object"
		TYPE_BOOL:
			return "boolean"
		TYPE_INT, TYPE_FLOAT:
			return "number"
		TYPE_STRING, TYPE_STRING_NAME:
			return "string"
		TYPE_ARRAY:
			return "array"
	return "object"


static func _typeof(v: Variant) -> String:
	var t := js_type(v)
	return "object" if t == "array" else t


static func type_from_schema(property: Variant) -> Variant:
	if not (property is Dictionary):
		return null
	var ref: Variant = _ref_name(property)
	if ref != null:
		return ref
	var info := scalar_info(property)
	if info.has("enum"):
		var parts: PackedStringArray = []
		for v in info["enum"]:
			parts.append(JSON.stringify(v))
		return "|".join(parts)
	if info.has("expected"):
		return info["expected"]
	return property["type"] if property.get("type") is String else null


## "Name(a*: string, b: number)" as used in error messages.
static func params_signature(component: String, params: Array) -> String:
	var parts: PackedStringArray = []
	for p in params:
		var type: Variant = type_from_schema(p.get("schema"))
		var marked: String = p["name"] + ("*" if p["required"] else "")
		parts.append("%s: %s" % [marked, type] if type != null else marked)
	return "%s(%s)" % [component, ", ".join(parts)]


static func _enum_has(values: Array, v: Variant) -> bool:
	for e in values:
		if OpenUIValues.strict_equals(e, v):
			return true
	return false


static func _mismatch(value: Variant, info: Dictionary) -> Dictionary:
	var actual := _typeof(value)
	if info.has("enum"):
		if not (actual in ["string", "number", "boolean"]):
			return {}
		if _enum_has(info["enum"], value):
			return {}
		var parts: PackedStringArray = []
		for v in info["enum"]:
			parts.append(JSON.stringify(v))
		return {"expected": "one of [%s]" % ", ".join(parts), "actual": JSON.stringify(value)}
	if info.has("expected") and info["expected"] != actual:
		return {"expected": info["expected"], "actual": js_type(value)}
	return {}


# ---------------------------------------------------------------------------
# Errors
# ---------------------------------------------------------------------------

static func _message(component: String, path: String, issue: Dictionary) -> String:
	var sig: String = (" — signature: " + issue["signature"]) if issue.get("signature") is String else ""
	match issue["code"]:
		"type-mismatch":
			return "field \"%s\" expects %s but got %s" % [path, issue["expected"], issue["actual"]]
		"missing-required":
			return "missing required field \"%s\"%s" % [path, sig]
		"null-required":
			return "required field \"%s\" cannot be null%s" % [path, sig]
		"unknown-component":
			var avail: Variant = issue.get("available")
			var tail := ". Available components: " + ", ".join(avail) if avail is Array and not avail.is_empty() else ""
			return "Unknown component \"%s\" — not found in catalog or builtins%s" % [component, tail]
		"inline-reserved":
			return "%s() must be declared as a top-level statement, not used inline as a value" % component
		"excess-args":
			var declared: int = issue["declared"]
			var got: int = issue["got"]
			return "%s takes %d arg(s), got %d (%d excess dropped)" % [component, declared, got, got - declared]
		"unknown-function":
			return "Unknown function \"@%s\": not a built-in or action step. The call evaluates to null" % component
		"query-cycle":
			return "Queries %s read each other's results, so none of them can run first. They do not run" % ", ".join(issue["cycle"])
		"no-root":
			if issue["reason"] == "not-component":
				return "root does not evaluate to a component"
			if issue["reason"] == "fallback":
				return "No root statement. Rendering the first statement that calls the root component %s" % component
			if component != "":
				return "No root statement, and no statement calls the root component %s" % component
			return "No root statement"
	return ""


static func push_issue(ctx: OpenUIMaterializeContext, component: String, path: String, issue: Dictionary) -> void:
	var err := {
		"code": issue["code"],
		"component": component,
		"path": path,
		"message": _message(component, path, issue),
	}
	if ctx.current_statement_id != null:
		err["statementId"] = ctx.current_statement_id
	if issue["code"] == "no-root" and issue.get("reason") == "fallback":
		err["severity"] = "warning"
	ctx.errors.append(err)


static func resolve_invalid(required: bool, default_value: Variant) -> Variant:
	if not is_undefined(default_value):
		return default_value
	return INVALID if required else UNDEFINED


# ---------------------------------------------------------------------------
# Validation
# ---------------------------------------------------------------------------

static func _slot_ref_names(s: Dictionary) -> Array:
	var opts: Variant = s.get("anyOf")
	if not (opts is Array):
		opts = s.get("oneOf")
	if not (opts is Array):
		opts = [s]
	var names: Array = []
	for o in opts:
		names.append(_ref_name(o) if o is Dictionary else null)
	return names


static func _only_component_slot(s: Dictionary, ctx: OpenUIMaterializeContext) -> bool:
	var names := _slot_ref_names(s)
	if names.is_empty():
		return false
	for n in names:
		if n == null or not ctx.has_component(n):
			return false
	return true


static func validate(value: Variant, schema: Variant, component: String, path: String, ctx: OpenUIMaterializeContext, depth: int = 0) -> Variant:
	if depth >= MAX_DEPTH or not (schema is Dictionary):
		return value
	var s: Dictionary = schema
	if value == null:
		return value
	if OpenUIValues.is_ast(value):
		return value
	if OpenUIValues.is_element(value):
		if _is_composite(s):
			return value
		if s.get("type") is String or s.get("enum") is Array or s.has("const"):
			push_issue(ctx, component, path, {
				"code": "type-mismatch",
				"expected": s["type"] if s.get("type") is String else "a literal value",
				"actual": "component \"%s\"" % value["typeName"],
			})
			return INVALID
		return value
	if _is_composite(s):
		if not _only_component_slot(s, ctx):
			return value
		var names: PackedStringArray = []
		for n in _slot_ref_names(s):
			names.append(str(n))
		var actual := "array" if value is Array else ("plain object" if value is Dictionary else _typeof(value))
		push_issue(ctx, component, path, {"code": "type-mismatch", "expected": " | ".join(names), "actual": actual})
		return INVALID
	var type: Variant = s.get("type")
	if OpenUIValues.str_is(type, "object"):
		return _validate_object(value, s, component, path, ctx, depth)
	if OpenUIValues.str_is(type, "array"):
		return _validate_array(value, s, component, path, ctx, depth)
	var info := scalar_info(s)
	if info.is_empty():
		return value
	if info.has("enum") and ctx.partial:
		return value
	var mm := _mismatch(value, info)
	if not mm.is_empty():
		push_issue(ctx, component, path, {"code": "type-mismatch", "expected": mm["expected"], "actual": mm["actual"]})
		return INVALID
	return value


static func _validate_object(value: Variant, s: Dictionary, component: String, path: String, ctx: OpenUIMaterializeContext, depth: int = 0) -> Variant:
	if not (value is Dictionary):
		push_issue(ctx, component, path, {"code": "type-mismatch", "expected": "object", "actual": js_type(value)})
		return INVALID
	var obj: Dictionary = value
	var out: Variant = null
	var props: Dictionary = s["properties"] if s.get("properties") is Dictionary else {}
	var required: Array = s["required"] if s.get("required") is Array else []
	var invalid := false
	if not ctx.partial:
		for key in required:
			if not (key is String):
				continue
			var present: bool = obj.has(key)
			if not present or obj[key] == null:
				var fallback: Variant = schema_default(props.get(key))
				if not is_undefined(fallback):
					if out == null:
						out = obj.duplicate()
					out[key] = fallback
					continue
				push_issue(ctx, component, "%s/%s" % [path, key], {"code": "null-required" if present else "missing-required"})
				invalid = true
	for key in props:
		if not obj.has(key):
			continue
		var sub: Variant = props[key]
		var next: Variant = validate(obj[key], sub, component, "%s/%s" % [path, key], ctx, depth + 1)
		if is_invalid(next):
			next = resolve_invalid(required.has(key), schema_default(sub))
			if is_invalid(next):
				invalid = true
				continue
		if same(next, obj[key]):
			continue
		if out == null:
			out = obj.duplicate()
		if is_undefined(next):
			out.erase(key)
		else:
			out[key] = next
	if invalid:
		return INVALID
	return out if out != null else obj


static func _validate_array(value: Variant, s: Dictionary, component: String, path: String, ctx: OpenUIMaterializeContext, depth: int = 0) -> Variant:
	if not (value is Array):
		push_issue(ctx, component, path, {"code": "type-mismatch", "expected": "array", "actual": js_type(value)})
		return INVALID
	var items: Variant = s.get("items")
	if not (items is Dictionary):
		return value
	var out: Variant = null
	for i in value.size():
		var next: Variant = validate(value[i], items, component, "%s/%d" % [path, i], ctx, depth + 1)
		if not same(next, value[i]) and out == null:
			out = value.slice(0, i)
		if out != null and not is_invalid(next):
			out.append(next)
	return out if out != null else value
