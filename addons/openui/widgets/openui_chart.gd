@tool
class_name OpenUIChart
extends Control
## Chart drawn with Control._draw(): bar, horizontal bar, line, area, radar,
## pie, radial, single stacked bar and scatter. Colors, grid and labels come
## from the "OpenUIChart" theme type, so charts follow the active theme.
## Data changes animate in, which looks good while values stream.

enum Kind { BAR, HORIZONTAL_BAR, LINE, AREA, RADAR, PIE, RADIAL, STACKED_BAR, SCATTER }

@export var kind: Kind = Kind.BAR:
	set(v):
		if kind != v:
			kind = v
			queue_redraw()
## "grouped"/"stacked" for bars, "linear"/"natural"/"step" for lines and
## areas, "pie"/"donut" for pies.
@export var variant := "":
	set(v):
		if variant != v:
			variant = v
			queue_redraw()
@export var x_label := "":
	set(v):
		if x_label != v:
			x_label = v
			queue_redraw()
@export var y_label := "":
	set(v):
		if y_label != v:
			y_label = v
			queue_redraw()
## React UI 0.20.3 keeps z but draws uniform dots. Opt in for a bubble plot.
@export var scale_scatter_bubbles := false:
	set(v):
		if scale_scatter_bubbles != v:
			scale_scatter_bubbles = v
			queue_redraw()
## Pie appearance: "circular" or "semiCircular".
@export var appearance := "circular":
	set(v):
		if appearance != v:
			appearance = v
			queue_redraw()

var labels: PackedStringArray = []
## [{"name": String, "values": Array}] for bar, line, area and radar charts.
var series: Array = []
## Values for pie, radial and single stacked bar charts.
var values: Array = []
## [{"name": String, "points": [Vector3]}] for scatter charts.
var datasets: Array = []
## True while the enclosing OpenUIRenderer is still streaming.
var streaming := false
## Enables the initial grow-in and post-stream dataset transition animation.
var animate_changes := true

var _progress := 1.0
var _tween: Tween
var _signature := ""
var _data_hash := 0
var _had_data := false
var _was_streaming := false

const PAD := 8.0
const CATEGORY_WIDTH := 90.0
const SCATTER_BASE_RADIUS := 4.0
const SCATTER_MIN_BUBBLE_RADIUS := 5.0
const SCATTER_MAX_BUBBLE_RADIUS := 14.0
const SCATTER_SINGLE_BUBBLE_RADIUS := 7.0
const SCATTER_SNAP_RADIUS := 30.0


func _init() -> void:
	custom_minimum_size = Vector2(240, 220)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS


## Sets all data at once; animates on first drawable data and post-stream
## dataset changes without resetting to zero on every streamed chunk.
func set_data(p_labels: Array, p_series: Array = [], p_values: Array = [], p_datasets: Array = []) -> void:
	var next_labels := PackedStringArray()
	next_labels.resize(p_labels.size())
	for i in p_labels.size():
		next_labels[i] = OpenUIValues.display(p_labels[i])
	var data_hash := hash([next_labels, p_series, p_values, p_datasets])
	var changed := data_hash != _data_hash
	labels = next_labels
	series = p_series
	values = p_values
	datasets = p_datasets
	_data_hash = data_hash
	var has_data := _has_drawable_data()
	var sig := "%d|%d|%d|%d" % [labels.size(), series.size(), values.size(), datasets.size()]
	if has_data:
		var first_data := not _had_data
		var interactive_change := (not streaming) and (not _was_streaming) and sig != _signature
		_had_data = true
		_signature = sig
		if (first_data or interactive_change) and animate_changes and is_inside_tree():
			_animate()
		elif not animate_changes:
			_finish_animation()
	else:
		_had_data = false
		_signature = sig
		_finish_animation()
	_was_streaming = streaming
	if changed:
		queue_redraw()


