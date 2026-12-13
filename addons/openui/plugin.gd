@tool
extends EditorPlugin
## The nodes register through class_name and @icon. Include the two runtime
## data files even when a game exports only selected scenes.

class OpenUIExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "OpenUI"

	func _export_begin(_features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
		for file in ["res://addons/openui/library/openui_default_library.json",
				"res://addons/openui/icons/lucide/lucide_codepoints.json"]:
			add_file(file, FileAccess.get_file_as_bytes(file), false)


var _exporter := OpenUIExport.new()


func _enter_tree() -> void:
	add_export_plugin(_exporter)


func _exit_tree() -> void:
	remove_export_plugin(_exporter)
