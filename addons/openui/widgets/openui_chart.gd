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
			if labels.size() < 3 or series.is_empty():
				return false
			for s in series:
				if not _series_values(s).is_empty():
					return true
			return false
		_:
			if labels.is_empty() or series.is_empty():
				return false
			for s in series:
				if not _series_values(s).is_empty():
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


static func _num(v: Variant) -> float:
	if OpenUIValues.is_number(v):
		var f := float(v)
		return f if is_finite(f) else 0.0
	return 0.0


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
	if series.size() <= 1 and kind != Kind.RADAR:
		return out
	for s in series:
		out.append(OpenUIValues.display(s.get("name", "")) if s is Dictionary else "")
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
			var v := _num(vals[i]) if i < vals.size() else 0.0
			if stacked:
				if v >= 0:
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
	var left := 44.0 + (fs + 4.0 if y_label != "" else 0.0)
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
				var v := _num(vals[i]) if i < vals.size() else 0.0
				var x := plot.position.x + slot * i + (slot - group_w) / 2.0 + (0.0 if stacked else bar_w * si)
				var y0: float = zero_y
				var y1: float
				if stacked:
					if v >= 0:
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
			pts.append(Vector2(plot.position.x + slot * (i + 0.5), to_y.call(_num(vals[i]))))
		if pts.size() < 1:
			continue
		var path := _shape_line(pts)
		if kind == Kind.AREA and path.size() >= 2 and _progress > 0.001:
			var fill := _color(si)
			fill.a = 0.22
			_draw_area_fill(path, zero_y, fill)
		if path.size() >= 2:
			draw_polyline(path, _color(si), 2.5, true)
		for p in pts:
			draw_circle(p, 3.0, _color(si))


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
	var label_w := 90.0
	var plot := Rect2(rect.position + Vector2(label_w, PAD), rect.size - Vector2(label_w + PAD * 2, fs * 2.0 + PAD * 2))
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
			_text(Vector2(rect.position.x + 2, plot.position.y + slot * (i + 0.5) + fs * 0.35), labels[i], label_color, HORIZONTAL_ALIGNMENT_RIGHT, label_w - 8)
		var group_h := slot * 0.7
		var bar_h := group_h if stacked else group_h / series.size()
		var base_pos := 0.0
		var base_neg := 0.0
		for si in series.size():
			var vals := _series_values(series[si])
			var v := _num(vals[i]) if i < vals.size() else 0.0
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


func _draw_radar(rect: Rect2) -> void:
	var n := labels.size()
	if n < 3:
		return
	var center := rect.get_center()
	var radius := minf(rect.size.x, rect.size.y) * 0.36
	if radius <= 1.0:
		return
	var grid := get_theme_color("grid", "OpenUIChart")
	var label_color := get_theme_color("label", "OpenUIChart")
	var hi := 0.0
	for s in series:
		for v in _series_values(s):
			hi = maxf(hi, _num(v))
	hi = _nice(maxf(hi, 1.0))
	var dir := func(i: int) -> Vector2: return Vector2.from_angle(-PI / 2.0 + TAU * i / n)
	for ring in range(1, 5):
		var pts := PackedVector2Array()
		for i in n + 1:
			pts.append(center + dir.call(i % n) * radius * ring / 4.0)
		draw_polyline(pts, grid, 1.0, true)
	for i in n:
		draw_line(center, center + dir.call(i) * radius, grid, 1.0)
		var lp: Vector2 = center + dir.call(i) * (radius + 14)
		_text(lp + Vector2(-50, 4), labels[i], label_color, HORIZONTAL_ALIGNMENT_CENTER, 100)
	for si in series.size():
		var vals := _series_values(series[si])
		var pts := PackedVector2Array()
		var has_nonzero := false
		for i in n:
			var v := maxf(_num(vals[i]), 0.0) if i < vals.size() else 0.0
			if v > 0.0:
				has_nonzero = true
			pts.append(center + dir.call(i) * radius * (v / hi) * _progress)
		var fill := _color(si)
		fill.a = 0.2
		if pts.size() >= 3 and has_nonzero and _progress > 0.001:
			draw_colored_polygon(pts, fill)
		if not pts.is_empty():
			pts.append(pts[0])
			draw_polyline(pts, _color(si), 2.0, true)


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


