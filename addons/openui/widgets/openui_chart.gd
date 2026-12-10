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
		kind = v
		queue_redraw()
## "grouped"/"stacked" for bars, "linear"/"natural"/"step" for lines and
## areas, "pie"/"donut" for pies.
@export var variant := ""
@export var x_label := ""
@export var y_label := ""
## Pie appearance: "circular" or "semiCircular".
@export var appearance := "circular"

var labels: PackedStringArray = []
## [{"name": String, "values": Array}] for bar, line, area and radar charts.
var series: Array = []
## Values for pie, radial and single stacked bar charts.
var values: Array = []
## [{"name": String, "points": [Vector3]}] for scatter charts.
var datasets: Array = []

var _progress := 1.0
var _tween: Tween
var _signature := ""

const PAD := 8.0


func _init() -> void:
	custom_minimum_size = Vector2(240, 220)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS


## Sets all data at once; animates when the data changed.
func set_data(p_labels: Array, p_series: Array = [], p_values: Array = [], p_datasets: Array = []) -> void:
	labels = PackedStringArray(p_labels.map(func(l: Variant) -> String: return OpenUIValues.display(l)))
	series = p_series
	values = p_values
	datasets = p_datasets
	var sig := str(labels.size()) + "|" + str(series.size()) + "|" + str(values.size()) + "|" + str(datasets.size())
	if sig != _signature and is_inside_tree():
		_signature = sig
		_animate()
	queue_redraw()


