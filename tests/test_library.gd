extends RefCounted
## Library and prompt tests: signatures and system prompts must match the
## ones lang-core generates (tests/expected/prompt_*.txt).


func run(t: Object) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OpenUILibrary.DEFAULT_LIBRARY_PATH))
	var lib := OpenUILibrary.from_json(data)
	var bad := 0
	for c in data["components"]:
		var got := lib.signature(c["name"])
		if got != c["reference_signature"]:
			bad += 1
			if bad <= 5:
				t.check(false, "signature " + c["name"], "got:  %s\n  want: %s" % [got, c["reference_signature"]])
	t.check(bad == 0, "all %d component signatures match lang-core (%d differ)" % [data["components"].size(), bad])

	var opts: Dictionary = data["prompt_options"]
	_compare(t, "prompt_plain", lib.prompt({}, false))
	_compare(t, "prompt_default", lib.prompt())
	_compare(t, "prompt_bindings", lib.prompt({"bindings": true}))
	_compare(t, "prompt_tools", lib.prompt({"toolCalls": true, "tools": ["get_orders", "create_order"]}))
	var modes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/expected/prompt_modes.json"))
	for mode in ["editMode", "inlineMode"]:
		t.check(lib.prompt({mode: true}).sha256_text() == modes[mode], mode + " prompt matches lang-core")
	t.check(opts.has("examples"), "default prompt options include examples")

	# Custom components join the schema, the parser and the prompt.
	var custom := lib.duplicate_library()
	custom.register_component("Rating", {"stars": {"type": "number"}, "label": {"type": "string"}}, ["stars"], "Star rating")
	t.check(custom.signature("Rating") == "Rating(stars: number, label?: string)", "custom signature")
	t.check(custom.prompt().contains("Rating(stars: number, label?: string) — Star rating"), "custom component listed in prompt")
	var r := custom.get_parser().parse("root = Stack([Rating(4, \"Good\")])")
	var child: Dictionary = r["root"]["props"]["children"][0]
	t.check(child["typeName"] == "Rating" and child["props"]["stars"] == 4.0, "custom component parses")
	t.check(not lib.has_component("Rating"), "duplicate_library leaves the original untouched")


func _compare(t: Object, name: String, got: String) -> void:
	var want := FileAccess.get_file_as_string("res://tests/expected/%s.txt" % name)
	var detail := ""
	if got != want:
		var i := 0
		while i < got.length() and i < want.length() and got[i] == want[i]:
			i += 1
		detail = "at char %d (got %d chars, want %d)\n  got:  %s\n  want: %s" % [i, got.length(), want.length(), got.substr(maxi(0, i - 80), 220).c_escape(), want.substr(maxi(0, i - 80), 220).c_escape()]
	t.check(got == want, name + " matches lang-core", detail)
