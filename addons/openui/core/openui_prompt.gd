class_name OpenUIPrompt
extends RefCounted
## System prompt generator, a line for line port of lang-core's generatePrompt().
##
## `spec` is a Dictionary with the same keys as lang-core's PromptSpec:
## root, components ({name: {signature, description}}), componentGroups,
## functions, actions, tools, editMode, inlineMode, toolCalls, bindings,
## builtinFunctions, preamble, examples, toolExamples, additionalRules.
## OpenUILibrary.prompt() builds the spec from the library for you.

const PREAMBLE := "You are an AI assistant that responds using openui-lang, a declarative UI language. Your ENTIRE response must be valid openui-lang code — no markdown, no explanations, just openui-lang."
const ACTION_HEADER := "## Action — Button Behavior"
const STEP_ORDER := ["Run", "ToAssistant", "OpenUrl", "Set", "Reset"]

static var _restricted_re: RegEx


static func generate(spec: Dictionary) -> String:
	var root_name: String = spec["root"] if spec.get("root") is String else "Root"
	var tools: Array = spec["tools"] if spec.get("tools") is Array else []
	var has_tools := not tools.is_empty()
	var tool_calls: bool = spec["toolCalls"] if spec.get("toolCalls") is bool else has_tools
	var bindings: bool = spec["bindings"] if spec.get("bindings") is bool else tool_calls
	var supports_expressions := tool_calls or bindings
	var components: Dictionary = spec["components"] if spec.get("components") is Dictionary else {}

	var uses_action_expression := false
	for c in components.values():
		if not (c is Dictionary):
			continue
		var sig: String = c["signature"] if c.get("signature") is String else ""
		if sig.contains("ActionExpression") or _restricted_slot(sig):
			uses_action_expression = true
			break

	var parts := PackedStringArray()
	parts.append(spec["preamble"] if spec.get("preamble") is String else PREAMBLE)
	parts.append("")
	parts.append(_syntax_rules(root_name, supports_expressions, bindings))
	parts.append("")
	parts.append(_component_signatures(spec, tool_calls, bindings, uses_action_expression))

	var custom_functions := PackedStringArray()
	var functions_map: Dictionary = spec["functions"] if spec.get("functions") is Dictionary else {}
	for f in functions_map.values():
		if f is Dictionary and f.get("signature") is String:
			custom_functions.append(_function_line(f))
	var list_builtins: bool = spec["builtinFunctions"] if spec.get("builtinFunctions") is bool else supports_expressions
	if list_builtins:
		parts.append("")
		parts.append(_builtin_functions_section(custom_functions, tool_calls))
	elif not custom_functions.is_empty():
		parts.append("")
		parts.append("## Built-in Functions\n\n" + "\n".join(custom_functions))

	if tool_calls:
		parts.append("")
		parts.append(_QUERY_SECTION)
		parts.append("")
		parts.append(_MUTATION_SECTION)

	var custom_actions := PackedStringArray()
	var actions_map: Dictionary = spec["actions"] if spec.get("actions") is Dictionary else {}
	for a in actions_map.values():
		if a is Dictionary and a.get("signature") is String:
			custom_actions.append("- " + _function_line(a))
	if uses_action_expression:
		parts.append("")
		parts.append(_action_section(tool_calls, bindings, custom_actions))
	elif not custom_actions.is_empty():
		parts.append("")
		parts.append(ACTION_HEADER + "\n\nPass one step, or Action([...]) with several steps, as a button's action.\n\nAvailable steps:\n" + "\n".join(custom_actions))

	if tool_calls and bindings:
		parts.append("")
		parts.append(_FILTERS_SECTION)
	if tool_calls:
		parts.append("")
		parts.append(_WORKFLOW_SECTION)
	if has_tools:
		parts.append("")
		parts.append(_tools_section(tools))

	parts.append("")
	parts.append(_streaming_rules(root_name, supports_expressions, tool_calls))

	var examples: Array = []
	if spec.get("examples") is Array:
		examples.append_array(spec["examples"])
	if spec.get("toolExamples") is Array:
		examples.append_array(spec["toolExamples"])
	if not examples.is_empty():
		parts.append("")
		parts.append("## Examples")
		parts.append("")
		for ex in examples:
			if ex is String:
				parts.append(ex)
				parts.append("")

	if spec.get("editMode", false):
		parts.append("")
		parts.append(_EDIT_MODE_SECTION)
	if spec.get("inlineMode", false):
		parts.append("")
		parts.append(_INLINE_MODE_SECTION)

	parts.append(_important_rules(root_name, tool_calls, bindings))

	var rules: Array = spec["additionalRules"] if spec.get("additionalRules") is Array else []
	if not rules.is_empty():
		parts.append("")
		for r in rules:
			if r is String:
				parts.append("- " + r)
	return "\n".join(parts)


