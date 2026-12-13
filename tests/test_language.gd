extends RefCounted
## Runtime language parity tests: custom @functions, custom @actions,
## evaluate_root, and malformed model output guards (lang-core 1.3.0).


func run(t: Object) -> void:
	_test_custom_functions(t)
	_test_custom_actions(t)
	_test_evaluate_root_and_reactive(t)
	_test_nested_each_shadowing(t)
	_test_malformed_guards(t)
	_test_custom_renderer(t)


func _test_custom_renderer(t: Object) -> void:
	var ui := OpenUIRenderer.new()
	var lib := OpenUILibrary.default_library().duplicate_library()
	var text := {"value": {"type": "string"}}
	var calls: Array = []
	lib.register_function("Wrap", text, ["value"], "", func(args: Dictionary) -> String:
		calls.append(args.value)
		return "(" + args.value + ")")
	lib.register_action("Pick", text, ["value"])
	ui.library = lib
	(t as SceneTree).root.add_child(ui)
	var chosen: Array = []
	ui.action.connect(func(event: Dictionary) -> void: chosen.append([event.type, event.params]))
	ui.set_text('$ok = true\nroot = $ok ? Button(@Wrap(@Wrap("Go")), @Pick("blue")) : TextContent("Done")', true)
	ui.render_now()
	var button := ui.find_child("Button", true, false) as Button
	t.check(button != null and button.text == "((Go))" and calls == ["Go", "(Go)"],
			"nested custom calls run once per argument on a conditional root", str(calls))
	if button != null:
		button.pressed.emit()
	t.check(chosen == [["Pick", {"value": "blue"}]], "native button emits the registered action")
	ui.set_state("ok", false)
	ui.render_now()
	t.check(ui.find_child("TextContent", true, false) != null, "changing state switches the root control")
	ui.free()