func _animate() -> void:
	if _tween != null:
		_tween.kill()
	_progress = 0.0
	_tween = create_tween()
	_tween.tween_method(func(p: float) -> void:
		_progress = p
		queue_redraw(), 0.0, 1.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _finish_animation() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	_progress = 1.0


func _has_drawable_data() -> bool:
	match kind:
		Kind.PIE, Kind.STACKED_BAR:
			for v in values:
				if _num(v) > 0.0:
					return true
			return false
		Kind.RADIAL:
			return not values.is_empty()
		Kind.SCATTER:
			for d in datasets:
				for p in _dataset_points(d):
					if p is Vector3 and is_finite(p.x) and is_finite(p.y):
						return true
			return false
		Kind.RADAR:
			if labels.is_empty() or series.is_empty():
				return false
			for s in series:
				var vals := _series_values(s)
				for i in mini(labels.size(), vals.size()):
					if _chart_number(vals[i]) != null:
						return true
			return false
		_:
			if labels.is_empty() or series.is_empty():
				return false
			for s in series:
				var vals := _series_values(s)
				for i in mini(labels.size(), vals.size()):
					if _chart_number(vals[i]) != null:
						return true
			return false


static func _series_values(s: Variant) -> Array:
	if s is Dictionary:
		var v: Variant = s.get("values")
		if v is Array:
			return v
	return []


static func _dataset_points(d: Variant) -> Array:
	if d is Dictionary:
		var p: Variant = d.get("points")
		if p is Array:
			return p
	return []


func _color(i: int) -> Color:
	var c := get_theme_color("series_%d" % (i % 8), "OpenUIChart")
	return c if c != Color(0, 0, 0, 1) or has_theme_color("series_0", "OpenUIChart") else Color.from_hsv(fmod(0.62 + i * 0.13, 1.0), 0.55, 0.95)


func _font() -> Font:
	return get_theme_default_font()


func _font_size() -> int:
	var s := get_theme_font_size("font_size", "OpenUIChart")
	return s if s > 0 else 12


func _text(pos: Vector2, text: String, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var font := _font()
	if font != null:
		draw_string(font, pos, text, align, width, _font_size(), color)


## Converts a raw series cell to a finite float, or null when missing.
static func _chart_number(v: Variant) -> Variant:
	if v == null:
		return null
	if v is bool:
		return 1.0 if v else 0.0
	if OpenUIValues.is_number(v):
		var f := float(v)
		return f if is_finite(f) else null
	if v is String or v is StringName:
		var s := String(v).strip_edges()
		if s.is_empty():
			return null
		var f := OpenUIValues.js_string_to_number(s)
		return f if is_finite(f) else null
	return null


static func _num(v: Variant) -> float:
	var parsed: Variant = _chart_number(v)
	return float(parsed) if parsed != null else 0.0


## Returns null when every axis is present, or contiguous runs of present axis
## indices around the radar circle (starting after a missing axis so no run
## splits across index 0).
static func radar_present_runs(present: Array) -> Variant:
	var n := present.size()
	var first_missing := -1
	for i in n:
		if not bool(present[i]):
			first_missing = i
			break
	if first_missing == -1:
		return null
	var runs: Array = []
	var run: Array = []
	for step in range(1, n + 1):
		var i := (first_missing + step) % n
		if bool(present[i]):
			run.append(i)
		elif not run.is_empty():
			runs.append(run)
			run = []
	if not run.is_empty():
		runs.append(run)
	return runs


func _draw() -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	var rect := Rect2(Vector2.ZERO, size)
	var legend_h := _draw_legend(rect)
	rect = Rect2(rect.position + Vector2(0, legend_h), rect.size - Vector2(0, legend_h))
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	match kind:
		Kind.BAR, Kind.LINE, Kind.AREA:
			_draw_cartesian(rect)
		Kind.HORIZONTAL_BAR:
			_draw_horizontal(rect)
		Kind.RADAR:
			_draw_radar(rect)
		Kind.PIE:
			_draw_pie(rect)
		Kind.RADIAL:
			_draw_radial(rect)
		Kind.STACKED_BAR:
			_draw_stacked_bar(rect)
		Kind.SCATTER:
			_draw_scatter(rect)


func _legend_items() -> PackedStringArray:
	var out := PackedStringArray()
	match kind:
		Kind.PIE, Kind.RADIAL, Kind.STACKED_BAR:
			return labels
		Kind.SCATTER:
			for d in datasets:
				out.append(OpenUIValues.display(d.get("name", "")) if d is Dictionary else "")
			return out
	for s in series:
		out.append(OpenUIValues.display(s.get("name", "")) if s is Dictionary else "")
	if out.size() == 1 and out[0].is_empty():
		out.clear()
	return out


func _max_legend_height() -> float:
	return maxf(size.y * 0.4, float(_font_size()) + PAD + 10.0)


func _layout_legend(width: float, max_height: float) -> Dictionary:
	var items := _legend_items()
	if items.is_empty() or width <= PAD * 2.0:
		return {"entries": [], "height": 0.0}
	var font := _font()
	if font == null:
		return {"entries": [], "height": 0.0}
	var fs := _font_size()
	var line_step := float(fs) + 6.0
	var x := PAD
	var y := PAD + float(fs)
	var entries: Array[Dictionary] = []
	for i in items.size():
		var item_text: String = items[i]
		var w := font.get_string_size(item_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if x + w + 24.0 > width and x > PAD:
			var next_y := y + line_step
			if max_height > 0.0 and next_y + 8.0 > max_height:
				break
			x = PAD
			y = next_y
		entries.append({"index": i, "text": item_text, "x": x, "y": y})
		x += w + 30.0
	var h := y + 8.0
	if max_height > 0.0:
		h = minf(h, max_height)
	return {"entries": entries, "height": h}


func _draw_legend(rect: Rect2) -> float:
	var layout := _layout_legend(rect.size.x, _max_legend_height())
	var entries: Array = layout["entries"]
	if entries.is_empty():
		return 0.0
	var fs := _font_size()
	var label_color := get_theme_color("label", "OpenUIChart")
	for entry in entries:
		var x: float = entry["x"]
		var y: float = entry["y"]
		var idx: int = entry["index"]
		draw_rect(Rect2(x, y - fs * 0.75, 10, 10), _color(idx))
		_text(Vector2(x + 14, y), String(entry["text"]), label_color)
	return float(layout["height"])


func _value_range(stacked: bool) -> Vector2:
	var lo := 0.0
	var hi := 0.0
	for i in labels.size():
		var pos := 0.0
		var neg := 0.0
		for s in series:
			var vals := _series_values(s)
			var parsed: Variant = _chart_number(vals[i]) if i < vals.size() else null
			if parsed == null:
				continue
			var v := float(parsed)
			if stacked:
				if v >= 0.0:
					pos += v
				else:
					neg += v
			else:
				hi = maxf(hi, v)
				lo = minf(lo, v)
		if stacked:
			hi = maxf(hi, pos)
			lo = minf(lo, neg)
	return _nice_range(lo, hi)


## Rounds a value range out to whole ticks of a 1, 2, 2.5 or 5 step.
static func _nice_range(lo: float, hi: float) -> Vector2:
	if not is_finite(lo):
		lo = 0.0
	if not is_finite(hi):
		hi = 1.0
	if hi <= lo:
		hi = lo + 1.0
	var step := _nice_step(hi - lo)
	var out_lo := floorf(lo / step) * step
	var out_hi := ceilf(hi / step) * step
	if out_hi <= out_lo or not is_finite(out_lo) or not is_finite(out_hi):
		return Vector2(0.0, 1.0)
	return Vector2(out_lo, out_hi)


static func _nice_step(span: float) -> float:
	var safe_span := span if is_finite(span) and span > 1e-9 else 1.0
	var raw := safe_span / 4.0
	var e := pow(10.0, floor(log(raw) / log(10.0)))
	if not is_finite(e) or e <= 0.0:
		return 1.0
	for m in [1.0, 2.0, 2.5, 5.0, 10.0]:
		if raw <= m * e + 1e-9:
			return m * e
	return 10.0 * e


static func _nice(v: float) -> float:
	if not is_finite(v) or v <= 0.0:
		return 1.0 if not is_finite(v) else v
	var e := pow(10.0, floor(log(v) / log(10.0)))
	if not is_finite(e) or e <= 0.0:
		return v
	for m in [1.0, 2.0, 2.5, 5.0, 10.0]:
		if v <= m * e:
			return m * e
	return v


func _plot_rect(rect: Rect2) -> Rect2:
	var fs := _font_size()
	var tick_width := CATEGORY_WIDTH if kind == Kind.HORIZONTAL_BAR else 44.0
	var left := tick_width + (fs + 4.0 if y_label != "" else 0.0)
	var bottom := fs * 2.0 + 6.0 + (fs + 4.0 if x_label != "" else 0.0)
	return Rect2(rect.position + Vector2(left, PAD), rect.size - Vector2(left + PAD * 2, bottom + PAD))


func _draw_axes(plot: Rect2, lo: float, hi: float, vertical_values: bool) -> void:
	var span := hi - lo
	if plot.size.x <= 1.0 or plot.size.y <= 1.0 or span <= 0.0 or not is_finite(span):
		return
	var grid := get_theme_color("grid", "OpenUIChart")
	var label_color := get_theme_color("label", "OpenUIChart")
	var fs := _font_size()
	var ticks := clampi(roundi(span / _nice_step(span)), 1, 10)
	for t in ticks + 1:
		var f := float(t) / ticks
		var v := lo + span * f
		if vertical_values:
			var y := plot.end.y - plot.size.y * f
			draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), grid, 1.0)
			_text(Vector2(plot.position.x - 42, y + fs * 0.35), _short(v), label_color, HORIZONTAL_ALIGNMENT_RIGHT, 38)
		else:
			var x := plot.position.x + plot.size.x * f
			draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), grid, 1.0)
			_text(Vector2(x - 30, plot.end.y + fs + 4), _short(v), label_color, HORIZONTAL_ALIGNMENT_CENTER, 60)
	if x_label != "":
		_text(Vector2(plot.position.x, size.y - 4), x_label, label_color, HORIZONTAL_ALIGNMENT_CENTER, plot.size.x)
	if y_label != "":
		draw_set_transform(Vector2(fs, plot.get_center().y), -PI / 2.0)
		_text(Vector2(-plot.size.y / 2.0, 0), y_label, label_color, HORIZONTAL_ALIGNMENT_CENTER, plot.size.y)
		draw_set_transform(Vector2.ZERO)


