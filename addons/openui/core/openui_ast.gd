class_name OpenUIAst
extends RefCounted
## AST node helpers. Nodes are Dictionaries keyed by "k", mirroring lang-core's
## ASTNode union: Comp, Str, Num, Bool, Null, Arr, Obj, Ref, Ph, StateRef,
## RuntimeRef, BinOp, UnaryOp, Ternary, Member, Index and Assign.


## Calls `visit` on `node` and every node below it, parents first.
static func walk(node: Dictionary, visit: Callable) -> void:
	visit.call(node)
	match node["k"]:
		"Comp":
			for a in node["args"]:
				walk(a, visit)
			if node.has("mappedProps"):
				for v in node["mappedProps"].values():
					walk(v, visit)
		"Arr":
			for e in node["els"]:
				walk(e, visit)
		"Obj":
			for entry in node["entries"]:
				walk(entry[1], visit)
		"BinOp":
			walk(node["left"], visit)
			walk(node["right"], visit)
		"UnaryOp":
			walk(node["operand"], visit)
		"Ternary":
			walk(node["cond"], visit)
			walk(node["then"], visit)
			walk(node["else"], visit)
		"Member":
			walk(node["obj"], visit)
		"Index":
			walk(node["obj"], visit)
			walk(node["index"], visit)
		"Assign":
			walk(node["value"], visit)


## Returns [value] when the node is a pure literal (no refs or calls), else [].
static func literal_value(node: Dictionary) -> Array:
	match node["k"]:
		"Str", "Num", "Bool":
			return [node["v"]]
		"Null":
			return [null]
		"Arr":
			var out: Array = []
			for e in node["els"]:
				var lit := literal_value(e)
				if lit.is_empty():
					return []
				out.append(lit[0])
			return [out]
		"Obj":
			var obj := {}
			for entry in node["entries"]:
				var lit := literal_value(entry[1])
				if lit.is_empty():
					return []
				obj[entry[0]] = lit[0]
			return [obj]
	return []


## Turns a plain value back into a literal AST node.
static func to_literal(value: Variant) -> Dictionary:
	match typeof(value):
		TYPE_NIL:
			return {"k": "Null"}
		TYPE_STRING, TYPE_STRING_NAME:
			return {"k": "Str", "v": String(value)}
		TYPE_INT, TYPE_FLOAT:
			return {"k": "Num", "v": float(value)}
		TYPE_BOOL:
			return {"k": "Bool", "v": value}
		TYPE_ARRAY:
			var els: Array = []
			for v in value:
				els.append(to_literal(v))
			return {"k": "Arr", "els": els}
		TYPE_DICTIONARY:
			var entries: Array = []
			for key in value:
				entries.append([String(key), to_literal(value[key])])
			return {"k": "Obj", "entries": entries}
	return {"k": "Null"}


## A component call that renders (not a builtin, @function or Query/Mutation).
static func is_component_call(node: Variant) -> bool:
	return node is Dictionary and OpenUIValues.str_is(node.get("k"), "Comp") \
		and not node.get("fn", false) \
		and not OpenUIBuiltins.is_builtin(node["name"]) \
		and not OpenUIBuiltins.is_reserved(node["name"])