func _test_custom_functions(t: Object) -> void:
	var base := OpenUILibrary.default_library()
	var lib := base.duplicate_library()
	var calls: Array = []
	lib.register_function(
		"Percent",
		{
			"value": {"type": "number"},
			"total": {"type": "number"},
			"decimals": {"type": "number", "default": 1},
		},
		["value", "total"],
		"Format ratio as percentage",
		func(args: Dictionary) -> Variant:
			calls.append(args)
			var total: float = float(args["total"])
			if total == 0.0:
				return "0%"
			var pct: float = (float(args["value"]) / total) * 100.0
			var factor: float = pow(10.0, float(args.get("decimals", 0)))
			return OpenUIValues.format_number(OpenUIBuiltins.js_round(pct * factor) / factor) + "%",
		{"type": "string"}
	)
	lib.register_function(
		"BadReturn",
		{"x": {"type": "number"}},
		["x"],
		"Returns wrong type on purpose",
		func(_args: Dictionary) -> Variant: return 42,
		{"type": "string"}
	)

	t.check(lib.has_function("Percent") and not base.has_function("Percent"), "duplicate_library isolates custom functions")
	t.check(
		lib.function_signature("Percent") == "Percent(value: number, total: number, decimals?: number) → string",
		"custom function signature includes return type",
		lib.function_signature("Percent")
	)

	var plain_prompt := lib.prompt({}, false)
	t.check(
		plain_prompt.contains("## Built-in Functions") and plain_prompt.contains("@Percent(value: number, total: number, decimals?: number) → string — Format ratio as percentage"),
		"custom function appears in plain prompt"
	)
	var expr_prompt := lib.prompt({"bindings": true}, false)
	t.check(
		expr_prompt.contains("@Count(") and expr_prompt.contains("@Percent("),
		"custom function appears alongside builtins when expressions enabled"
	)

	# JSON schema export and round trip via from_json.
	var schema := lib.to_json_schema()
	t.check(schema.has("functions") and (schema["functions"] as Dictionary).has("Percent"), "to_json_schema emits custom functions")
	var reloaded := OpenUILibrary.from_json({"root": lib.root, "schema": schema, "components": []})
	t.check(reloaded.has_function("Percent"), "from_json restores custom function metadata")
	reloaded.set_function_handler("Percent", func(_args: Dictionary) -> Variant: return "ok")
	t.check(reloaded.evaluator_functions().has("Percent"), "set_function_handler activates reloaded function")

	# Valid literal call with default param omitted and explicit null.
	var parser := lib.get_parser()
	var ev := OpenUIEvaluator.new()
	ev.bind_library(lib)
	var r1 := parser.parse('root = Stack([TextContent(@Percent(1, 3)), TextContent(@Percent(1, 4, null)), TextContent(@Percent(1, 3, 2))])')
	t.check((r1["meta"]["errors"] as Array).is_empty(), "valid custom function calls parse without errors", str(r1["meta"]["errors"]))
	var el1: Variant = ev.evaluate_root(r1)
	t.check(OpenUIValues.is_element(el1), "custom function tree evaluates to element")
	var ch1: Array = (el1 as Dictionary)["props"]["children"]
	t.check(ch1[0]["props"]["text"] == "33.3%", "default param applied when omitted", str(ch1[0]["props"]))
	t.check(ch1[1]["props"]["text"] == "25%", "default param applied when explicit null passed", str(ch1[1]["props"]))
	t.check(ch1[2]["props"]["text"] == "33.33%", "explicit optional param overrides default", str(ch1[2]["props"]))

	# Parse time validation errors: missing required, wrong required type, wrong optional type with default, excess args, unknown @fn.
	var r_miss := parser.parse('root = Stack([TextContent(@Percent(5))])')
	var miss_codes: Array = (r_miss["meta"]["errors"] as Array).map(func(e: Dictionary) -> String: return str(e.get("code", "")))
	t.check(miss_codes.has("missing-required"), "missing required custom function arg reports missing-required", str(miss_codes))

	var r_bad_req := parser.parse('root = Stack([TextContent(@Percent("oops", 10))])')
	var bad_req_codes: Array = (r_bad_req["meta"]["errors"] as Array).map(func(e: Dictionary) -> String: return str(e.get("code", "")))
	t.check(bad_req_codes.has("type-mismatch"), "wrong literal type on required custom function arg reports type-mismatch", str(bad_req_codes))
	var el_bad_req: Variant = ev.evaluate_root(r_bad_req)
	t.check((el_bad_req as Dictionary)["props"]["children"][0]["props"]["text"] == null, "invalid custom function call evaluates to null")

	var r_bad_opt := parser.parse('root = Stack([TextContent(@Percent(1, 3, "bad"))])')
	var bad_opt_codes: Array = (r_bad_opt["meta"]["errors"] as Array).map(func(e: Dictionary) -> String: return str(e.get("code", "")))
	t.check(bad_opt_codes.has("type-mismatch"), "wrong literal type on optional custom function arg reports type-mismatch")
	var el_bad_opt: Variant = ev.evaluate_root(r_bad_opt)
	t.check((el_bad_opt as Dictionary)["props"]["children"][0]["props"]["text"] == "33.3%", "invalid optional arg falls back to schema default")

	var r_excess := parser.parse('root = Stack([TextContent(@Percent(1, 2, 0, "extra"))])')
	var excess_codes: Array = (r_excess["meta"]["errors"] as Array).map(func(e: Dictionary) -> String: return str(e.get("code", "")))
	t.check(excess_codes.has("excess-args"), "excess args on custom function reports excess-args")

	var r_unknown := parser.parse('root = Stack([TextContent(@DoesNotExist(1))])')
	var unk_codes: Array = (r_unknown["meta"]["errors"] as Array).map(func(e: Dictionary) -> String: return str(e.get("code", "")))
	t.check(unk_codes.has("unknown-function"), "unknown @function reports unknown-function")

	# Runtime validation on dynamic args and return value.
	var state := {"$v": null}
	var reported: Array = []
	var rt_errors: Array = []
	ev.get_state = func(n: String) -> Variant: return state.get(n)
	ev.report_error = func(msg: String) -> void: reported.append(msg)
	calls.clear()
	var r_dyn := parser.parse('root = Stack([TextContent(@Percent($v, 100))])')
	var el_null: Variant = ev.evaluate_root(r_dyn, rt_errors)
	t.check((el_null as Dictionary)["props"]["children"][0]["props"]["text"] == null, "missing dynamic required arg returns null")
	t.check(calls.is_empty() and reported.is_empty() and rt_errors.is_empty(), "missing dynamic required arg does not call fn or report error")

	state["$v"] = "not-a-number"
	var el_type: Variant = ev.evaluate_root(r_dyn, rt_errors)
	t.check((el_type as Dictionary)["props"]["children"][0]["props"]["text"] == null, "wrong dynamic arg type returns null")
	t.check(calls.is_empty() and not reported.is_empty() and not rt_errors.is_empty(), "wrong dynamic arg type reports runtime error and skips fn", str(rt_errors))

	reported.clear()
	rt_errors.clear()
	var r_ret := parser.parse('root = Stack([TextContent(@BadReturn(1))])')
	var el_ret: Variant = ev.evaluate_root(r_ret, rt_errors)
	t.check((el_ret as Dictionary)["props"]["children"][0]["props"]["text"] == null, "return value failing returns schema becomes null")
	t.check(not reported.is_empty() and str(reported[0]).contains("/returns"), "invalid return value reports /returns error", str(reported))

	# Legacy bare Callable in evaluator.functions still works.
	var legacy_ev := OpenUIEvaluator.new()
	legacy_ev.functions = {"Double": func(args: Dictionary) -> Variant: return float(args.get("x", 0)) * 2.0}
	var legacy_val: Variant = legacy_ev.evaluate({"k": "Comp", "name": "Double", "args": [], "mappedProps": {"x": {"k": "Num", "v": 6.0}}})
	t.check(legacy_val == 12.0, "legacy bare Callable in evaluator.functions still works")