static func _short(v: float) -> String:
	if not is_finite(v):
		return "0"
	var a := absf(v)
	if a >= 1e9:
		return OpenUIValues.format_number(snappedf(v / 1e9, 0.1)) + "B"
	if a >= 1e6:
		return OpenUIValues.format_number(snappedf(v / 1e6, 0.1)) + "M"
	if a >= 1e4:
		return OpenUIValues.format_number(snappedf(v / 1e3, 0.1)) + "k"
	return OpenUIValues.format_number(snappedf(v, 0.01))


func _draw_cartesian(rect: Rect2) -> void:
	var n := labels.size()
	if n == 0 or series.is_empty():
		return
	var plot := _plot_rect(rect)
	if plot.size.x <= 1.0 or plot.size.y <= 1.0:
		return
	var stacked := kind == Kind.BAR and variant == "stacked"
	var r := _value_range(stacked)
	var span := r.y - r.x
	if span <= 0.0 or not is_finite(span):
		span = 1.0
	_draw_axes(plot, r.x, r.y, true)
	var label_color := get_theme_color("label", "OpenUIChart")
	var slot := plot.size.x / n
	var to_y := func(v: float) -> float: return plot.end.y - (v - r.x) / span * plot.size.y * _progress
	var zero_y: float = to_y.call(0.0)
	var every := maxi(1, ceili(n * 60.0 / maxf(plot.size.x, 1.0)))
	for i in n:
		if i % every == 0:
			_text(Vector2(plot.position.x + slot * i, plot.end.y + _font_size() + 4), labels[i], label_color, HORIZONTAL_ALIGNMENT_CENTER, slot * every)
	if kind == Kind.BAR:
		var group_w := slot * 0.72
		var bar_w := group_w if stacked else group_w / series.size()
		for i in n:
			var base_pos := 0.0
			var base_neg := 0.0
			for si in series.size():
				var vals := _series_values(series[si])
				var parsed: Variant = _chart_number(vals[i]) if i < vals.size() else null
				if parsed == null:
					continue
				var v := float(parsed)
				var x := plot.position.x + slot * i + (slot - group_w) / 2.0 + (0.0 if stacked else bar_w * si)
				var y0: float = zero_y
				var y1: float
				if stacked:
					if v >= 0.0:
						y0 = to_y.call(base_pos)
						base_pos += v
						y1 = to_y.call(base_pos)
					else:
						y0 = to_y.call(base_neg)
						base_neg += v
						y1 = to_y.call(base_neg)
				else:
					y1 = to_y.call(v)
				var h := absf(y1 - y0)
				if h > 0.0:
					var top := minf(y0, y1)
					draw_rect(Rect2(x + 1, top, maxf(bar_w - 2, 1), h), _color(si))
		return
	for si in series.size():
		var vals := _series_values(series[si])
		var pts := PackedVector2Array()
		for i in mini(n, vals.size()):
			var parsed: Variant = _chart_number(vals[i])
			if parsed == null:
				_draw_segment(pts, zero_y, _color(si))
				pts.clear()
				continue
			pts.append(Vector2(plot.position.x + slot * (i + 0.5), to_y.call(float(parsed))))
		_draw_segment(pts, zero_y, _color(si))


