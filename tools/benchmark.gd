## Streams large, realistic answers into an OpenUIRenderer and reports how long
## each chunk takes. Deterministic: same text, same chunks, every run.
##   godot --headless --import
##   godot --headless -s tools/benchmark.gd [-- baseline]
##
## To compare with another version, copy this file into a checkout of it and
## run it there. Only public API is used. "digest" hashes the parse result of
## every chunk, so equal digests mean identical output. `baseline` skips the
## runaway nesting check, which versions without a depth limit fail.
extends SceneTree

const SEED := 7
const CHECK_EVERY := 25

var _failures := 0
var _cases: Array[Dictionary] = []


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var baseline := OS.get_cmdline_user_args().has("baseline")
	var info := Engine.get_version_info()
	print("OpenUI streaming benchmark%s, Godot %s, %s" % [" (baseline)" if baseline else "", info["string"], OS.get_processor_name()])
	var report := report_program(16)
	var programs := {
		"report": report,
		"fenced + rewrites": fenced_program(report),
		"long text": article_program(12),
	}
	var warm_up := _new_renderer()
	warm_up.set_text(report, true)
	warm_up.render_now()
	warm_up.queue_free()
	await process_frame

	print("%-18s %-6s %8s %8s %8s %8s %10s" % ["ms per chunk", "", "p50", "p95", "p99", "max", "total"])
	for name in programs:
		await _stream(name, programs[name])
	if not baseline:
		_check_runaway("[")
		_check_runaway("1 + ")
		if OS.get_cmdline_user_args().has("reference"):
			var file := FileAccess.open("user://benchmark.json", FileAccess.WRITE)
			file.store_string(JSON.stringify(_cases))
			print("Reference input: ", file.get_path_absolute())
	print("ok" if _failures == 0 else "%d failures" % _failures)
	quit(1 if _failures > 0 else 0)


func _new_renderer() -> OpenUIRenderer:
	var ui := OpenUIRenderer.new()
	ui.open_urls = false
	root.add_child(ui)
	return ui


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL ", label)


func _stream(name: String, text: String) -> void:
	var ui := _new_renderer()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var parse_ms: Array[float] = []
	var render_ms: Array[float] = []
	var total_ms: Array[float] = []
	var mismatches: Array[int] = []
	var cuts: Array[int] = []
	var at := 0
	while at < text.length():
		at = mini(at + rng.randi_range(4, 28), text.length())
		var complete := at == text.length()
		var so_far := text.substr(0, at)
		var t0 := Time.get_ticks_usec()
		ui.set_text(so_far, complete)
		var t1 := Time.get_ticks_usec()
		ui.render_now()
		var t2 := Time.get_ticks_usec()
		parse_ms.append((t1 - t0) / 1000.0)
		render_ms.append((t2 - t1) / 1000.0)
		total_ms.append((t2 - t0) / 1000.0)

		# Everything below is untimed.
		cuts.append(at)
		var got := _encode(ui.get_result())
		digest.update(got.to_utf8_buffer())
		if complete or parse_ms.size() % CHECK_EVERY == 0:
			var fresh := ui.library.create_stream_parser().set_text(so_far, complete)
			if _encode(fresh) != got:
				mismatches.append(at)
		await process_frame

	_print_row(name, "parse", parse_ms)
	_print_row("", "render", render_ms)
	_print_row("", "both", total_ms)
	var result := ui.get_result()
	_cases.append({"name": name, "text": text, "cuts": cuts, "final": OpenUICanonical.encode(result).sha256_text()})
	var meta: Dictionary = result["meta"]
	var controls := ui.find_children("*", "Control", true, false).size()
	print("  %d chars, %d chunks, %d statements, %d controls, digest %s" % [
		text.length(), parse_ms.size(), meta["statementCount"], controls, digest.finish().hex_encode().left(16)])
	_check(mismatches.is_empty(), "%s: streamed and fresh results differ at %s" % [name, mismatches])
	_check(result["root"] != null and not meta["incomplete"], name + ": did not finish")
	_check(meta["errors"].is_empty(), "%s: errors %s" % [name, meta["errors"]])
	_check(meta["unresolved"].is_empty() and meta["orphaned"].is_empty(), name + ": unresolved or orphaned statements")
	_check(controls > meta["statementCount"], name + ": too few controls were rendered")
	ui.queue_free()
	await process_frame


func _encode(result: Dictionary) -> String:
	return JSON.stringify(result, "", false)