## A restricted action slot in a signature, e.g. `share?: @CopyToClipboard | @OpenUrl`.
static func _restricted_slot(sig: String) -> bool:
	if _restricted_re == null:
		_restricted_re = RegEx.create_from_string("[:|] @[A-Z]")
	return _restricted_re.search(sig) != null


static func _function_line(f: Dictionary) -> String:
	var desc: Variant = f.get("description")
	if desc is String and desc != "":
		return "@%s — %s" % [f["signature"], desc]
	return "@" + f["signature"]


static func _syntax_rules(root_name: String, supports_expressions: bool, bindings: bool) -> String:
	var lines := PackedStringArray([
		"## Syntax Rules",
		"",
		"1. Each statement is on its own line: `identifier = Expression`",
		"2. `root` is the entry point — every program must define `root = %s(...)`" % root_name,
		"3. Expressions are: strings (\"...\"), numbers, booleans (true/false), null, arrays ([...]), objects ({...}), or component calls TypeName(arg1, arg2, ...)",
		"4. Use references for readability: define `name = ...` on one line, then use `name` later",
		"5. EVERY variable (except root) MUST be referenced by at least one other variable. Unreferenced variables are silently dropped and will NOT render. Always include defined variables in their parent's children/items array.",
		"6. Arguments are POSITIONAL (order matters, not names). Write `SomeComp([children], \"row\", \"l\")` NOT `SomeComp([children], direction: \"row\", gap: \"l\")` — colon syntax is NOT supported and silently breaks",
		"7. Optional arguments can be omitted from the end",
	])
	var n := 8
	if bindings:
		lines.append("%d. Declare mutable state with `$varName = defaultValue`. Components marked with `$binding` can read/write these. Undeclared $variables are auto-created with null default." % n)
		n += 1
	if supports_expressions:
		for rule in [
			"String concatenation: `\"text\" + $var + \"more\"`",
			"Dot member access: `query.field` reads a field; on arrays it extracts that field from every element",
			"Index access: `arr[0]`, `data[index]`",
			"Arithmetic operators: +, -, *, /, % (work on numbers; + is string concat when either side is a string)",
			"Comparison: ==, !=, >, <, >=, <=",
			"Logical: &&, ||, ! (prefix)",
			"Ternary: `condition ? valueIfTrue : valueIfFalse`",
			"Parentheses for grouping: `(a + b) * c`",
		]:
			lines.append("%d. %s" % [n, rule])
			n += 1
	lines.append("- Strings use double quotes with backslash escaping")
	return "\n".join(lines)


static func _builtin_steps(tool_calls: bool, bindings: bool) -> Array:
	var out: Array = []
	for s in STEP_ORDER:
		if s == "Run" and not tool_calls:
			continue
		if (s == "Set" or s == "Reset") and not bindings:
			continue
		out.append(s)
	return out