func _draw_segment(pts: PackedVector2Array, zero_y: float, color: Color) -> void:
	if pts.size() >= 2:
		var path := _shape_line(pts)
		if kind == Kind.AREA and _progress > 0.001:
			_draw_area_fill(path, zero_y, Color(color, 0.22))
		draw_polyline(path, color, 2.5, true)
	for p in pts:
		draw_circle(p, 3.0, color)


func _draw_area_fill(path: PackedVector2Array, zero_y: float, fill: Color) -> void:
	for k in path.size() - 1:
		var p0 := path[k]
		var p1 := path[k + 1]
		if absf(p1.x - p0.x) <= 0.001:
			continue
		var d0 := p0.y - zero_y
		var d1 := p1.y - zero_y
		if absf(d0) < 0.01 and absf(d1) < 0.01:
			continue
		if absf(d0) < 0.01:
			draw_colored_polygon(PackedVector2Array([Vector2(p0.x, zero_y), p1, Vector2(p1.x, zero_y)]), fill)
		elif absf(d1) < 0.01:
			draw_colored_polygon(PackedVector2Array([p0, Vector2(p1.x, zero_y), Vector2(p0.x, zero_y)]), fill)
		elif (d0 < 0.0 and d1 < 0.0) or (d0 > 0.0 and d1 > 0.0):
			draw_colored_polygon(PackedVector2Array([p0, p1, Vector2(p1.x, zero_y), Vector2(p0.x, zero_y)]), fill)
		else:
			var t := d0 / (d0 - d1)
			var mid_x := lerpf(p0.x, p1.x, t)
			var mid := Vector2(mid_x, zero_y)
			if absf(mid_x - p0.x) > 0.001:
				draw_colored_polygon(PackedVector2Array([p0, mid, Vector2(p0.x, zero_y)]), fill)
			if absf(p1.x - mid_x) > 0.001:
				draw_colored_polygon(PackedVector2Array([mid, p1, Vector2(p1.x, zero_y)]), fill)


func _shape_line(pts: PackedVector2Array) -> PackedVector2Array:
	if variant == "step" and pts.size() > 1:
		var out := PackedVector2Array([pts[0]])
		for i in range(1, pts.size()):
			out.append(Vector2(pts[i].x, pts[i - 1].y))
			out.append(pts[i])
		return out
	if variant == "natural" and pts.size() > 2:
		var curve := Curve2D.new()
		for i in pts.size():
			var prev := pts[maxi(i - 1, 0)]
			var next := pts[mini(i + 1, pts.size() - 1)]
			var tangent := (next - prev) * 0.18
			curve.add_point(pts[i], -tangent, tangent)
		return curve.tessellate(4, 3)
	return pts