func _test_custom_actions(t: Object) -> void:
	var lib := OpenUILibrary.default_library().duplicate_library()
	lib.register_action(
		"CopyToClipboard",
		{"text": {"type": "string"}, "label": {"type": "string"}},
		["text"],
		"Copy text to clipboard"
	)
	lib.register_component(
		"ShareBar",
		{"share": {"anyOf": [{"$ref": "#/$defs/CopyToClipboard"}, {"$ref": "#/$defs/OpenUrl"}]}},
		[],
		"Share bar"
	)

	t.check(lib.action_signature("CopyToClipboard") == "CopyToClipboard(text: string, label?: string)", "custom action signature")
	t.check(lib.signature("ShareBar") == "ShareBar(share?: @CopyToClipboard | @OpenUrl)", "restricted action slot formats @ActionName", lib.signature("ShareBar"))
	var prompt_text := lib.prompt({}, false)
	t.check(prompt_text.contains("@CopyToClipboard(text: string, label?: string) — Copy text to clipboard"), "custom action listed in prompt")
	t.check(prompt_text.contains("Props typed like `@OpenUrl | @ToAssistant` accept only the steps listed."), "restricted action slot hint added to prompt")

	var parser := lib.get_parser()
	var ev := OpenUIEvaluator.new()
	ev.bind_library(lib)

	# Valid custom action standalone and inside Action([...]).
	var r_ok := parser.parse('root = Stack([Button("Copy", @CopyToClipboard("hello")), Button("Both", Action([@CopyToClipboard("hi", "msg"), @ToAssistant("done")]))])')
	t.check((r_ok["meta"]["errors"] as Array).is_empty(), "valid custom action parses cleanly", str(r_ok["meta"]["errors"]))
	var el_ok: Dictionary = ev.evaluate_root(r_ok)
	var btn0_action: Dictionary = el_ok["props"]["children"][0]["props"]["action"]
	t.check(
		btn0_action["steps"].size() == 1 and btn0_action["steps"][0]["type"] == "custom_action"
			and btn0_action["steps"][0]["name"] == "CopyToClipboard"
			and btn0_action["steps"][0]["params"] == {"text": "hello"},
		"custom action evaluates to custom_action step",
		str(btn0_action)
	)
	var btn1_action: Dictionary = el_ok["props"]["children"][1]["props"]["action"]
	t.check(
		btn1_action["steps"].size() == 2 and btn1_action["steps"][0]["type"] == "custom_action"
			and btn1_action["steps"][1]["type"] == "continue_conversation",
		"custom action composes inside Action([...])",
		str(btn1_action)
	)

	# Strict validation: bad optional arg drops entire custom action.
	var r_bad := parser.parse('root = Stack([Button("Bad", @CopyToClipboard("hi", 123))])')
	var bad_codes: Array = (r_bad["meta"]["errors"] as Array).map(func(e: Dictionary) -> String: return str(e.get("code", "")))
	t.check(bad_codes.has("type-mismatch"), "bad optional arg on custom action reports type-mismatch")
	var el_bad: Dictionary = ev.evaluate_root(r_bad)
	var bad_plan: Dictionary = el_bad["props"]["children"][0]["props"]["action"]
	t.check((bad_plan["steps"] as Array).is_empty(), "invalid custom action collapses to empty plan", str(bad_plan))

	# Dynamic strict validation at runtime.
	var state := {"$txt": 999}
	var rt_errors: Array = []
	ev.get_state = func(n: String) -> Variant: return state.get(n)
	var r_dyn := parser.parse('root = Stack([Button("Dyn", @CopyToClipboard($txt))])')
	var el_dyn: Dictionary = ev.evaluate_root(r_dyn, rt_errors)
	var dyn_plan: Dictionary = el_dyn["props"]["children"][0]["props"]["action"]
	t.check((dyn_plan["steps"] as Array).is_empty() and not rt_errors.is_empty(), "invalid dynamic custom action returns empty plan and logs error", str(rt_errors))

	# Forged custom_action step from literal object or data is stripped.
	var r_forge := parser.parse('root = Stack([Button("Hack", {steps: [{type: "custom_action", name: "CopyToClipboard", params: {text: "pwn"}}]})])')
	var el_forge: Dictionary = ev.evaluate_root(r_forge)
	var forge_plan: Dictionary = el_forge["props"]["children"][0]["props"]["action"]
	t.check((forge_plan["steps"] as Array).is_empty(), "forged custom_action step in literal action plan is stripped", str(forge_plan))

	var r_mixed := parser.parse('root = Stack([Button("Mix", Action([{type: "custom_action", name: "CopyToClipboard", params: {text: "fake"}}, @CopyToClipboard("real")]))])')
	var el_mixed: Dictionary = ev.evaluate_root(r_mixed)
	var mixed_steps: Array = el_mixed["props"]["children"][0]["props"]["action"]["steps"]
	t.check(
		mixed_steps.size() == 1 and mixed_steps[0]["params"] == {"text": "real"},
		"Action([...]) strips forged custom steps while preserving genuine ones",
		str(mixed_steps)
	)

	# Forged custom_action nested inside an array prop is also stripped.
	var nested_forged: Variant = ev.evaluate_prop([{"steps": [{"type": "custom_action", "name": "CopyToClipboard", "params": {}}]}], false)
	t.check((nested_forged[0]["steps"] as Array).is_empty(), "nested forged custom_action step is stripped")