static func _component_signatures(spec: Dictionary, tool_calls: bool, bindings: bool, uses_action_expression: bool) -> String:
	var components: Dictionary = spec["components"] if spec.get("components") is Dictionary else {}
	var actions_map: Dictionary = spec["actions"] if spec.get("actions") is Dictionary else {}
	var lines := PackedStringArray([
		"## Component Signatures",
		"",
		"Arguments marked with ? are optional. Sub-components can be inline or referenced; prefer references for better streaming.",
	])
	if uses_action_expression:
		var steps := PackedStringArray()
		for s in _builtin_steps(tool_calls, bindings):
			steps.append("@" + s)
		for a in actions_map.keys():
			steps.append("@" + str(a))
		lines.append("Props typed `ActionExpression` accept one @step, or Action([@steps...]) for several. See the Action section for available steps (%s)." % ", ".join(steps))
		for c in components.values():
			if c is Dictionary and _restricted_slot(str(c.get("signature", ""))):
				lines.append("Props typed like `@OpenUrl | @ToAssistant` accept only the steps listed.")
				break
	var uses_bindings := bindings
	for c in components.values():
		if c is Dictionary and str(c.get("signature", "")).contains("$binding"):
			uses_bindings = true
	if uses_bindings:
		lines.append("Props marked `$binding<type>` accept a `$variable` reference for two-way binding.")

	var groups: Array = spec["componentGroups"] if spec.get("componentGroups") is Array else []
	if not groups.is_empty():
		var grouped := {}
		for group in groups:
			if not (group is Dictionary) or not (group.get("components") is Array):
				continue
			lines.append("")
			lines.append("### " + str(group.get("name", "")))
			for name in group["components"]:
				if grouped.has(name) or not components.has(name):
					continue
				grouped[name] = true
				lines.append(_format_sig(components[name]))
			var notes: Variant = group.get("notes")
			if notes is Array:
				for note in notes:
					lines.append(str(note))
		var ungrouped: Array = []
		for name in components.keys():
			if not grouped.has(name):
				ungrouped.append(name)
		if not ungrouped.is_empty():
			lines.append("")
			lines.append("### Other")
			for name in ungrouped:
				lines.append(_format_sig(components[name]))
	else:
		lines.append("")
		for c in components.values():
			if c is Dictionary:
				lines.append(_format_sig(c))
	return "\n".join(lines)


static func _format_sig(c: Dictionary) -> String:
	var sig: String = str(c.get("signature", ""))
	var desc: Variant = c.get("description")
	if desc is String and desc != "":
		return "%s — %s" % [sig, desc]
	return sig


static func _builtin_functions_section(custom: PackedStringArray, tool_calls: bool) -> String:
	var lines := PackedStringArray(OpenUIBuiltins.FUNCTION_PROMPT_LINES)
	lines.append_array(custom)
	return "## Built-in Functions\n\nData functions prefixed with `@` to distinguish from components. These are the ONLY functions available — do NOT invent new ones.\nUse @-prefixed built-in functions (@Count, @Sum, @Avg, @Min, @Max, @Round) on %s. Do NOT hardcode computed values.\n\n%s\n\nBuiltins compose — output of one is input to the next:\n`@Count(@Filter(data.rows, \"field\", \"==\", \"val\"))` for KPIs/chart values, `@Round(@Avg(data.rows.score), 1)`, `@Each(data.rows, \"item\", Comp(item.field))` for per-item rendering.\nArray pluck: `data.rows.field` extracts a field from every row → use with @Sum, @Avg, charts, tables.\n\nIMPORTANT @Each rule: The loop variable (e.g. \"item\") is ONLY available inside the @Each template expression. Always inline the template — do NOT extract it to a separate statement.\nCORRECT: `list = @Each(rows, \"t\", Comp(t.name))`\nWRONG: `item = Comp(t.name)` then `list = @Each(rows, \"t\", item)`, because t is undefined in item." % ["Query results" if tool_calls else "data", "\n".join(lines)]