func _draw_horizontal(rect: Rect2) -> void:
	var n := labels.size()
	if n == 0 or series.is_empty():
		return
	var fs := _font_size()
	var plot := _plot_rect(rect)
	if plot.size.x <= 1.0 or plot.size.y <= 1.0:
		return
	var stacked := variant == "stacked"
	var r := _value_range(stacked)
	var span := r.y - r.x
	if span <= 0.0 or not is_finite(span):
		span = 1.0
	_draw_axes(plot, r.x, r.y, false)
	var label_color := get_theme_color("label", "OpenUIChart")
	var slot := plot.size.y / n
	var to_x := func(v: float) -> float: return plot.position.x + (v - r.x) / span * plot.size.x * _progress
	var every := maxi(1, ceili(n * (float(fs) + 4.0) / maxf(plot.size.y, 1.0)))
	for i in n:
		if i % every == 0:
			_text(Vector2(plot.position.x - CATEGORY_WIDTH, plot.position.y + slot * (i + 0.5) + fs * 0.35), labels[i], label_color, HORIZONTAL_ALIGNMENT_RIGHT, CATEGORY_WIDTH - PAD)
		var group_h := slot * 0.7
		var bar_h := group_h if stacked else group_h / series.size()
		var base_pos := 0.0
		var base_neg := 0.0
		for si in series.size():
			var vals := _series_values(series[si])
			var parsed: Variant = _chart_number(vals[i]) if i < vals.size() else null
			if parsed == null:
				continue
			var v := float(parsed)
			var y := plot.position.y + slot * i + (slot - group_h) / 2.0 + (0.0 if stacked else bar_h * si)
			var x0: float
			var x1: float
			if stacked:
				if v >= 0.0:
					x0 = to_x.call(base_pos)
					base_pos += v
					x1 = to_x.call(base_pos)
				else:
					x0 = to_x.call(base_neg)
					base_neg += v
					x1 = to_x.call(base_neg)
			else:
				x0 = to_x.call(0.0)
				x1 = to_x.call(v)
			var w := absf(x1 - x0)
			if w > 0.0:
				draw_rect(Rect2(minf(x0, x1), y + 1, w, maxf(bar_h - 2, 1)), _color(si))


func _radar_geometry(rect: Rect2) -> Dictionary:
	return {
		"center": rect.get_center(),
		"radius": minf(rect.size.x, rect.size.y) * 0.35,
	}


func _draw_radar_sector(center: Vector2, a: Vector2, b: Vector2, ra: float, rb: float, fill: Color) -> void:
	if _progress <= 0.001 or ra <= 0.05 or rb <= 0.05 or absf((a - center).cross(b - center)) <= 0.5:
		return
	draw_colored_polygon(PackedVector2Array([center, a, b]), fill)


func _draw_radar(rect: Rect2) -> void:
	var n := labels.size()
	if n < 1:
		return
	var geom := _radar_geometry(rect)
	var center: Vector2 = geom["center"]
	var radius: float = geom["radius"]
	if radius <= 1.0:
		return
	var grid := get_theme_color("grid", "OpenUIChart")
	var label_color := get_theme_color("label", "OpenUIChart")
	var hi := 0.0
	for s in series:
		var vals := _series_values(s)
		for i in mini(n, vals.size()):
			var parsed: Variant = _chart_number(vals[i])
			if parsed != null:
				hi = maxf(hi, float(parsed))
	hi = _nice(hi) if hi > 0.0 else 1.0
	var dir := func(i: int) -> Vector2: return Vector2.from_angle(-PI / 2.0 + TAU * float(i) / float(n))
	for ring in range(1, 5):
		var rr := radius * float(ring) / 4.0
		if n >= 3:
			var ring_pts := PackedVector2Array()
			for i in n + 1:
				ring_pts.append(center + dir.call(i % n) * rr)
			draw_polyline(ring_pts, grid, 1.0, true)
		else:
			draw_arc(center, rr, 0.0, TAU, 48, grid, 1.0, true)
	var fs := _font_size()
	for i in n:
		var d: Vector2 = dir.call(i)
		draw_line(center, center + d * radius, grid, 1.0)
		var lp: Vector2 = center + d * (radius + 14.0)
		if absf(d.x) < 0.1:
			var y_off := -4.0 if d.y < 0.0 else float(fs) + 2.0
			_text(Vector2(lp.x - 60.0, lp.y + y_off), labels[i], label_color, HORIZONTAL_ALIGNMENT_CENTER, 120.0)
		elif d.x > 0.0:
			var avail := maxf(rect.end.x - lp.x - PAD, 24.0)
			_text(Vector2(lp.x, lp.y + float(fs) * 0.35), labels[i], label_color, HORIZONTAL_ALIGNMENT_LEFT, avail)
		else:
			var avail := maxf(lp.x - rect.position.x - PAD, 24.0)
			_text(Vector2(lp.x - avail, lp.y + float(fs) * 0.35), labels[i], label_color, HORIZONTAL_ALIGNMENT_RIGHT, avail)
	for si in series.size():
		var vals := _series_values(series[si])
		var present: Array = []
		present.resize(n)
		var vertices: Array[Vector2] = []
		vertices.resize(n)
		var radii := PackedFloat32Array()
		radii.resize(n)
		for i in n:
			var parsed: Variant = _chart_number(vals[i]) if i < vals.size() else null
			if parsed == null:
				present[i] = false
				vertices[i] = center
				radii[i] = 0.0
			else:
				present[i] = true
				var v := maxf(float(parsed), 0.0)
				var vr := radius * (v / hi) * _progress
				radii[i] = vr
				vertices[i] = center + dir.call(i) * vr
		var color := _color(si)
		var fill := Color(color, 0.2)
		var runs: Variant = radar_present_runs(present)
		if runs == null:
			if n >= 3:
				for i in n:
					var j := (i + 1) % n
					_draw_radar_sector(center, vertices[i], vertices[j], radii[i], radii[j], fill)
				var stroke_pts := PackedVector2Array()
				for i in n:
					stroke_pts.append(vertices[i])
				stroke_pts.append(vertices[0])
				draw_polyline(stroke_pts, color, 2.0, true)
			elif n == 2:
				draw_line(vertices[0], vertices[1], color, 2.0, true)
				draw_circle(vertices[0], 3.5, color)
				draw_circle(vertices[1], 3.5, color)
			else:
				draw_circle(vertices[0], 4.0, color)
		else:
			for raw_run in runs:
				var run: Array = raw_run
				if run.size() == 1:
					var idx: int = int(run[0])
					draw_circle(vertices[idx], 4.0, color)
				elif run.size() >= 2:
					if n >= 3:
						for k in run.size() - 1:
							var a: int = int(run[k])
							var b: int = int(run[k + 1])
							_draw_radar_sector(center, vertices[a], vertices[b], radii[a], radii[b], fill)
					var run_pts := PackedVector2Array()
					for idx_v in run:
						run_pts.append(vertices[int(idx_v)])
					draw_polyline(run_pts, color, 2.0, true)
					if n < 3:
						for p in run_pts:
							draw_circle(p, 3.5, color)


