class_name OpenUIFieldRules
extends RefCounted
## Form field validation, a port of lang-core's utils/validation.ts.


static func validate(value: Variant, rules: Array) -> String:
	for rule in rules:
		var err := _check(rule.get("type", ""), value, rule.get("arg"))
		if err != "":
			return err
	return ""


static func is_empty(value: Variant) -> bool:
	if value == null or (value is String and value == ""):
		return true
	if value is Array and value.is_empty():
		return true
	if value is Dictionary:
		if value.has("value") and value.has("componentType"):
			return is_empty(value["value"])
		return value.is_empty()
	return false


static func _num(value: Variant) -> float:
	if OpenUIValues.is_number(value):
		return float(value)
	return OpenUIValues.js_string_to_number(OpenUIValues.to_js_string(value))


## JavaScript's parseFloat(String(value)): the longest leading decimal number,
## so a range value [10, 20] reads as 10, like lang-core's min and max rules.
static func _parse_float(value: Variant) -> float:
	if OpenUIValues.is_number(value):
		return float(value)
	var s := OpenUIValues.to_js_string(value).lstrip(" \t\n\r\f\v")
	var m := _FLOAT_RE.search(s)
	if m == null:
		return NAN
	var t := m.get_string()
	if t.ends_with("Infinity"):
		return -INF if t.begins_with("-") else INF
	return t.to_float()


static var _FLOAT_RE := RegEx.create_from_string("^[+-]?(Infinity|(\\d+\\.?\\d*|\\.\\d+)([eE][+-]?\\d+)?)")


static func _check(type: String, value: Variant, arg: Variant) -> String:
	match type:
		"required":
			if is_empty(value):
				return "This field is required"
			if value is Dictionary and not value.is_empty():
				var all_bool := true
				var any := false
				for v in value.values():
					if not v is bool:
						all_bool = false
					elif v:
						any = true
				if all_bool and not any:
					return "At least one option is required"
		"email":
			if is_empty(value):
				return ""
			var re := RegEx.create_from_string("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$")
			if not value is String or re.search(value) == null:
				return "Please enter a valid email"
		"url":
			if is_empty(value):
				return ""
			var re := RegEx.create_from_string("^[a-zA-Z][a-zA-Z0-9+.-]*:[^\\s]+$")
			if not value is String or re.search(value) == null:
				return "Please enter a valid URL"
		"numeric":
			if is_empty(value):
				return ""
			if OpenUIValues.is_number(value) and not is_nan(float(value)):
				return ""
			if value is String and not is_nan(_parse_float(value)) and value.strip_edges() != "":
				return ""
			return "Must be a number"
		"min":
			var n := _parse_float(value)
			if is_empty(value) or is_nan(n):
				return ""
			if n < _num(arg):
				return "Must be at least " + OpenUIValues.to_js_string(_num(arg))
		"max":
			var n := _parse_float(value)
			if is_empty(value) or is_nan(n):
				return ""
			if n > _num(arg):
				return "Must be no more than " + OpenUIValues.to_js_string(_num(arg))
		"minLength":
			if is_empty(value) or not value is String:
				return ""
			if (value as String).length() < _num(arg):
				return "Must be at least %s characters" % OpenUIValues.to_js_string(_num(arg))
		"maxLength":
			if is_empty(value) or not value is String:
				return ""
			if (value as String).length() > _num(arg):
				return "Must be no more than %s characters" % OpenUIValues.to_js_string(_num(arg))
		"pattern":
			if is_empty(value) or not value is String or not arg is String:
				return ""
			var re := RegEx.new()
			if re.compile(arg) != OK:
				return ""
			if re.search(value) == null:
				return "Invalid format"
	return ""
