class_name OpenUIValues
extends RefCounted
## Value helpers shared by the parser, evaluator and renderer.
##
## OpenUI values are plain Variants: null, bool, float, String, Array and
## Dictionary. Parsed component calls are "element" Dictionaries with the same
## keys lang-core uses ({"type": "element", "typeName", "props", "partial",
## "hasDynamicProps", "componentId", "statementId"}), and expressions that need
## runtime state stay as AST Dictionaries ({"k": "BinOp", ...}). The helpers
## below give JavaScript semantics where OpenUI depends on them (truthiness,
## loose equality, number formatting), and never compare mismatched Variant
## types with `==`, which is a runtime error in GDScript.

const AST_KINDS := {
	"Comp": true, "Ref": true, "StateRef": true, "RuntimeRef": true, "BinOp": true,
	"UnaryOp": true, "Ternary": true, "Member": true, "Index": true, "Assign": true,
	"Str": true, "Num": true, "Bool": true, "Null": true, "Arr": true, "Obj": true, "Ph": true,
}

const RUNTIME_KINDS := {
	"StateRef": true, "RuntimeRef": true, "BinOp": true, "UnaryOp": true,
	"Ternary": true, "Member": true, "Index": true, "Assign": true,
}


static func is_ast(v: Variant) -> bool:
	return v is Dictionary and v.get("k") is String and AST_KINDS.has(v["k"])


static func is_runtime_expr(v: Variant) -> bool:
	return v is Dictionary and v.get("k") is String and RUNTIME_KINDS.has(v["k"])


static func is_element(v: Variant) -> bool:
	return v is Dictionary and str_is(v.get("type"), "element") \
		and v.get("typeName") is String and v.get("props") is Dictionary \
		and v.get("partial") is bool


static func is_action_plan(v: Variant) -> bool:
	return v is Dictionary and v.get("steps") is Array


static func is_reactive_assign(v: Variant) -> bool:
	return v is Dictionary and str_is(v.get("__reactive"), "assign") and v.get("target") is String


## True when `v` is a String equal to `s` (safe for any Variant).
static func str_is(v: Variant, s: String) -> bool:
	return (v is String or v is StringName) and String(v) == s


static func is_number(v: Variant) -> bool:
	return v is float or v is int


## JavaScript truthiness.
static func truthy(v: Variant) -> bool:
	match typeof(v):
		TYPE_NIL:
			return false
		TYPE_BOOL:
			return v
		TYPE_INT:
			return v != 0
		TYPE_FLOAT:
			return v != 0.0 and not is_nan(v)
		TYPE_STRING, TYPE_STRING_NAME:
			return String(v) != ""
	return true


## Strict equality for primitives, identity for containers (JavaScript ===).
static func strict_equals(a: Variant, b: Variant) -> bool:
	if a == null or b == null:
		return a == null and b == null
	if is_number(a) and is_number(b):
		return float(a) == float(b)
	if (a is String or a is StringName) and (b is String or b is StringName):
		return String(a) == String(b)
	if a is bool and b is bool:
		return a == b
	if typeof(a) != typeof(b):
		return false
	return is_same(a, b)


## JavaScript loose equality (==), as used by OpenUI's == operator.
static func loose_equals(a: Variant, b: Variant) -> bool:
	if a == null or b == null:
		return a == null and b == null
	var a_obj := a is Array or a is Dictionary
	var b_obj := b is Array or b is Dictionary
	if a_obj and b_obj:
		return is_same(a, b)
	if a_obj:
		return loose_equals(to_js_string(a), b)
	if b_obj:
		return loose_equals(a, to_js_string(b))
	if a is bool:
		return loose_equals(1.0 if a else 0.0, b)
	if b is bool:
		return loose_equals(a, 1.0 if b else 0.0)
	if is_number(a) and is_number(b):
		return float(a) == float(b)
	var a_str := a is String or a is StringName
	var b_str := b is String or b is StringName
	if is_number(a) and b_str:
		return float(a) == js_string_to_number(String(b))
	if is_number(b) and a_str:
		return js_string_to_number(String(a)) == float(b)
	if a_str and b_str:
		return String(a) == String(b)
	if typeof(a) != typeof(b):
		return false
	return is_same(a, b)


## JavaScript Number(string). Returns NAN when the text is not a number.
static func js_string_to_number(s: String) -> float:
	var t := s.strip_edges()
	if t == "":
		return 0.0
	if t == "Infinity" or t == "+Infinity":
		return INF
	if t == "-Infinity":
		return -INF
	if t.length() > 2 and t[0] == "0" and (t[1] == "x" or t[1] == "X"):
		var hex := t.substr(2)
		for ch in hex:
			if not "0123456789abcdefABCDEF".contains(ch):
				return NAN
		return float(hex.hex_to_int())
	var re := _number_regex()
	if re.search(t) == null:
		return NAN
	return t.to_float()


static var _num_re: RegEx


static func _number_regex() -> RegEx:
	if _num_re == null:
		_num_re = RegEx.create_from_string("^[+-]?(\\d+\\.?\\d*|\\.\\d+)([eE][+-]?\\d+)?$")
	return _num_re


const _MAX_STRING_DEPTH := 32


## JavaScript String(value).
static func to_js_string(v: Variant, depth: int = 0) -> String:
	match typeof(v):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if v else "false"
		TYPE_INT, TYPE_FLOAT:
			return format_number(float(v))
		TYPE_STRING, TYPE_STRING_NAME:
			return String(v)
		TYPE_ARRAY:
			if depth >= _MAX_STRING_DEPTH:
				return ""
			var parts: PackedStringArray = []
			for item in v:
				parts.append("" if item == null else to_js_string(item, depth + 1))
			return ",".join(parts)
	return "[object Object]"


## Formats a number the way JavaScript prints it: integers without ".0" and
## the shortest decimal that round trips.
static func format_number(x: float) -> String:
	if is_nan(x):
		return "NaN"
	if is_inf(x):
		return "Infinity" if x > 0 else "-Infinity"
	if x == floorf(x) and absf(x) < 1e21:
		return "%d" % int(x) if absf(x) < 9.0e18 else String.num(x, 0)
	for digits in range(1, 18):
		var s := String.num(x, digits)
		if s.to_float() == x:
			return s
	return String.num(x, 17)


## Text shown to a user for any value (null and missing render as "").
static func display(v: Variant) -> String:
	if v == null:
		return ""
	if v is Dictionary:
		return JSON.stringify(v)
	return to_js_string(v)


## JavaScript obj[key] for plain data. Missing members are null.
static func get_member(obj: Variant, key: String) -> Variant:
	if obj is Dictionary:
		return obj.get(key)
	if obj is Array:
		if key == "length":
			return float(obj.size())
		if key.is_valid_int():
			var i := key.to_int()
			if i >= 0 and i < obj.size() and str(i) == key:
				return obj[i]
		return null
	if obj is String or obj is StringName:
		var s := String(obj)
		if key == "length":
			return float(s.length())
		if key.is_valid_int():
			var i := key.to_int()
			if i >= 0 and i < s.length() and str(i) == key:
				return s[i]
	return null


## Deep copy of a value tree (Arrays and Dictionaries).
static func deep_copy(v: Variant) -> Variant:
	if v is Array or v is Dictionary:
		return v.duplicate(true)
	return v