func _draw_pie(rect: Rect2) -> void:
	var total := 0.0
	for v in values:
		total += maxf(_num(v), 0.0)
	if total <= 0.0:
		return
	var semi := appearance == "semiCircular"
	var radius := minf(rect.size.x, rect.size.y * (1.7 if semi else 1.0)) * 0.42
	if radius <= 1.0:
		return
	var center := rect.get_center() + (Vector2(0, radius * 0.45) if semi else Vector2.ZERO)
	var start := PI if semi else -PI / 2.0
	var sweep_total := (PI if semi else TAU) * _progress
	if sweep_total <= 0.001:
		return
	var inner := radius * 0.58 if variant == "donut" else 0.0
	var a := start
	for i in values.size():
		var sweep := maxf(_num(values[i]), 0.0) / total * sweep_total
		if sweep <= 0.001:
			continue
		var clamped_sweep := minf(sweep, TAU * 0.999)
		_draw_ring_segment(center, inner, radius, a, a + clamped_sweep, _color(i))
		a += sweep


func _draw_ring_segment(center: Vector2, r0: float, r1: float, a0: float, a1: float, color: Color) -> void:
	if r1 <= 1.0 or a1 - a0 <= 0.001 or r0 >= r1:
		return
	var steps := maxi(3, int((a1 - a0) / 0.05))
	var pts := PackedVector2Array()
	for s in steps + 1:
		pts.append(center + Vector2.from_angle(lerpf(a0, a1, float(s) / steps)) * r1)
	if r0 <= 0.0:
		pts.append(center)
	else:
		for s in range(steps, -1, -1):
			pts.append(center + Vector2.from_angle(lerpf(a0, a1, float(s) / steps)) * r0)
	draw_colored_polygon(pts, color)


func _draw_radial(rect: Rect2) -> void:
	if values.is_empty():
		return
	var hi := 0.0
	for v in values:
		hi = maxf(hi, _num(v))
	hi = maxf(hi, 1.0)
	var center := rect.get_center()
	var outer := minf(rect.size.x, rect.size.y) * 0.44
	if outer <= 1.0:
		return
	var band := outer / (values.size() + 1.0)
	var track := get_theme_color("grid", "OpenUIChart")
	for i in values.size():
		var r1 := outer - band * i
		var r0 := maxf(r1 - band * 0.7, 0.0)
		if r1 <= 1.0 or r1 - r0 <= 0.5:
			continue
		_draw_ring_segment(center, r0, r1, -PI / 2.0, -PI / 2.0 + TAU * 0.999, track)
		var frac := clampf(_num(values[i]) / hi, 0.0, 1.0) * _progress
		if frac > 0.001:
			_draw_ring_segment(center, r0, r1, -PI / 2.0, -PI / 2.0 + TAU * frac * 0.999, _color(i))


func _draw_stacked_bar(rect: Rect2) -> void:
	if rect.size.x <= PAD * 2.0 + 1.0 or rect.size.y <= 1.0:
		return
	var total := 0.0
	for v in values:
		total += maxf(_num(v), 0.0)
	if total <= 0.0:
		return
	var bar_w := (rect.size.x - PAD * 2.0) * _progress
	if bar_w <= 0.5:
		return
	var bar := Rect2(rect.position.x + PAD, rect.get_center().y - 14, bar_w, 28)
	var x := bar.position.x
	var label_color := get_theme_color("label", "OpenUIChart")
	for i in values.size():
		var v := maxf(_num(values[i]), 0.0)
		var w := v / total * bar.size.x
		if w <= 0.0:
			continue
		draw_rect(Rect2(x, bar.position.y, w, bar.size.y), _color(i))
		if w > 36:
			_text(Vector2(x, bar.end.y + _font_size() + 4), str(roundi(v / total * 100)) + "%", label_color, HORIZONTAL_ALIGNMENT_CENTER, w)
		x += w


