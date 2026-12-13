class_name OpenUIBuiltins
extends RefCounted
## Built in @functions, action steps and reserved calls of OpenUI Lang, with
## the same names, parameter order and semantics as lang-core's builtins.ts.

## Step name -> action step type, as emitted in action plans.
const ACTION_STEPS := {
	"Run": "run",
	"ToAssistant": "continue_conversation",
	"OpenUrl": "open_url",
	"Set": "set",
	"Reset": "reset",
}

const RESERVED_CALLS := {"Query": "Query", "Mutation": "Mutation"}

## name -> [kind, params, lazy]. Order matters: it is the prompt order.
const _DEFS := [
	["Count", "function", ["array"], false],
	["First", "function", ["array"], false],
	["Last", "function", ["array"], false],
	["Sum", "function", ["numbers"], false],
	["Avg", "function", ["numbers"], false],
	["Min", "function", ["numbers"], false],
	["Max", "function", ["numbers"], false],
	["Sort", "function", ["array", "field", "direction"], false],
	["Filter", "function", ["array", "field", "operator", "value"], false],
	["Round", "function", ["number", "decimals"], false],
	["Abs", "function", ["number"], false],
	["Floor", "function", ["number"], false],
	["Ceil", "function", ["number"], false],
	["Each", "function", ["array", "varName", "template"], true],
	["Run", "action", ["ref"], true],
	["ToAssistant", "action", ["message", "context"], false],
	["OpenUrl", "action", ["url"], false],
	["Set", "action", ["variable", "value"], true],
	["Reset", "action", ["variable"], true],
]

## Prompt lines for the built in functions (signature and description), as
## lang-core renders them in the "Built-in Functions" prompt section.
const FUNCTION_PROMPT_LINES := [
	"@Count(array: any[]) → number — Returns array length",
	"@First(array: any[]) → any — Returns first element of array",
	"@Last(array: any[]) → any — Returns last element of array",
	"@Sum(numbers: number[]) → number — Sum of numeric array",
	"@Avg(numbers: number[]) → number — Average of numeric array",
	"@Min(numbers: number[]) → number — Minimum value in array",
	"@Max(numbers: number[]) → number — Maximum value in array",
	"@Sort(array: any[], field: string, direction?: \"asc\" | \"desc\") → any[] — Sort array by field. Direction: \"asc\" (default) or \"desc\"",
	"@Filter(array: any[], field: string, operator: \"==\" | \"!=\" | \">\" | \"<\" | \">=\" | \"<=\" | \"contains\", value: any) → any[] — Filter array by field value",
	"@Round(number: number | number[], decimals?: number) → number | number[] — Round to N decimal places (default 0)",
	"@Abs(number: number | number[]) → number | number[] — Absolute value",
	"@Floor(number: number | number[]) → number | number[] — Round down to nearest integer",
	"@Ceil(number: number | number[]) → number | number[] — Round up to nearest integer",
	"@Each(array: any[], varName: string, template: any) — Evaluate template for each element. varName is the loop variable — use it ONLY inside the template expression (inline). Do NOT create a separate statement for the template.",
]

## Prompt lines for the built in action steps, keyed by step name.
const STEP_PROMPT_LINES := {
	"Run": "@Run(ref: Query | Mutation) — Execute a Mutation or re-fetch a Query (ref must be a declared Query/Mutation)",
	"ToAssistant": "@ToAssistant(message: string, context?: any) — Send a message to the assistant (for conversational buttons like \"Tell me more\", \"Explain this\"). The optional context is any value (object, array, string, number) passed to the assistant as hidden data, e.g. @ToAssistant(\"Show details\", {orderId: 42})",
	"OpenUrl": "@OpenUrl(url: string) — Navigate to a URL",
	"Set": "@Set(variable: $variable, value: any) — Set a $variable to a specific value",
	"Reset": "@Reset(variable: $variable) — Reset $variables to their declared defaults; pass several to reset each (e.g. @Reset($title, $priority) restores $title=\"\" and $priority=\"medium\")",
}

static var _calls: Dictionary = {}


## Call definitions for every builtin: name -> {kind, params, builtin, lazy}.
static func calls() -> Dictionary:
	if _calls.is_empty():
		for d in _DEFS:
			var params: Array = []
			for p in d[2]:
				params.append({"name": p, "required": false})
			_calls[d[0]] = {"kind": d[1], "params": params, "builtin": true, "lazy": d[3]}
		_calls["Action"] = {
			"kind": "action", "params": [{"name": "steps", "required": true}],
			"builtin": true, "lazy": true,
		}
	return _calls


static func is_builtin(name: String) -> bool:
	return calls().has(name)


static func is_reserved(name: String) -> bool:
	return RESERVED_CALLS.has(name)


static func is_step(name: String, custom_actions: Dictionary = {}) -> bool:
	var def: Variant = calls().get(name)
	return (def != null and def["kind"] == "action") or custom_actions.has(name)


# ---------------------------------------------------------------------------
# Function implementations (JavaScript number semantics)
# ---------------------------------------------------------------------------

