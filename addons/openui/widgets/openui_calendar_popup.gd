class_name OpenUICalendarPopup
extends PopupPanel
## A small month calendar used by DatePicker. Emits [signal picked] with an
## ISO date (YYYY-MM-DD).

signal picked(date: String)

var _year := 2026
var _month := 1
var _title: Label
var _grid: GridContainer


## Shared by typed DatePicker entries and editable date cells.
static func valid_day(year: int, month: int, day: int) -> bool:
	if year < 1 or year > 9999 or month < 1 or month > 12:
		return false
	var leap := (year % 4 == 0 and year % 100 != 0) or year % 400 == 0
	return day >= 1 and day <= [31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]


## Opens a calendar next to [param anchor] and calls [param on_pick].
static func open(anchor: Control, current: String, on_pick: Callable) -> OpenUICalendarPopup:
	var popup := OpenUICalendarPopup.new()
	var now := Time.get_date_dict_from_system()
	popup._year = now["year"]
	popup._month = now["month"]
	var parts := current.split("-")
	if parts.size() == 3 and parts[0].is_valid_int() and parts[1].is_valid_int():
		popup._year = parts[0].to_int()
		popup._month = clampi(parts[1].to_int(), 1, 12)
	popup.picked.connect(on_pick)
	popup.popup_hide.connect(popup.queue_free)
	anchor.add_child(popup)
	popup.popup(Rect2i(Vector2i(anchor.get_screen_position()) + Vector2i(0, int(anchor.size.y)), Vector2i(260, 0)))
	return popup


func _init() -> void:
	var box := VBoxContainer.new()
	add_child(box)
	var head := HBoxContainer.new()
	var prev := Button.new()
	prev.text = OpenUIIcons.glyph("chevron-left", "‹")
	prev.flat = true
	prev.pressed.connect(func() -> void: _shift(-1))
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var next := Button.new()
	next.text = OpenUIIcons.glyph("chevron-right", "›")
	next.flat = true
	next.pressed.connect(func() -> void: _shift(1))
	head.add_child(prev)
	head.add_child(_title)
	head.add_child(next)
	box.add_child(head)
	_grid = GridContainer.new()
	_grid.columns = 7
	box.add_child(_grid)


func _ready() -> void:
	_fill()


func _shift(delta: int) -> void:
	_month += delta
	if _month < 1:
		_month = 12
		_year -= 1
	elif _month > 12:
		_month = 1
		_year += 1
	_fill()


func _fill() -> void:
	for c in _grid.get_children():
		c.queue_free()
	const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
	_title.text = "%s %d" % [MONTHS[_month - 1], _year]
	for d in ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]:
		var l := Label.new()
		l.text = d
		l.theme_type_variation = &"OpenUISmall"
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_grid.add_child(l)
	var first := Time.get_unix_time_from_datetime_dict({"year": _year, "month": _month, "day": 1})
	var weekday: int = (Time.get_datetime_dict_from_unix_time(first)["weekday"] + 6) % 7
	var next_month := Time.get_unix_time_from_datetime_dict({"year": _year + (1 if _month == 12 else 0), "month": 1 if _month == 12 else _month + 1, "day": 1})
	var days := int((next_month - first) / 86400)
	for i in weekday:
		_grid.add_child(Control.new())
	for day in range(1, days + 1):
		var b := Button.new()
		b.text = str(day)
		b.flat = true
		b.custom_minimum_size = Vector2(32, 28)
		var date := "%04d-%02d-%02d" % [_year, _month, day]
		b.pressed.connect(func() -> void:
			picked.emit(date)
			hide())
		_grid.add_child(b)