static func _scatter_axis_range(lo: float, hi: float) -> Vector2:
	if not is_finite(lo) or not is_finite(hi):
		return Vector2(0.0, 1.0)
	var out: Vector2
	if hi <= lo:
		var raw_pad := absf(lo) * 0.1 if absf(lo) > 1e-9 else 1.0
		if not is_finite(raw_pad) or raw_pad <= 0.0:
			raw_pad = 1.0
		var step := _nice_step(raw_pad * 2.0)
		var half := maxf(ceilf(raw_pad / step) * step, step)
		out = Vector2(lo - half, lo + half)
	elif not is_finite(hi - lo):
		return Vector2(lo, hi)
	else:
		out = _nice_range(lo, hi)
	if not is_finite(out.x) or not is_finite(out.y) or out.y <= out.x or not is_finite(float(out.y) - float(out.x)):
		var raw := Vector2(lo, hi)
		if is_finite(raw.x) and is_finite(raw.y) and raw.y > raw.x and is_finite(float(raw.y) - float(raw.x)):
			return raw
		var safe_lo := clampf(lo, -1e30, 1e30)
		var safe_pad := maxf(absf(safe_lo) * 0.1, 1.0)
		return Vector2(safe_lo - safe_pad, safe_lo + safe_pad)
	return out


## Returns the computed scatter axis domains as {"x": Vector2(lo, hi),
## "y": Vector2(lo, hi)}, or an empty Dictionary when no finite points exist.
func get_scatter_domains() -> Dictionary:
	var lo_x := INF
	var hi_x := -INF
	var lo_y := INF
	var hi_y := -INF
	for d in datasets:
		for p in _dataset_points(d):
			if not (p is Vector3) or not is_finite(p.x) or not is_finite(p.y):
				continue
			lo_x = minf(lo_x, p.x)
			hi_x = maxf(hi_x, p.x)
			lo_y = minf(lo_y, p.y)
			hi_y = maxf(hi_y, p.y)
	if not is_finite(lo_x) or not is_finite(lo_y):
		return {}
	return {
		"x": _scatter_axis_range(lo_x, hi_x),
		"y": _scatter_axis_range(lo_y, hi_y),
	}


func _scatter_z_bounds() -> Vector2:
	if not scale_scatter_bubbles:
		return Vector2.ZERO
	var lo := INF
	var hi := -INF
	for d in datasets:
		for p in _dataset_points(d):
			if not (p is Vector3) or not is_finite(p.x) or not is_finite(p.y):
				continue
			if is_finite(p.z) and p.z > 0.0:
				lo = minf(lo, p.z)
				hi = maxf(hi, p.z)
	if not is_finite(lo) or not is_finite(hi):
		return Vector2(-1.0, -1.0)
	return Vector2(lo, hi)


static func _scatter_radius_for(z: float, z_bounds: Vector2) -> float:
	if not is_finite(z) or z <= 0.0 or z_bounds.x <= 0.0 or not is_finite(z_bounds.x) or not is_finite(z_bounds.y):
		return SCATTER_BASE_RADIUS
	if z_bounds.y <= z_bounds.x:
		return SCATTER_SINGLE_BUBBLE_RADIUS
	var s_lo := sqrt(float(z_bounds.x))
	var s_hi := sqrt(float(z_bounds.y))
	var denom := s_hi - s_lo
	if not is_finite(denom) or denom <= 0.0:
		return SCATTER_SINGLE_BUBBLE_RADIUS
	var frac := (sqrt(z) - s_lo) / denom
	if not is_finite(frac):
		return SCATTER_SINGLE_BUBBLE_RADIUS
	return lerpf(SCATTER_MIN_BUBBLE_RADIUS, SCATTER_MAX_BUBBLE_RADIUS, clampf(frac, 0.0, 1.0))


## Returns the bubble radius (at full animation progress) for a scatter point
## with size value [param z] against the chart's current datasets.
func get_scatter_point_radius(z: float) -> float:
	return _scatter_radius_for(z, _scatter_z_bounds())


func _draw_scatter(rect: Rect2) -> void:
	var domains := get_scatter_domains()
	if domains.is_empty():
		return
	var rx: Vector2 = domains["x"]
	var ry: Vector2 = domains["y"]
	var span_x := float(rx.y) - float(rx.x)
	var span_y := float(ry.y) - float(ry.x)
	if span_x <= 0.0 or span_y <= 0.0 or not is_finite(span_x) or not is_finite(span_y):
		return
	var plot := _plot_rect(rect)
	if plot.size.x <= 1.0 or plot.size.y <= 1.0:
		return
	_draw_axes(plot, ry.x, ry.y, true)
	var grid := get_theme_color("grid", "OpenUIChart")
	var label_color := get_theme_color("label", "OpenUIChart")
	var ticks := clampi(roundi(span_x / _nice_step(span_x)), 1, 10)
	for t in ticks + 1:
		var f := float(t) / float(ticks)
		var x := plot.position.x + plot.size.x * f
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), grid, 1.0)
		_text(Vector2(x - 30.0, plot.end.y + _font_size() + 4.0), _short(float(rx.x) + span_x * f), label_color, HORIZONTAL_ALIGNMENT_CENTER, 60.0)
	var z_bounds := _scatter_z_bounds()
	for di in datasets.size():
		for p in _dataset_points(datasets[di]):
			if not (p is Vector3) or not is_finite(p.x) or not is_finite(p.y):
				continue
			var pos := Vector2(
				plot.position.x + (float(p.x) - float(rx.x)) / span_x * plot.size.x,
				plot.end.y - (float(p.y) - float(ry.x)) / span_y * plot.size.y)
			if not is_finite(pos.x) or not is_finite(pos.y):
				continue
			var r := _scatter_radius_for(p.z, z_bounds) * _progress
			if r <= 0.0:
				continue
			var c := _color(di)
			c.a = 0.85
			draw_circle(pos, r, c)