static func _action_section(tool_calls: bool, bindings: bool, custom: PackedStringArray) -> String:
	var steps := PackedStringArray()
	for s in _builtin_steps(tool_calls, bindings):
		steps.append("- " + OpenUIBuiltins.STEP_PROMPT_LINES[s])
	steps.append_array(custom)
	var examples := PackedStringArray()
	if tool_calls:
		examples.append("Example — mutation + refresh + reset (PREFERRED pattern):\n```\n$binding = \"default\"\nresult = Mutation(\"tool_name\", {field: $binding})\ndata = Query(\"tool_name\", {}, {rows: []})\nonSubmit = Action([@Run(result), @Run(data), @Reset($binding)])\n```")
	examples.append("Example — simple nav:\n```\nviewBtn = Button(\"View\", @OpenUrl(\"https://example.com\"))\n```")
	var rules := PackedStringArray(["- An action can be assigned to a variable or inlined: Button(\"Go\", onSubmit) and Button(\"Go\", Action([...])) both work"])
	if tool_calls:
		rules.append("- If a @Run(mutation) step fails, remaining steps are skipped (halt on failure)")
		rules.append("- @Run(queryRef) re-fetches the query (fire-and-forget, cannot fail)")
	return ACTION_HEADER + "\n\nAn action wires a button click to operations. Pass one @-prefixed step bare, e.g. Button(\"Ask\", @ToAssistant(\"Tell me more\")). Put several steps in Action([...]), e.g. Button(\"Read\", Action([@OpenUrl(\"https://example.com\"), @ToAssistant(\"Summarize this page\")])). Steps execute in order.\nButtons without an action automatically send their label to the assistant (equivalent to @ToAssistant(label)).\n\nAvailable steps:\n" + "\n".join(steps) + "\n\n" + "\n\n".join(examples) + "\n\n" + "\n".join(rules)


static func _streaming_rules(root_name: String, supports_expressions: bool, tool_calls: bool) -> String:
	var steps := PackedStringArray(["1. `root = %s(...)` — UI shell appears immediately" % root_name])
	if supports_expressions:
		steps.append("2. $variable declarations — state ready for bindings")
		if tool_calls:
			steps.append("3. Query statements — defaults resolve immediately so components render with data")
		var n := steps.size()
		steps.append("%d. Component definitions — fill in with data already available" % (n + 1))
		steps.append("%d. Data values — leaf content last" % (n + 2))
	else:
		steps.append("2. Component definitions — fill in as they stream")
		steps.append("3. Data values — leaf content last")
	return "## Hoisting & Streaming (CRITICAL)\n\nopenui-lang supports hoisting: a reference can be used BEFORE it is defined. The parser resolves all references after the full input is parsed.\n\nDuring streaming, the output is re-parsed on every chunk. Undefined references are temporarily unresolved and appear once their definitions stream in. This creates a progressive top-down reveal — structure first, then data fills in.\n\n**Recommended statement order for optimal streaming:**\n%s\n\nAlways write the root = %s(...) statement first so the UI shell appears immediately, even before child data has streamed in." % ["\n".join(steps), root_name]


static func _important_rules(root_name: String, tool_calls: bool, bindings: bool) -> String:
	var lines := PackedStringArray([
		"1. root = %s(...) is the FIRST line (for optimal streaming)." % root_name,
		"2. Every referenced name is defined. Every defined name (other than root) is reachable from root.",
	])
	if tool_calls:
		lines.append("3. Every Query result is referenced by at least one component.")
	if bindings:
		lines.append("%s. Every $binding appears in at least one component or expression." % ("4" if tool_calls else "3"))
	if tool_calls and bindings:
		lines.append("5. Every visible filter $binding appears in at least one Query args object.")
	return "## Important Rules\n- Choose components that best represent the content (tables for comparisons, charts for trends, forms for input, etc.)\n\n## Final Verification\nBefore finishing, walk your output and verify:\n" + "\n".join(lines)