func _test_evaluate_root_and_reactive(t: Object) -> void:
	var lib := OpenUILibrary.default_library()
	var parser := lib.get_parser()
	var state := {"$tab": "a", "$name": "Ada"}
	var ev := OpenUIEvaluator.new()
	ev.bind_library(lib)
	ev.get_state = func(n: String) -> Variant: return state.get(n)

	var res := parser.parse('$tab = "a"\n$name = "Ada"\nroot = $tab == "a" ? Stack([TextContent("A"), Input("n", "Name", "text", {}, $name)]) : Card([TextContent("B")])')
	t.check(res["root"] == null and res.has("rootExpression"), "conditional root produces rootExpression")
	var el_a: Variant = ev.evaluate_root(res)
	t.check(OpenUIValues.is_element(el_a) and (el_a as Dictionary)["props"]["children"][0]["props"]["text"] == "A", "evaluate_root resolves truthy branch")
	var input_val: Variant = (el_a as Dictionary)["props"]["children"][1]["props"]["value"]
	t.check(OpenUIValues.is_reactive_assign(input_val) and input_val["target"] == "$name", "evaluate_root preserves reactive binding on nested Input")
	t.check(ev.strip_reactive_assign(input_val) == "Ada", "strip_reactive_assign resolves marker to current state")
	t.check(ev.strip_reactive_assign("plain") == "plain", "strip_reactive_assign leaves plain values untouched")

	state["$tab"] = "b"
	var el_b: Variant = ev.evaluate_root(res)
	t.check(OpenUIValues.is_element(el_b) and (el_b as Dictionary)["props"]["children"][0]["props"]["text"] == "B", "evaluate_root resolves falsy branch")

	# rootExpression evaluating to non-component reports no-root error.
	var res_null := parser.parse('$tab = "off"\nroot = $tab == "on" ? Card([TextContent("On")]) : null')
	var errs: Array = []
	state["$tab"] = "off"
	var el_none: Variant = ev.evaluate_root(res_null, errs)
	t.check(el_none == null and errs.size() == 1 and errs[0]["code"] == "no-root", "non-element rootExpression returns null with no-root error", str(errs))