func _animate() -> void:
	if _tween != null:
		_tween.kill()
	_progress = 0.0
	_tween = create_tween()
	_tween.tween_method(func(p: float) -> void:
		_progress = p
		queue_redraw(), 0.0, 1.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _color(i: int) -> Color:
	var c := get_theme_color("series_%d" % (i % 8), "OpenUIChart")
	return c if c != Color(0, 0, 0, 1) or has_theme_color("series_0", "OpenUIChart") else Color.from_hsv(fmod(0.62 + i * 0.13, 1.0), 0.55, 0.95)


func _font() -> Font:
	return get_theme_default_font()


func _font_size() -> int:
	var s := get_theme_font_size("font_size", "OpenUIChart")
	return s if s > 0 else 12


func _text(pos: Vector2, text: String, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(_font(), pos, text, align, width, _font_size(), color)


static func _num(v: Variant) -> float:
	return float(v) if OpenUIValues.is_number(v) else 0.0


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var legend_h := _draw_legend(rect)
	rect = Rect2(rect.position + Vector2(0, legend_h), rect.size - Vector2(0, legend_h))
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


func _legend_items() -> Array:
	match kind:
		Kind.PIE, Kind.RADIAL, Kind.STACKED_BAR:
			return Array(labels)
		Kind.SCATTER:
			return datasets.map(func(d: Dictionary) -> String: return str(d.get("name", "")))
	if series.size() <= 1 and kind != Kind.RADAR:
		return []
	return series.map(func(s: Dictionary) -> String: return str(s.get("name", "")))


func _draw_legend(rect: Rect2) -> float:
	var items := _legend_items()
	if items.is_empty():
		return 0.0
	var fs := _font_size()
	var x := PAD
	var y := PAD + fs
	var label_color := get_theme_color("label", "OpenUIChart")
	for i in items.size():
		var w := _font().get_string_size(items[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if x + w + 24 > rect.size.x and x > PAD:
			x = PAD
			y += fs + 6
		draw_rect(Rect2(x, y - fs * 0.75, 10, 10), _color(i))
		_text(Vector2(x + 14, y), items[i], label_color)
		x += w + 30
	return y + 8


func _value_range(stacked: bool) -> Vector2:
	var lo := 0.0
	var hi := 0.0
	for i in labels.size():
		var pos := 0.0
		var neg := 0.0
		for s in series:
			var v := _num((s.get("values", []) as Array)[i]) if i < (s.get("values", []) as Array).size() else 0.0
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
	if hi <= lo:
		hi = lo + 1.0
	var step := _nice_step(hi - lo)
	return Vector2(floorf(lo / step) * step, ceilf(hi / step) * step)


static func _nice_step(span: float) -> float:
	var raw := maxf(span, 1e-9) / 4.0
	var e := pow(10.0, floor(log(raw) / log(10.0)))
	for m in [1.0, 2.0, 2.5, 5.0, 10.0]:
		if raw <= m * e + 1e-9:
			return m * e
	return 10.0 * e


static func _nice(v: float) -> float:
	if v <= 0:
		return v
	var e := pow(10.0, floor(log(v) / log(10.0)))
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
	var grid := get_theme_color("grid", "OpenUIChart")
	var label_color := get_theme_color("label", "OpenUIChart")
	var fs := _font_size()
	var ticks := clampi(roundi((hi - lo) / _nice_step(hi - lo)), 1, 10)
	for t in ticks + 1:
		var f := float(t) / ticks
		var v := lo + (hi - lo) * f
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
	var stacked := kind == Kind.BAR and variant == "stacked"
	var r := _value_range(stacked)
	var plot := _plot_rect(rect)
	_draw_axes(plot, r.x, r.y, true)
	var label_color := get_theme_color("label", "OpenUIChart")
	var slot := plot.size.x / n
	var to_y := func(v: float) -> float: return plot.end.y - (v - r.x) / (r.y - r.x) * plot.size.y * _progress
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
				var vals: Array = series[si].get("values", [])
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
				var top := minf(y0, y1)
				draw_rect(Rect2(x + 1, top, maxf(bar_w - 2, 1), absf(y1 - y0)), _color(si))
		return
	for si in series.size():
		var vals: Array = series[si].get("values", [])
		var pts := PackedVector2Array()
		for i in mini(n, vals.size()):
			pts.append(Vector2(plot.position.x + slot * (i + 0.5), to_y.call(_num(vals[i]))))
		if pts.size() < 1:
			continue
		var path := _shape_line(pts)
		if kind == Kind.AREA and path.size() >= 2:
			var poly := PackedVector2Array(path)
			poly.append(Vector2(path[-1].x, zero_y))
			poly.append(Vector2(path[0].x, zero_y))
			var fill := _color(si)
			fill.a = 0.22
			draw_colored_polygon(poly, fill)
		if path.size() >= 2:
			draw_polyline(path, _color(si), 2.5, true)
		for p in pts:
			draw_circle(p, 3.0, _color(si))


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
	var stacked := variant == "stacked"
	var r := _value_range(stacked)
	var fs := _font_size()
	var label_w := 90.0
	var plot := Rect2(rect.position + Vector2(label_w, PAD), rect.size - Vector2(label_w + PAD * 2, fs * 2.0 + PAD * 2))
	_draw_axes(plot, r.x, r.y, false)
	var label_color := get_theme_color("label", "OpenUIChart")
	var slot := plot.size.y / n
	var to_x := func(v: float) -> float: return plot.position.x + (v - r.x) / (r.y - r.x) * plot.size.x * _progress
	for i in n:
		_text(Vector2(rect.position.x + 2, plot.position.y + slot * (i + 0.5) + fs * 0.35), labels[i], label_color, HORIZONTAL_ALIGNMENT_RIGHT, label_w - 8)
		var group_h := slot * 0.7
		var bar_h := group_h if stacked else group_h / series.size()
		var base := 0.0
		for si in series.size():
			var vals: Array = series[si].get("values", [])
			var v := _num(vals[i]) if i < vals.size() else 0.0
			var y := plot.position.y + slot * i + (slot - group_h) / 2.0 + (0.0 if stacked else bar_h * si)
			var x0: float = to_x.call(base if stacked else 0.0)
			var x1: float = to_x.call(base + v if stacked else v)
			if stacked:
				base += v
			draw_rect(Rect2(minf(x0, x1), y + 1, absf(x1 - x0), maxf(bar_h - 2, 1)), _color(si))


func _draw_radar(rect: Rect2) -> void:
	var n := labels.size()
	if n < 3:
		return
	var center := rect.get_center()
	var radius := minf(rect.size.x, rect.size.y) * 0.36
	var grid := get_theme_color("grid", "OpenUIChart")
	var label_color := get_theme_color("label", "OpenUIChart")
	var hi := 0.0
	for s in series:
		for v in s.get("values", []):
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
		var vals: Array = series[si].get("values", [])
		var pts := PackedVector2Array()
		for i in n:
			var v := _num(vals[i]) if i < vals.size() else 0.0
			pts.append(center + dir.call(i) * radius * (v / hi) * _progress)
		var fill := _color(si)
		fill.a = 0.2
		if pts.size() >= 3:
			draw_colored_polygon(pts, fill)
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
	var center := rect.get_center() + (Vector2(0, radius * 0.45) if semi else Vector2.ZERO)
	var start := PI if semi else -PI / 2.0
	var sweep_total := (PI if semi else TAU) * _progress
	var inner := radius * 0.58 if variant == "donut" else 0.0
	var a := start
	for i in values.size():
		var sweep := maxf(_num(values[i]), 0.0) / total * sweep_total
		if sweep <= 0.0:
			continue
		_draw_ring_segment(center, inner, radius, a, a + sweep, _color(i))
		a += sweep


func _draw_ring_segment(center: Vector2, r0: float, r1: float, a0: float, a1: float, color: Color) -> void:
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
	var band := outer / (values.size() + 1.0)
	var track := get_theme_color("grid", "OpenUIChart")
	for i in values.size():
		var r1 := outer - band * i
		var r0 := r1 - band * 0.7
		_draw_ring_segment(center, r0, r1, -PI / 2.0, -PI / 2.0 + TAU * 0.999, track)
		var frac := _num(values[i]) / hi * _progress
		if frac > 0.0:
			_draw_ring_segment(center, r0, r1, -PI / 2.0, -PI / 2.0 + TAU * frac * 0.999, _color(i))


func _draw_stacked_bar(rect: Rect2) -> void:
	var total := 0.0
	for v in values:
		total += maxf(_num(v), 0.0)
	if total <= 0.0:
		return
	var bar := Rect2(rect.position.x + PAD, rect.get_center().y - 14, (rect.size.x - PAD * 2) * _progress, 28)
	var x := bar.position.x
	var label_color := get_theme_color("label", "OpenUIChart")
	for i in values.size():
		var w := maxf(_num(values[i]), 0.0) / total * bar.size.x
		draw_rect(Rect2(x, bar.position.y, w, bar.size.y), _color(i))
		if w > 36:
			_text(Vector2(x, bar.end.y + _font_size() + 4), str(roundi(_num(values[i]) / total * 100)) + "%", label_color, HORIZONTAL_ALIGNMENT_CENTER, w)
		x += w


func _draw_scatter(rect: Rect2) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for d in datasets:
		for p in d.get("points", []):
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	if lo.x == INF:
		return
	var rx := _nice_range(minf(lo.x, 0.0), hi.x)
	var ry := _nice_range(minf(lo.y, 0.0), hi.y)
	lo = Vector2(rx.x, ry.x)
	hi = Vector2(rx.y, ry.y)
	var plot := _plot_rect(rect)
	_draw_axes(plot, lo.y, hi.y, true)
	var label_color := get_theme_color("label", "OpenUIChart")
	var ticks := clampi(roundi((hi.x - lo.x) / _nice_step(hi.x - lo.x)), 1, 10)
	for t in ticks + 1:
		var f := float(t) / ticks
		var x := plot.position.x + plot.size.x * f
		_text(Vector2(x - 30, plot.end.y + _font_size() + 4), _short(lerpf(lo.x, hi.x, f)), label_color, HORIZONTAL_ALIGNMENT_CENTER, 60)
	for di in datasets.size():
		for p in datasets[di].get("points", []):
			var pos := Vector2(
				plot.position.x + (p.x - lo.x) / (hi.x - lo.x) * plot.size.x,
				plot.end.y - (p.y - lo.y) / (hi.y - lo.y) * plot.size.y)
			var r := 4.0 + (clampf(p.z, 0.0, 100.0) / 100.0 * 8.0 if p.z > 0 else 0.0)
			var c := _color(di)
			c.a = 0.85
			draw_circle(pos, r * _progress, c)


func _get_tooltip(at_position: Vector2) -> String:
	match kind:
		Kind.BAR, Kind.LINE, Kind.AREA:
			var plot := _plot_rect(Rect2(Vector2(0, _draw_legend_height()), size - Vector2(0, _draw_legend_height())))
			if labels.is_empty() or not plot.has_point(at_position):
				return ""
			var i := clampi(int((at_position.x - plot.position.x) / (plot.size.x / labels.size())), 0, labels.size() - 1)
			var lines := PackedStringArray([labels[i]])
			for s in series:
				var vals: Array = s.get("values", [])
				if i < vals.size():
					lines.append("%s: %s" % [s.get("name", ""), OpenUIValues.display(vals[i])])
			return "\n".join(lines)
		Kind.PIE, Kind.RADIAL, Kind.STACKED_BAR:
			var lines := PackedStringArray()
			for i in mini(labels.size(), values.size()):
				lines.append("%s: %s" % [labels[i], OpenUIValues.display(values[i])])
			return "\n".join(lines)
	return ""


func _draw_legend_height() -> float:
	return 0.0 if _legend_items().is_empty() else _font_size() + PAD + 8.0