func _print_row(name: String, what: String, samples: Array[float]) -> void:
	var sorted := samples.duplicate()
	sorted.sort()
	var total := 0.0
	for s in samples:
		total += s
	print("%-18s %-6s %8.2f %8.2f %8.2f %8.2f %10.1f" % [
		name, what, _percentile(sorted, 0.5), _percentile(sorted, 0.95), _percentile(sorted, 0.99), sorted[-1], total])


## Nearest rank percentile of a sorted list.
func _percentile(sorted: Array, p: float) -> float:
	return sorted[maxi(0, ceili(p * sorted.size()) - 1)]


## A model stuck in a loop must not take the finished part of the UI down.
func _check_runaway(unit: String) -> void:
	var ui := _new_renderer()
	ui.set_text("root = Stack([TextContent(\"still here\")])\nrunaway = " + unit.repeat(5000), true)
	ui.render_now()
	var result := ui.get_result()
	_check(result.get("root") is Dictionary and result["meta"]["statementCount"] == 2, "runaway \"%s\"" % unit)
	ui.queue_free()


# ---------------------------------------------------------------------------
# Programs, written the way models answer: root first, details later

static func report_program(sections: int) -> String:
	var tabs: PackedStringArray = []
	for s in sections:
		tabs.append("section%d" % s)
	var lines: PackedStringArray = [
		"root = Stack([title, summary, %s, actions])" % ", ".join(tabs),
		"title = CardHeader(\"Quarterly business review\", \"All regions, fiscal year 2026\")",
		"summary = Callout(\"info\", \"Summary\", \"Revenue grew 12% while refunds fell. See the sections below for details.\")",
	]
	for s in sections:
		lines.append_array([
			"section%d = Card([head%d, kpis%d, chart%d, table%d, notes%d])" % [s, s, s, s, s, s],
			"head%d = CardHeader(\"Region %d\", \"Revenue, orders and returns\")" % [s, s + 1],
			"kpis%d = Stack([kpiA%d, kpiB%d], \"row\", \"m\")" % [s, s, s],
			"kpiA%d = Card([TextContent(\"Revenue\", \"small\"), TextContent(\"$%d.4k\", \"large-heavy\")], \"sunk\")" % [s, 40 + s * 3],
			"kpiB%d = Card([TextContent(\"Orders\", \"small\"), TextContent(\"%d,204\", \"large-heavy\")], \"sunk\")" % [s, 3 + s],
			"chart%d = BarChart(months%d, [online%d, retail%d], \"grouped\", \"Month\", \"Revenue (k)\")" % [s, s, s, s],
			"months%d = [\"Jan\", \"Feb\", \"Mar\", \"Apr\", \"May\", \"Jun\"]" % s,
			"online%d = Series(\"Online\", [%d, 19, 27, 31, 38, 42])" % [s, 12 + s],
			"retail%d = Series(\"Retail\", [%d, 11, 15, 14, 18, 21])" % [s, 8 + s],
			"table%d = Table([Col(\"Product\", names%d), Col(\"Units\", units%d, \"number\"), Col(\"Margin\", margins%d)])" % [s, s, s, s],
			"names%d = [\"Desk lamp\", \"Oak chair\", \"Wool rug\", \"Wall clock\", \"Floor mirror\"]" % s,
			"units%d = [%d, 388, 210, 167, 92]" % [s, 421 + s],
			"margins%d = [\"42%%\", \"38%%\", \"51%%\", \"29%%\", \"33%%\"]" % s,
			"notes%d = TextContent(\"Region %d beat its target. **Online** orders grew fastest, and returns stayed under \\\"two percent\\\" for the third quarter in a row.\")" % [s, s + 1],
		])
	lines.append("actions = Buttons([Button(\"Export\", @ToAssistant(\"Export this report\"), \"primary\"), Button(\"Compare years\", @ToAssistant(\"Compare with last year\"), \"secondary\")])")
	return "\n".join(lines)


static func fenced_program(program: String) -> String:
	return "Here is the report you asked for:\n\n```openui-lang\n// Overview first, then one card per region\n%s\n# Corrections\nhead0 = CardHeader(\"Region 1 (restated)\", \"Audited numbers\")\nunits1 = [431, 397, 221, 170, 95]\n```\n\nLet me know if you want another breakdown." % program


static func article_program(paragraphs: int) -> String:
	var names: PackedStringArray = []
	var lines: PackedStringArray = []
	var body := "Streaming interfaces feel faster because people start reading before the answer is finished. "
	for p in paragraphs:
		names.append("part%d" % p)
		lines.append("part%d = MarkDownRenderer(\"## Part %d\\n\\n%s\\n\\n- First point\\n- Second point with `code`\")" % [p, p + 1, body.repeat(8)])
	return "root = Stack([%s])\n%s" % [", ".join(names), "\n".join(lines)]