static func call_function(name: String, args: Dictionary) -> Variant:
	match name:
		"Count":
			return float(args.get("array").size()) if args.get("array") is Array else 0.0
		"First":
			var a: Variant = args.get("array")
			return a[0] if a is Array and not a.is_empty() else null
		"Last":
			var a: Variant = args.get("array")
			return a[-1] if a is Array and not a.is_empty() else null
		"Sum":
			var a: Variant = args.get("numbers")
			return _sum(a) if a is Array else 0.0
		"Avg":
			var a: Variant = args.get("numbers")
			return _sum(a) / a.size() if a is Array and not a.is_empty() else 0.0
		"Min", "Max":
			var a: Variant = args.get("numbers")
			if not (a is Array) or a.is_empty():
				return 0.0
			var acc := to_number(a[0])
			for v in a:
				acc = minf(acc, to_number(v)) if name == "Min" else maxf(acc, to_number(v))
			return acc
		"Sort":
			return _sort(args.get("array"), args.get("field"), args.get("direction"))
		"Filter":
			return _filter(args.get("array"), args.get("field"), args.get("operator"), args.get("value"))
		"Round":
			var d := to_number(args.get("decimals")) if args.get("decimals") != null else 0.0
			var factor := pow(10.0, d)
			return _elementwise(args.get("number"), func(x: float) -> float:
				if is_nan(x) or is_inf(x):
					return x
				if is_nan(factor):
					return NAN
				if factor == 0.0:
					return 0.0
				if is_inf(factor):
					return x
				return js_round(x * factor) / factor)
		"Abs":
			return _elementwise(args.get("number"), func(x: float) -> float: return absf(x))
		"Floor":
			return _elementwise(args.get("number"), func(x: float) -> float: return floorf(x))
		"Ceil":
			return _elementwise(args.get("number"), func(x: float) -> float: return ceilf(x))
	return null


## JavaScript's Math.round: halves round toward +infinity.
static func js_round(x: float) -> float:
	return floorf(x + 0.5)


static func _sum(a: Array) -> float:
	var total := 0.0
	for v in a:
		total += to_number(v)
	return total


const _MAX_ELEMENTWISE_DEPTH := 64


static func _elementwise(value: Variant, fn: Callable, depth: int = 0) -> Variant:
	if value is Array:
		if depth >= _MAX_ELEMENTWISE_DEPTH:
			return []
		var out: Array = []
		for item in value:
			out.append(_elementwise(item, fn, depth + 1))
		return out
	return fn.call(to_number(value))


## Coerces a value to a number like lang-core's toNumber (not JavaScript's
## Number(): null, arrays and objects become 0).
static func to_number(v: Variant) -> float:
	match typeof(v):
		TYPE_FLOAT:
			return v
		TYPE_INT:
			return float(v)
		TYPE_BOOL:
			return 1.0 if v else 0.0
		TYPE_STRING, TYPE_STRING_NAME:
			var n: Variant = OpenUIValues.js_string_to_number(String(v))
			return 0.0 if is_nan(n) else n
	return 0.0


static func resolve_field(obj: Variant, path: String) -> Variant:
	if path == "" or obj == null:
		return null
	var cur: Variant = obj
	for part in path.split("."):
		if cur == null:
			return null
		cur = OpenUIValues.get_member(cur, part)
	return cur


static func _is_numeric(v: Variant) -> bool:
	if v is float or v is int:
		return true
	return v is String and v != "" and not is_nan(OpenUIValues.js_string_to_number(v))


static func _sort(array: Variant, field: Variant, direction: Variant) -> Variant:
	if not (array is Array):
		return array
	var f := "" if field == null else OpenUIValues.to_js_string(field)
	var desc := ("asc" if direction == null else OpenUIValues.to_js_string(direction)) == "desc"
	var copy: Array = array.duplicate()
	# Stable insertion sort; Array.sort_custom is not stable.
	for i in range(1, copy.size()):
		var item: Variant = copy[i]
		var j := i - 1
		while j >= 0 and _compare(copy[j], item, f, desc) > 0:
			copy[j + 1] = copy[j]
			j -= 1
		copy[j + 1] = item
	return copy


static func _compare(a: Variant, b: Variant, f: String, desc: bool) -> float:
	var av: Variant = resolve_field(a, f) if f != "" else a
	var bv: Variant = resolve_field(b, f) if f != "" else b
	var r: float
	if _is_numeric(av) and _is_numeric(bv):
		r = to_number(av) - to_number(bv)
	else:
		var sa := "" if av == null else OpenUIValues.to_js_string(av)
		var sb := "" if bv == null else OpenUIValues.to_js_string(bv)
		r = float(sa.nocasecmp_to(sb))
		if r == 0:
			r = -float(sa.casecmp_to(sb))
	return -r if desc else r


static func _filter(array: Variant, field: Variant, op: Variant, value: Variant) -> Array:
	if not (array is Array):
		return []
	var f := "" if field == null else OpenUIValues.to_js_string(field)
	var o := "==" if op == null else OpenUIValues.to_js_string(op)
	var out: Array = []
	for item in array:
		var v: Variant = resolve_field(item, f) if f != "" else item
		var keep := false
		match o:
			"==": keep = OpenUIValues.loose_equals(v, value)
			"!=": keep = not OpenUIValues.loose_equals(v, value)
			">": keep = to_number(v) > to_number(value)
			"<": keep = to_number(v) < to_number(value)
			">=": keep = to_number(v) >= to_number(value)
			"<=": keep = to_number(v) <= to_number(value)
			"contains":
				var hay := "" if v == null else OpenUIValues.to_js_string(v)
				keep = hay.contains("" if value == null else OpenUIValues.to_js_string(value))
		if keep:
			out.append(item)
	return out