func _draw_scatter(rect: Rect2) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for d in datasets:
		for p in _dataset_points(d):
			if not (p is Vector3) or not is_finite(p.x) or not is_finite(p.y):
				continue
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	if lo.x == INF:
		return
	var rx := _nice_range(minf(lo.x, 0.0), hi.x)
	var ry := _nice_range(minf(lo.y, 0.0), hi.y)
	lo = Vector2(rx.x, ry.x)
	hi = Vector2(rx.y, ry.y)
	var span_x := hi.x - lo.x
	var span_y := hi.y - lo.y
	if span_x <= 0.0 or span_y <= 0.0:
		return
	var plot := _plot_rect(rect)
	if plot.size.x <= 1.0 or plot.size.y <= 1.0:
		return
	_draw_axes(plot, lo.y, hi.y, true)
	var label_color := get_theme_color("label", "OpenUIChart")
	var ticks := clampi(roundi(span_x / _nice_step(span_x)), 1, 10)
	for t in ticks + 1:
		var f := float(t) / ticks
		var x := plot.position.x + plot.size.x * f
		_text(Vector2(x - 30, plot.end.y + _font_size() + 4), _short(lerpf(lo.x, hi.x, f)), label_color, HORIZONTAL_ALIGNMENT_CENTER, 60)
	for di in datasets.size():
		for p in _dataset_points(datasets[di]):
			if not (p is Vector3) or not is_finite(p.x) or not is_finite(p.y):
				continue
			var pos := Vector2(
				plot.position.x + (p.x - lo.x) / span_x * plot.size.x,
				plot.end.y - (p.y - lo.y) / span_y * plot.size.y)
			var pz: float = p.z if is_finite(p.z) else 0.0
			var r := (4.0 + (clampf(pz, 0.0, 100.0) / 100.0 * 8.0 if pz > 0.0 else 0.0)) * _progress
			if r <= 0.0:
				continue
			var c := _color(di)
			c.a = 0.85
			draw_circle(pos, r, c)


func _get_tooltip(at_position: Vector2) -> String:
	match kind:
		Kind.BAR, Kind.LINE, Kind.AREA:
			var lh := _draw_legend_height()
			var plot := _plot_rect(Rect2(Vector2(0, lh), size - Vector2(0, lh)))
			if labels.is_empty() or plot.size.x <= 0.0 or plot.size.y <= 0.0 or not plot.has_point(at_position):
				return ""
			var i := clampi(int((at_position.x - plot.position.x) / (plot.size.x / labels.size())), 0, labels.size() - 1)
			var lines := PackedStringArray([labels[i]])
			for s in series:
				var vals := _series_values(s)
				if i < vals.size():
					var sname := OpenUIValues.display(s.get("name", "")) if s is Dictionary else ""
					lines.append("%s: %s" % [sname, OpenUIValues.display(vals[i])])
			return "\n".join(lines)
		Kind.HORIZONTAL_BAR:
			var lh := _draw_legend_height()
			var fs := _font_size()
			var label_w := 90.0
			var rect := Rect2(Vector2(0, lh), size - Vector2(0, lh))
			var plot := Rect2(rect.position + Vector2(label_w, PAD), rect.size - Vector2(label_w + PAD * 2, fs * 2.0 + PAD * 2))
			if labels.is_empty() or plot.size.x <= 0.0 or plot.size.y <= 0.0 or not plot.has_point(at_position):
				return ""
			var i := clampi(int((at_position.y - plot.position.y) / (plot.size.y / labels.size())), 0, labels.size() - 1)
			var lines := PackedStringArray([labels[i]])
			for s in series:
				var vals := _series_values(s)
				if i < vals.size():
					var sname := OpenUIValues.display(s.get("name", "")) if s is Dictionary else ""
					lines.append("%s: %s" % [sname, OpenUIValues.display(vals[i])])
			return "\n".join(lines)
		Kind.PIE, Kind.RADIAL, Kind.STACKED_BAR:
			var lines := PackedStringArray()
			for i in mini(labels.size(), values.size()):
				lines.append("%s: %s" % [labels[i], OpenUIValues.display(values[i])])
			return "\n".join(lines)
	return ""


func _draw_legend_height() -> float:
	return float(_layout_legend(size.x, _max_legend_height())["height"])
