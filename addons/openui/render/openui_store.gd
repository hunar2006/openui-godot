class_name OpenUIStore
extends RefCounted
## Reactive $variable store for one rendered program.
##
## Declared defaults come from the program's `$name = value` statements.
## While the program streams, a default can change ("Ad" then "Ada"); a value
## the user has not touched follows its default.

signal changed(name: String, value: Variant)

var _values: Dictionary = {}
var _defaults: Dictionary = {}
var _touched: Dictionary = {}


func declare(defaults: Dictionary) -> void:
	for name in defaults:
		var d: Variant = defaults[name]
		var known := _defaults.has(name)
		_defaults[name] = d
		if not _values.has(name) or (known and not _touched.has(name) and not _same(_values[name], d)):
			_values[name] = OpenUIValues.deep_copy(d)
			changed.emit(name, _values[name])


func has(name: String) -> bool:
	return _values.has(name)


func get_value(name: String) -> Variant:
	return _values.get(name)


func set_value(name: String, value: Variant) -> void:
	_touched[name] = true
	if _values.has(name) and _same(_values[name], value):
		return
	_values[name] = value
	changed.emit(name, value)


## Restores declared defaults (the @Reset step).
func reset(names: Array) -> void:
	for name in names:
		_touched.erase(name)
		var d: Variant = OpenUIValues.deep_copy(_defaults.get(name))
		if _values.has(name) and _same(_values[name], d):
			continue
		_values[name] = d
		changed.emit(name, d)


func clear() -> void:
	_values.clear()
	_defaults.clear()
	_touched.clear()


func snapshot() -> Dictionary:
	return _values.duplicate(true)


static func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return OpenUIValues.is_number(a) and OpenUIValues.is_number(b) and float(a) == float(b)
	return a == b
