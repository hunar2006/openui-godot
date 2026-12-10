## Parses OpenUI Lang files and reports errors, unresolved refs and orphans.
## Usage: godot --headless -s tools/check_oui.gd -- path/to/file.oui [more.oui ...]
extends SceneTree


func _init() -> void:
	var lib := OpenUILibrary.default_library()
	var parser := lib.get_parser()
	var failed := 0
	for path in OS.get_cmdline_user_args():
		var text := FileAccess.get_file_as_string(path)
		var result: Dictionary = parser.parse(text)
		var meta: Dictionary = result.get("meta", {})
		var errors: Array = meta.get("errors", [])
		var bad: bool = result.get("root") == null or not errors.is_empty() \
			or not (meta.get("unresolved", []) as Array).is_empty()
		if bad:
			failed += 1
		print("%s %s statements=%d errors=%d unresolved=%s orphaned=%s" % [
			"FAIL" if bad else "ok  ", path, meta.get("statementCount", 0), errors.size(),
			meta.get("unresolved", []), meta.get("orphaned", [])])
		for e in errors:
			print("    ", e)
	quit(1 if failed > 0 else 0)
