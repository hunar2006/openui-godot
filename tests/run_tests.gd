extends SceneTree
## Headless test runner.
##   godot --headless --import
##   godot --headless -s tests/run_tests.gd [-- fixture_name | suites] [--quick]
##
## Parses every fixture in tests/fixtures with the GDScript parser and compares
## the result with the lang-core output stored in tests/expected, for the full
## text and for every prefix (one shot parse and incremental streaming).

const FIXTURES := "res://tests/fixtures/"
const EXPECTED := "res://tests/expected/"
const LIBRARY := "res://addons/openui/library/openui_default_library.json"

var _failures := 0
var _checks := 0


func _initialize() -> void:
	# The root viewport becomes ready after _initialize, so scenes added to it
	# only get _ready() calls if the tests start on the first frame.
	_main.call_deferred()


func _main() -> void:
	var args := OS.get_cmdline_user_args()
	var only := ""
	var quick := false
	var at := -1
	for a in args:
		if a.begins_with("--at="):
			at = int(a.substr(5))
		elif a == "--quick":
			quick = true
		elif not a.begins_with("-"):
			only = a
	var lib: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LIBRARY))
	var started := Time.get_ticks_msec()
	if at >= 0:
		_dump(lib, only, at)
		quit(0)
		return
	if only != "suites":
		_test_parser_fixtures(lib, only, quick)
	if only == "" or only == "suites":
		for suite in ["library", "message", "runtime", "tools", "content", "form_stream", "language", "stream_controls", "chart_parity", "layout", "review_fixes", "market"]:
			await _run_suite("res://tests/test_%s.gd" % suite)
	print("\n%d checks, %d failures, %.1fs" % [_checks, _failures, (Time.get_ticks_msec() - started) / 1000.0])
	quit(1 if _failures > 0 else 0)


func check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, ("\n  " + detail) if detail != "" else "")


func _run_suite(path: String) -> void:
	if not ResourceLoader.exists(path):
		check(false, "missing suite: " + path)
		return
	var suite: Object = load(path).new()
	await suite.call("run", self)


func _test_parser_fixtures(lib: Dictionary, only: String, quick: bool) -> void:
	var files := DirAccess.get_files_at(FIXTURES)
	for file in files:
		if not file.ends_with(".oui"):
			continue
		var name := file.get_basename()
		if only != "" and name != only:
			continue
		var text := FileAccess.get_file_as_string(FIXTURES + file)
		var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EXPECTED + name + ".json"))
		var parser := OpenUIParser.from_json_schema(lib["schema"], lib["root"])
		var stream := OpenUIStreamParser.new(parser)
		var t0 := Time.get_ticks_msec()

		var full := OpenUICanonical.encode(parser.parse(text))
		check(full == expected["full"], name + " full text", _diff(full, expected["full"]))

		var parse_md5: Array = expected["parse_prefix_md5"]
		var stream_md5: Array = expected["stream_prefix_md5"]
		var parse_bad := []
		var stream_bad := []
		var step := 7 if quick else 1
		for i in range(0, text.length() + 1):
			var prefix := text.substr(0, i)
			var s := OpenUICanonical.encode(stream.set_text(prefix, false))
			if s.md5_text().substr(0, 16) != stream_md5[i]:
				stream_bad.append(i)
			if i % step == 0 or i == text.length():
				var p := OpenUICanonical.encode(parser.parse(prefix))
				if p.md5_text().substr(0, 16) != parse_md5[i]:
					parse_bad.append(i)
		check(parse_bad.is_empty(), "%s parse prefixes (%d bad)" % [name, parse_bad.size()], _first(parse_bad))
		check(stream_bad.is_empty(), "%s stream prefixes (%d bad)" % [name, stream_bad.size()], _first(stream_bad))
		var done := OpenUICanonical.encode(stream.set_text(text, true))
		check(done == expected["stream_complete"], name + " stream complete", _diff(done, expected["stream_complete"]))
		print("%-28s %4d prefixes  %5d ms" % [name, text.length() + 1, Time.get_ticks_msec() - t0])


## Prints the canonical results for one prefix, for comparing with
## `node tools/gen_fixtures.mjs NAME N`.
func _dump(lib: Dictionary, name: String, at: int) -> void:
	var text := FileAccess.get_file_as_string(FIXTURES + name + ".oui")
	var parser := OpenUIParser.from_json_schema(lib["schema"], lib["root"])
	print("parse:  " + OpenUICanonical.encode(parser.parse(text.substr(0, at))))
	var stream := OpenUIStreamParser.new(parser)
	var r := {}
	for i in at + 1:
		r = stream.set_text(text.substr(0, i), false)
	print("stream: " + OpenUICanonical.encode(r))


func _first(bad: Array) -> String:
	if bad.is_empty():
		return ""
	return "first bad prefix lengths: " + str(bad.slice(0, 8))


func _diff(got: String, want: String) -> String:
	if got == want:
		return ""
	var i := 0
	while i < got.length() and i < want.length() and got[i] == want[i]:
		i += 1
	var from := maxi(0, i - 60)
	return "at char %d\n  got:  ...%s\n  want: ...%s" % [i, got.substr(from, 200), want.substr(from, 200)]