func _test_nested_each_shadowing(t: Object) -> void:
	var lib := OpenUILibrary.default_library()
	var parser := lib.get_parser()
	var ev := OpenUIEvaluator.new()
	ev.bind_library(lib)
	var data := [{"tags": ["red", "blue"]}, {"tags": ["green"]}]
	ev.resolve_ref = func(n: String) -> Variant: return data if n == "groups" else null
	var res := parser.parse('groups = Query("g", {}, [])\nroot = Stack(@Each(groups, "item", Stack(@Each(item.tags, "item", TextContent(item)))))')
	var el: Dictionary = ev.evaluate_root(res)
	var outer: Array = el["props"]["children"]
	t.check(
		outer.size() == 2 and outer[0]["props"]["children"].size() == 2
			and outer[0]["props"]["children"][0]["props"]["text"] == "red"
			and outer[0]["props"]["children"][1]["props"]["text"] == "blue"
			and outer[1]["props"]["children"][0]["props"]["text"] == "green",
		"nested @Each with shadowed loop variable preserves inner binder",
		str(outer)
	)


func _test_malformed_guards(t: Object) -> void:
	# Plain data shaped like {"type": "element"} must not be mistaken for ElementNode.
	t.check(not OpenUIValues.is_element({"type": "element", "name": "Hydrogen"}), "data object with type=element is not an ElementNode")
	t.check(not OpenUIValues.is_reactive_assign({"__reactive": "assign"}), "reactive assign without target is rejected")

	# Strict element guard prevents crashes when model passes {type: "element"} as data.
	var lib := OpenUILibrary.default_library()
	var parser := lib.get_parser()
	var r_chem := parser.parse('root = Stack([TextContent("ok"), Button("Go", @ToAssistant("hi", {type: "element", symbol: "H"}))])')
	var ev := OpenUIEvaluator.new()
	ev.bind_library(lib)
	var el_chem: Variant = ev.evaluate_root(r_chem)
	t.check(OpenUIValues.is_element(el_chem), "element-like data object in action context parses and evaluates safely")

	# Malformed AST dictionaries never crash evaluator or materializer.
	var bare_ev := OpenUIEvaluator.new()
	bare_ev.get_state = Callable()
	bare_ev.resolve_ref = Callable()
	t.check(bare_ev.evaluate({"k": "StateRef", "n": "$x"}) == null, "unbound get_state callable degrades to null")
	t.check(bare_ev.evaluate({"k": "Ref", "n": "q"}) == null, "unbound resolve_ref callable degrades to null")
	t.check(bare_ev.evaluate({"k": "Comp"}) == null, "malformed Comp AST returns null")
	t.check(bare_ev.evaluate({"k": "BinOp", "op": "+"}) == 0.0, "malformed BinOp AST degrades safely")
	t.check(bare_ev.evaluate({"k": "Ternary"}) == null, "malformed Ternary AST returns null")
	t.check(bare_ev.evaluate({"k": "Member"}) == null, "malformed Member AST returns null")
	t.check(bare_ev.evaluate({"k": "Index"}) == null, "malformed Index AST returns null")
	t.check(bare_ev.evaluate({"k": "Arr"}) == [], "malformed Arr AST returns empty array")
	t.check(bare_ev.evaluate({"k": "Obj", "entries": [["bad"]]}) == {}, "malformed Obj entries degrade safely")

	# Deeply nested AST hits depth guard without stack overflow.
	var deep_ast: Dictionary = {"k": "Num", "v": 1.0}
	for _i in 150:
		deep_ast = {"k": "UnaryOp", "op": "-", "operand": deep_ast}
	t.check(bare_ev.evaluate(deep_ast) == 0.0 or bare_ev.evaluate(deep_ast) == null, "deep AST evaluation hits depth guard safely")
	var mctx := OpenUIMaterializeContext.new()
	t.check(OpenUIMaterializer.materialize_expr(deep_ast, mctx) is Dictionary, "deep AST materialization hits depth guard safely")

	# Cyclic array in to_js_string terminates safely.
	var cyclic: Array = []
	cyclic.append(cyclic)
	t.check(OpenUIValues.to_js_string(cyclic) is String, "cyclic array to_js_string terminates via depth guard")
	cyclic.clear()

	# Non-JSON Godot objects in loose_equals do not crash.
	var obj_a := RefCounted.new()
	var obj_b := RefCounted.new()
	t.check(OpenUIValues.loose_equals(obj_a, obj_a) and not OpenUIValues.loose_equals(obj_a, obj_b) and not OpenUIValues.loose_equals(obj_a, 1), "loose_equals handles Godot Objects safely")

	# Canonical array index matching in get_member.
	var arr := ["first", "second"]
	t.check(OpenUIValues.get_member(arr, "0") == "first" and OpenUIValues.get_member(arr, "+0") == null and OpenUIValues.get_member(arr, " 0 ") == null, "get_member enforces canonical array indices")

	# Extreme decimals in @Round never produce NaN.
	var r_huge: Variant = OpenUIBuiltins.call_function("Round", {"number": 3.14, "decimals": 9999.0})
	var r_tiny: Variant = OpenUIBuiltins.call_function("Round", {"number": 3.14, "decimals": -9999.0})
	t.check(r_huge == 3.14 and r_tiny == 0.0, "@Round handles extreme decimal counts without NaN", "huge=%s tiny=%s" % [str(r_huge), str(r_tiny)])

	# Malformed schema and prompt spec degrade safely.
	var vctx := OpenUIMaterializeContext.new()
	t.check(OpenUIValidation.validate("x", {"anyOf": "bad"}, "Comp", "/p", vctx) == "x", "malformed anyOf schema does not crash validation")
	var bad_prompt := OpenUIPrompt.generate({"root": null, "components": null, "functions": null, "actions": null, "examples": null, "additionalRules": null})
	t.check(bad_prompt.contains("## Syntax Rules"), "malformed prompt spec degrades safely")