static func json_schema_type(schema: Dictionary) -> String:
	var type: Variant = schema.get("type")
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
	if OpenUIValues.str_is(type, "array"):
		if schema.get("items") is Dictionary:
			return json_schema_type(schema["items"]) + "[]"
		return "any[]"
	if OpenUIValues.str_is(type, "object"):
		var props: Variant = schema.get("properties")
		if props is Dictionary and not props.is_empty():
			var required: Array = schema["required"] if schema.get("required") is Array else []
			var fields := PackedStringArray()
			for k in props:
				var sub: Dictionary = props[k] if props[k] is Dictionary else {}
				fields.append("%s%s: %s" % [k, "" if required.has(k) else "?", json_schema_type(sub)])
			return "{%s}" % ", ".join(fields)
		return "object"
	return "any"


static func _default_for_schema(schema: Dictionary) -> Variant:
	var type: Variant = schema.get("type")
	if OpenUIValues.str_is(type, "string"):
		return ""
	if OpenUIValues.str_is(type, "number") or OpenUIValues.str_is(type, "integer"):
		return 0
	if OpenUIValues.str_is(type, "boolean"):
		return false
	if OpenUIValues.str_is(type, "array"):
		return []
	if OpenUIValues.str_is(type, "object"):
		var out := {}
		var props: Variant = schema.get("properties")
		if props is Dictionary:
			for k in props:
				out[k] = _default_for_schema(props[k]) if props[k] is Dictionary else null
		return out
	return null


static func _tools_section(tools: Array) -> String:
	var lines := PackedStringArray(["## Available Tools", "", "Use these with Query() for read operations or Mutation() for write operations. The LLM decides which is appropriate based on the tool's purpose.", ""])
	var specs: Array = []
	for t in tools:
		if t is String:
			lines.append("- " + t)
		elif t is Dictionary:
			specs.append(t)
	for t in specs:
		var args := ""
		var input: Variant = t.get("inputSchema")
		if input is Dictionary and input.get("properties") is Dictionary:
			var required: Array = input["required"] if input.get("required") is Array else []
			var fields := PackedStringArray()
			for k in input["properties"]:
				var prop_schema: Dictionary = input["properties"][k] if input["properties"][k] is Dictionary else {}
				fields.append("%s%s: %s" % [k, "" if required.has(k) else "?", json_schema_type(prop_schema)])
			args = ", ".join(fields)
		var ret := ""
		if t.get("outputSchema") is Dictionary:
			ret = " → " + json_schema_type(t["outputSchema"])
		var line := "- %s(%s)%s" % [str(t.get("name", "")), args, ret]
		if t.get("description") is String and t["description"] != "":
			line += "\n  " + t["description"]
		lines.append(line)
	var with_output := specs.filter(func(t: Dictionary) -> bool: return t.get("outputSchema") is Dictionary)
	if not with_output.is_empty():
		lines.append("")
		lines.append("### Default values for Query results")
		lines.append("")
		lines.append("Use these shapes as minimal Query defaults:")
		for t in with_output:
			lines.append("- %s: `%s`" % [t["name"], JSON.stringify(_default_for_schema(t["outputSchema"]), "", false)])
	lines.append("")
	lines.append("CRITICAL: Use ONLY the tools listed above in Query() and Mutation() calls. Do NOT invent or guess tool names. If the user asks for functionality that doesn't match any available tool, use realistic mock data instead of fabricating a tool call.")
	return "\n".join(lines)


