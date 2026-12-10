extends RefCounted
## Message protocol tests: OpenUIMessage.parse and build match lang-core's
## parseMessage and buildMessage (tests/expected/messages.json, made by
## tools/gen_messages.mjs), including every streamed prefix.

var t: Object


func run(runner: Object) -> void:
	t = runner
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/expected/messages.json"))
	var bad: Array = []
	for case in data["parse"]:
		var got := OpenUICanonical.encode(OpenUIMessage.parse(case["raw"], case["streaming"]))
		var want := OpenUICanonical.encode(case["result"])
		if got != want:
			bad.append("%s streaming=%s\n    got:  %s\n    want: %s" % [JSON.stringify(case["raw"]), case["streaming"], got, want])
	t.check(bad.is_empty(), "message parse matches lang-core (%d cases, %d bad)" % [data["parse"].size(), bad.size()],
		"\n  ".join(PackedStringArray(bad.slice(0, 4))))
	for case in data["builds"]:
		var got := OpenUIMessage.build(case["content"], case["context"], case["attributes"], case["end"])
		t.check(got == case["result"], "message build " + JSON.stringify(case["content"]), "got:  %s\n  want: %s" % [got, case["result"]])
	var action := OpenUIMessage.action_user_message("Book it", {"name": "Ada"})
	t.check(OpenUIMessage.parse(action)["context"] == ["User clicked: Book it", {"name": "Ada"}], "action message carries form state")
	t.check(OpenUIMessage.has_lang_syntax("Sure!\nroot = Card([])") and not OpenUIMessage.has_lang_syntax("Just text"), "lang syntax detection")