func _category_tooltip(index: int) -> String:
	if index < 0 or index >= labels.size():
		return ""
	var lines := PackedStringArray([labels[index]])
	for s in series:
		if not (s is Dictionary):
			continue
		var vals := _series_values(s)
		var raw: Variant = vals[index] if index < vals.size() else null
		var parsed: Variant = _chart_number(raw)
		var value := "No data" if parsed == null else OpenUIValues.format_number(float(parsed))
		var sname := OpenUIValues.display(s.get("name", ""))
		lines.append("%s: %s" % [sname, value] if not sname.is_empty() else value)
	return "\n".join(lines)


func _radar_tooltip(at_position: Vector2) -> String:
	var n := labels.size()
	if n < 1:
		return ""
	var lh := _draw_legend_height()
	var rect := Rect2(Vector2(0.0, lh), size - Vector2(0.0, lh))
	if rect.size.x <= 1.0 or rect.size.y <= 1.0 or not rect.has_point(at_position):
		return ""
	var geom := _radar_geometry(rect)
	var center: Vector2 = geom["center"]
	var radius: float = geom["radius"]
	if radius <= 1.0:
		return ""
	var rel := at_position - center
	var hit_radius := maxf(radius * 1.35, radius + 24.0)
	if rel.length() > hit_radius:
		return ""
	var angle := 0.0 if rel.length_squared() < 1e-6 else atan2(rel.y, rel.x) + PI / 2.0
	if angle < 0.0:
		angle += TAU
	var idx := roundi(angle / (TAU / float(n))) % n
	return _category_tooltip(idx)


func _scatter_tooltip(at_position: Vector2) -> String:
	var domains := get_scatter_domains()
	if domains.is_empty():
		return ""
	var rx: Vector2 = domains["x"]
	var ry: Vector2 = domains["y"]
	var span_x := float(rx.y) - float(rx.x)
	var span_y := float(ry.y) - float(ry.x)
	if span_x <= 0.0 or span_y <= 0.0 or not is_finite(span_x) or not is_finite(span_y):
		return ""
	var lh := _draw_legend_height()
	var rect := Rect2(Vector2(0.0, lh), size - Vector2(0.0, lh))
	if not rect.has_point(at_position):
		return ""
	var plot := _plot_rect(rect)
	if plot.size.x <= 1.0 or plot.size.y <= 1.0:
		return ""
	var best_dist := INF
	var best_name := ""
	var best_point := Vector3.ZERO
	var found := false
	for d in datasets:
		var dname := OpenUIValues.display(d.get("name", "")) if d is Dictionary else ""
		for p in _dataset_points(d):
			if not (p is Vector3) or not is_finite(p.x) or not is_finite(p.y):
				continue
			var pos := Vector2(
				plot.position.x + (float(p.x) - float(rx.x)) / span_x * plot.size.x,
				plot.end.y - (float(p.y) - float(ry.x)) / span_y * plot.size.y)
			if not is_finite(pos.x) or not is_finite(pos.y):
				continue
			var dist := at_position.distance_to(pos)
			if dist <= SCATTER_SNAP_RADIUS and dist < best_dist:
				best_dist = dist
				best_name = dname
				best_point = p
				found = true
	if not found:
		return ""
	var lines := PackedStringArray()
	if not best_name.is_empty():
		lines.append(best_name)
	var xn := x_label if not x_label.is_empty() else "X"
	var yn := y_label if not y_label.is_empty() else "Y"
	lines.append("%s: %s" % [xn, OpenUIValues.format_number(best_point.x)])
	lines.append("%s: %s" % [yn, OpenUIValues.format_number(best_point.y)])
	if scale_scatter_bubbles and is_finite(best_point.z) and best_point.z > 0.0:
		lines.append("Z: %s" % OpenUIValues.format_number(best_point.z))
	return "\n".join(lines)


func _get_tooltip(at_position: Vector2) -> String:
	match kind:
		Kind.BAR, Kind.LINE, Kind.AREA, Kind.HORIZONTAL_BAR:
			var lh := _draw_legend_height()
			var plot := _plot_rect(Rect2(Vector2(0, lh), size - Vector2(0, lh)))
			if labels.is_empty() or plot.size.x <= 0.0 or plot.size.y <= 0.0 or not plot.has_point(at_position):
				return ""
			var relative := (at_position - plot.position) / plot.size
			var fraction := relative.y if kind == Kind.HORIZONTAL_BAR else relative.x
			return _category_tooltip(clampi(int(fraction * labels.size()), 0, labels.size() - 1))
		Kind.RADAR:
			return _radar_tooltip(at_position)
		Kind.SCATTER:
			return _scatter_tooltip(at_position)
		Kind.PIE, Kind.RADIAL, Kind.STACKED_BAR:
			var lines := PackedStringArray()
			for i in mini(labels.size(), values.size()):
				lines.append("%s: %s" % [labels[i], OpenUIValues.display(values[i])])
			return "\n".join(lines)
	return ""


func _draw_legend_height() -> float:
	return float(_layout_legend(size.x, _max_legend_height())["height"])
