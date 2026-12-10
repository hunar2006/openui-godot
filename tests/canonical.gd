class_name OpenUICanonical
extends RefCounted
## Canonical text form of a parse result, byte identical to tools/canonical.mjs.
## Used to compare the GDScript parser with the lang-core reference.


static func encode(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if v else "false"
		TYPE_INT:
			return str(v)
		TYPE_FLOAT:
			if is_nan(v):
				return "NaN"
			return OpenUIValues.format_number(v)
		TYPE_STRING, TYPE_STRING_NAME:
			return _quote(String(v))
		TYPE_ARRAY:
			var parts := PackedStringArray()
			for item in v:
				parts.append("null" if item is Object else encode(item))
			return "[" + ",".join(parts) + "]"
		TYPE_DICTIONARY:
			var keys: Array = []
			for k in v.keys():
				if v[k] is Object or v[k] is Callable:
					continue
				keys.append(String(k))
			keys.sort()
			var parts := PackedStringArray()
			for k in keys:
				parts.append(_quote(k) + ":" + encode(v[k]))
			return "{" + ",".join(parts) + "}"
	return "null"


static func _quote(s: String) -> String:
	var out := "\""
	for i in s.length():
		var c := s.unicode_at(i)
		if c == 92:
			out += "\\\\"
		elif c == 34:
			out += "\\\""
		elif c == 10:
			out += "\\n"
		elif c < 32:
			out += "\\u00" + ("%02x" % c)
		else:
			out += String.chr(c)
	return out + "\""