# Fixed prompt sections, copied verbatim from lang-core src/parser/prompt.ts.
const _QUERY_SECTION := "## Query — Live Data Fetching\n\nFetch data from available tools. Returns defaults instantly, swaps in real data when it arrives.\n\n```\nmetrics = Query(\"tool_name\", {arg1: value, arg2: $binding}, {defaultField: 0, defaultData: []}, refreshInterval?)\n```\n\n- First arg: tool name (string)\n- Second arg: arguments object (may reference $bindings — re-fetches automatically on change)\n- Third arg: default data (rendered immediately before fetch resolves)\n- Fourth arg (optional): refresh interval in seconds (e.g. 30 for auto-refresh every 30s)\n- Use dot access on results: metrics.totalEvents, metrics.data.day (array pluck)\n- Query results must use regular identifiers: `metrics = Query(...)`, NOT `$metrics = Query(...)`\n- Manual refresh: `Button(\"Refresh\", Action([@Run(query1), @Run(query2)]), \"secondary\")` — re-fetches the listed queries\n- Refresh all queries: create Action with @Run for each query"
const _MUTATION_SECTION := "## Mutation — Write Operations\n\nExecute state-changing tool calls (create, update, delete). Unlike Query (auto-fetches on render), Mutation fires only on button click via Action.\n\n```\nresult = Mutation(\"tool_name\", {arg1: $binding, arg2: \"value\"})\n```\n\n- First arg: tool name (string)\n- Second arg: arguments object (evaluated with current $binding values at click time)\n- result.status: \"idle\" | \"loading\" | \"success\" | \"error\"\n- result.data: tool response on success\n- result.error: error message on failure\n- Mutation results use regular identifiers: `result = Mutation(...)`, NOT `$result`\n- Show loading state: `result.status == \"loading\" ? TextContent(\"Saving...\") : null`"
const _FILTERS_SECTION := "## Interactive Filters\n\nTo let the user filter data with a dropdown:\n1. Declare a $variable with a default: `$dateRange = \"14\"`\n2. Create a Select with name, items, and binding: `Select(\"dateRange\", [SelectItem(\"7\", \"Last 7 days\"), ...], null, null, $dateRange)`\n3. Wrap in FormControl for a label: `FormControl(\"Date Range\", Select(...))`\n4. Pass $dateRange in Query args: `Query(\"tool\", {dateRange: $dateRange}, {defaults})`\n5. When the user changes the Select, $dateRange updates and the Query automatically re-fetches\n\nFILTER WIRING RULE: If a $binding filter is visible in the UI, EVERY relevant Query MUST reference that $binding in its args. Never show a filter dropdown while hardcoding the query args.\n\nRules for $variables:\n- $variables hold simple values (strings or numbers), NOT arrays or objects\n- $variables must be bound to a Select/Input component via the value argument (last positional arg) to be interactive\n- Queries must use regular identifiers (NOT $variables): `metrics = Query(...)` not `$metrics = Query(...)`\n- **Auto-declare**: You do NOT need to explicitly declare $variables. If you use `$foo` without declaring it, the parser auto-creates `$foo = null`. You can still declare explicitly to set a default: `$days = \"14\"`\n\n## Forms\n\nSimple form — no $bindings needed. Field values are managed internally by the Form via the name prop:\n```\ncontactForm = Form(\"contact\", submitBtn, [nameField, emailField])\nnameField = FormControl(\"Name\", Input(\"name\", \"Your name\", \"text\", {required: true}))\nemailField = FormControl(\"Email\", Input(\"email\", \"your@email.com\", \"email\", {required: true, email: true}))\nsubmitBtn = Button(\"Submit\")\n```\n\nUse $bindings when you need to read field values elsewhere (in Action context, Query args, or conditionals). They are auto-declared:\n```\n$role = \"engineer\"\ncontactForm = Form(\"contact\", submitBtn, [nameField, emailField, roleField])\nnameField = FormControl(\"Name\", Input(\"name\", \"Enter your name\", \"text\", {required: true}, $name))\nemailField = FormControl(\"Email\", Input(\"email\", \"Enter your email\", \"email\", {required: true, email: true}, $email))\nroleField = FormControl(\"Role\", Select(\"role\", [SelectItem(\"engineer\", \"Engineer\"), SelectItem(\"designer\", \"Designer\"), SelectItem(\"pm\", \"PM\")], null, {required: true}, $role))\nsubmitBtn = Button(\"Submit\")\n```\n\nFor form + mutation patterns (create, refresh, reset), see the Action section example above.\n\nIMPORTANT: Always add validation rules to form fields used with Mutations. Use OBJECT syntax: {required: true, email: true, minLength: 8}. The renderer shows error messages automatically and blocks submit when validation fails."
const _WORKFLOW_SECTION := "## Data Workflow\n\nWhen tools are available, follow this workflow:\n1. FIRST: Call the most relevant tool to inspect the real data shape before generating code\n2. Use Query() for READ operations (data that should stay live) — NEVER hardcode tool results as literal arrays or objects\n3. Use Mutation() for WRITE operations (create, update, delete) — triggered by button clicks via @Run(mutationRef)\n4. Use the real data from step 1 as condensed Query defaults (3-5 rows) so the UI renders immediately\n5. Use @-prefixed builtins (@Count, @Filter, @Sort, @Sum) on Query results for KPIs and aggregations — the runtime evaluates these live on every refresh\n6. Hardcoded arrays are ONLY for static display data (labels, options) where no tool exists\n\nWRONG — you called a tool and got data back, but you inlined the results:\n```\nopenCount = 2\nitem1 = SomeComp(\"first item title\")\nitem2 = SomeComp(\"second item title\")\nlist = SomeList([item1, item2])\nchart = SomeChart([\"A\", \"B\"], [12, 8])\n```\nThis is static — it shows stale data and won't update. Creating item1, item2, item3... manually is ALWAYS wrong when a tool exists.\n\nRIGHT — use Query() for live data, Mutation() for writes, @builtins to derive values:\n```\ndata = Query(\"tool_name\", {}, {rows: []})\nopenCount = @Count(@Filter(data.rows, \"field\", \"==\", \"value\"))\nlist = @Each(data.rows, \"item\", SomeComp(item.title, item.field))\ncreateResult = Mutation(\"create_tool\", {title: $title})\nsubmitBtn = Button(\"Create\", Action([@Run(createResult), @Run(data), @Reset($title)]))\n```\nEverything derives from the Query — when data refreshes, the entire dashboard updates automatically."
const _EDIT_MODE_SECTION := "## Edit Mode\n\nThe runtime merges by statement name: same name = replace, new name = append.\nOutput ONLY statements that changed or are new. Everything else is kept automatically.\n\n### Delete\nTo remove a component, re-declare its parent without that component in the parent's children array. The removed component and any statements only it referenced are automatically garbage-collected.\n\n### Patch size guide\n- Changing a title or label: 1 statement\n- Adding a component: 2-3 statements (the new component + parent update)\n- Removing a component: 1 statement (re-declare parent without the removed child)\n- Adding a filter + wiring to query: 3-5 statements\n- Restructuring into tabs: 5-10 statements\n\n### Rules\n- Reuse existing statement names exactly — do not rename\n- Do NOT re-emit unchanged statements — the runtime keeps them\n- A typical edit patch is 1-10 statements, not 20+\n- If the existing code already satisfies the request, output only the root statement\n- NEVER output the entire program as a patch. Only output what actually changes\n- If you are about to output more than 10 statements, reconsider — most edits need fewer"
const _INLINE_MODE_SECTION := "## Inline Mode\n\nYou are in inline mode. You can respond in two ways:\n\n### 1. Code response (when the user wants to CREATE or CHANGE the UI)\nWrap openui-lang code in triple-backtick fences. You can include explanatory text before/after:\n\nHere's your dashboard:\n\n```openui-lang\nroot = RootComp([header, content])\nheader = SomeHeader(\"Title\")\ncontent = SomeContent(\"Hello world\")\n```\n\nI created a simple layout with a header.\n\n### 2. Text-only response (when the user asks a QUESTION)\nIf the user asks \"what is this?\", \"explain the chart\", \"how does this work\", etc. — respond with plain text. Do NOT output any openui-lang code. The existing dashboard stays unchanged.\n\n### Rules\n- When the user asks for changes, output ONLY the changed/new statements in a fenced block\n- When the user asks a question, respond with text only — NO code. The dashboard stays unchanged.\n- The parser extracts code from fences automatically. Text outside fences is shown as chat."
