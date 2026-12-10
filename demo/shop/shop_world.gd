@tool
class_name ShopWorld
extends Control
## Draws the shop: plank wall, shelves stocked from the shop inventory, the
## shopkeeper (who blinks and talks while her answer streams), the counter, a
## candle and a sleepy cat. Everything is drawn in _draw(), no image assets.

## Fraction of the width the scene occupies, measured from the left edge.
@export_range(0.2, 1.0) var scene_width := 0.44
## True while the shopkeeper's answer is streaming: her mouth moves.
var talking := false
## Item name -> units left. Shelves show one prop per unit (up to 5).
var stock: Dictionary = {}

const WALL := Color("#3a2618")
const WALL_DARK := Color("#2c1c12")
const WOOD := Color("#7a4a28")
const WOOD_LIGHT := Color("#9a6236")
const WOOD_DARK := Color("#4f2f19")
const ROBE := Color("#3f5f7a")
const ROBE_DARK := Color("#2d465c")
const SKIN := Color("#e9b98f")
const HAIR := Color("#c9662f")
const HAT := Color("#5b3a7a")
const GOLD := Color("#e8b84a")

var _t := 0.0
var _blink := 0.0
var _next_blink := 2.5


func _process(delta: float) -> void:
	_t += delta
	_next_blink -= delta
	if _next_blink <= 0.0:
		_blink = 0.14
		_next_blink = randf_range(2.0, 5.0)
	_blink = maxf(_blink - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	var w := size.x * scene_width
	var h := size.y
	_draw_wall(w, h)
	_draw_window(Vector2(w * 0.07, h * 0.16), Vector2(w * 0.24, h * 0.22))
	var shelf_left := w * 0.42
	var shelf_w := w * 0.54
	_draw_shelf(Vector2(shelf_left, h * 0.18), shelf_w, ["Healing Potion", "Lantern"])
	_draw_shelf(Vector2(shelf_left, h * 0.34), shelf_w, ["Iron Sword", "Oak Shield", "Map of the Marsh"])
	var counter_y := h * 0.66
	_draw_keeper(Vector2(w * 0.46, counter_y))
	_draw_counter(w, h, counter_y)
	_draw_candle(Vector2(w * 0.15, counter_y))
	_draw_cat(Vector2(w * 0.78, counter_y))
	# Soft vignette toward the dialogue panel.
	var fade := PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.55), Color(0, 0, 0, 0)])
	draw_polygon(PackedVector2Array([Vector2(w * 0.86, 0), Vector2(size.x, 0), Vector2(size.x, h), Vector2(w * 0.86, h)]), fade)


func _draw_wall(w: float, h: float) -> void:
	draw_rect(Rect2(0, 0, size.x, h), WALL_DARK)
	var plank := 46.0
	var x := 0.0
	var i := 0
	while x < w * 1.2:
		var c := WALL if i % 2 == 0 else WALL.darkened(0.08)
		draw_rect(Rect2(x, 0, plank - 2, h), c)
		draw_line(Vector2(x + plank - 2, 0), Vector2(x + plank - 2, h), WALL_DARK, 2)
		# A couple of knots per plank, placed deterministically.
		var ky := fmod(i * 173.0, h * 0.6) + 40.0
		draw_circle(Vector2(x + plank * 0.5, ky), 3.0, WALL_DARK)
		x += plank
		i += 1


func _draw_window(pos: Vector2, sz: Vector2) -> void:
	draw_rect(Rect2(pos - Vector2(6, 6), sz + Vector2(12, 12)), WOOD_DARK)
	var sky := PackedColorArray([Color("#1b2a4a"), Color("#1b2a4a"), Color("#3c4f7a"), Color("#3c4f7a")])
	draw_polygon(PackedVector2Array([pos, pos + Vector2(sz.x, 0), pos + sz, pos + Vector2(0, sz.y)]), sky)
	draw_circle(pos + Vector2(sz.x * 0.7, sz.y * 0.3), sz.x * 0.12, Color("#f4ecc8"))
	draw_circle(pos + Vector2(sz.x * 0.66, sz.y * 0.27), sz.x * 0.11, Color("#26385e"))
	for s in [Vector2(0.2, 0.25), Vector2(0.35, 0.6), Vector2(0.15, 0.75), Vector2(0.5, 0.15)]:
		var twinkle := 0.6 + 0.4 * sin(_t * 2.0 + s.x * 10.0)
		draw_circle(pos + sz * s, 1.5, Color(1, 1, 0.9, twinkle))
	draw_line(pos + Vector2(sz.x * 0.5, 0), pos + Vector2(sz.x * 0.5, sz.y), WOOD_DARK, 5)
	draw_line(pos + Vector2(0, sz.y * 0.5), pos + Vector2(sz.x, sz.y * 0.5), WOOD_DARK, 5)


func _draw_shelf(pos: Vector2, width: float, items: Array) -> void:
	var slot := width / items.size()
	for i in items.size():
		var count: int = mini(int(stock.get(items[i], 0)), 5)
		for k in count:
			var base := pos + Vector2(slot * i + 14 + k * (slot - 28) / 5.0, 0)
			_draw_prop(items[i], base, k)
	draw_rect(Rect2(pos.x - 10, pos.y, width + 20, 10), WOOD_LIGHT)
	draw_rect(Rect2(pos.x - 10, pos.y + 10, width + 20, 5), WOOD_DARK)
	for bx in [pos.x + 4, pos.x + width - 12]:
		draw_rect(Rect2(bx, pos.y + 15, 8, 14), WOOD_DARK)


func _draw_prop(item: String, base: Vector2, k: int) -> void:
	match item:
		"Healing Potion":
			var c := Color("#d6455a") if k % 2 == 0 else Color("#e0566a")
			draw_circle(base + Vector2(8, -10), 9.0, c)
			draw_rect(Rect2(base.x + 5, base.y - 26, 6, 9), Color("#cfd8dc"))
			draw_rect(Rect2(base.x + 4, base.y - 29, 8, 4), Color("#8d6e63"))
			draw_circle(base + Vector2(5, -13), 2.5, Color(1, 1, 1, 0.5))
		"Lantern":
			var glow := 0.55 + 0.15 * sin(_t * 6.0 + k)
			draw_circle(base + Vector2(9, -14), 14.0, Color(1.0, 0.8, 0.35, 0.12))
			draw_rect(Rect2(base.x + 2, base.y - 24, 14, 20), Color("#2b2b2b"))
			draw_rect(Rect2(base.x + 4, base.y - 21, 10, 15), Color(1.0, 0.78, 0.3, glow))
			draw_arc(base + Vector2(9, -25), 5.0, PI, TAU, 8, Color("#2b2b2b"), 2.0)
		"Iron Sword":
			var p := base + Vector2(10, 0)
			draw_line(p, p + Vector2(0, -40), Color("#cfd8dc"), 4.0)
			draw_line(p + Vector2(-8, -10), p + Vector2(8, -10), GOLD, 3.0)
			draw_line(p + Vector2(0, -10), p, Color("#5d4037"), 4.0)
		"Oak Shield":
			var c := base + Vector2(10, -16)
			draw_circle(c, 15.0, WOOD)
			draw_arc(c, 15.0, 0, TAU, 24, Color("#9e9e9e"), 2.5)
			draw_circle(c, 4.0, Color("#bdbdbd"))
		"Map of the Marsh":
			draw_rect(Rect2(base.x, base.y - 12, 26, 12), Color("#e8d5a8"))
			draw_circle(base + Vector2(0, -6), 6.0, Color("#d8c08e"))
			draw_circle(base + Vector2(26, -6), 6.0, Color("#d8c08e"))
			draw_line(base + Vector2(6, -6), base + Vector2(20, -6), Color("#a5482a"), 1.5)


func _draw_keeper(base: Vector2) -> void:
	# Drawn at 1x around the origin, then scaled to the window height.
	var k := clampf(size.y / 620.0, 0.8, 1.8)
	draw_set_transform(base, 0.0, Vector2(k, k))
	var bob := sin(_t * 1.6) * 2.0
	var top := Vector2(0, -170 + bob)
	# Robe
	draw_colored_polygon(PackedVector2Array([top + Vector2(-34, 70), top + Vector2(34, 70), top + Vector2(58, 175), top + Vector2(-58, 175)]), ROBE)
	draw_colored_polygon(PackedVector2Array([top + Vector2(-34, 70), top + Vector2(-10, 70), top + Vector2(-18, 175), top + Vector2(-58, 175)]), ROBE_DARK)
	draw_line(top + Vector2(-30, 98), top + Vector2(30, 98), GOLD, 3.0)
	# Hair behind the head
	draw_circle(top + Vector2(0, 44), 32.0, HAIR)
	draw_colored_polygon(PackedVector2Array([top + Vector2(-32, 44), top + Vector2(32, 44), top + Vector2(36, 92), top + Vector2(-36, 92)]), HAIR)
	# Head
	draw_circle(top + Vector2(0, 46), 26.0, SKIN)
	# Eyes
	var eye_h := 1.0 if _blink > 0.0 else 4.5
	for ex in [-9.0, 9.0]:
		draw_rect(Rect2(top.x + ex - 2.5, top.y + 42 - eye_h * 0.5, 5, eye_h), Color("#2b1d14"))
	draw_circle(top + Vector2(-15, 54), 4.0, Color(0.9, 0.4, 0.4, 0.35))
	draw_circle(top + Vector2(15, 54), 4.0, Color(0.9, 0.4, 0.4, 0.35))
	# Mouth: opens and closes while talking.
	var open := (0.5 + 0.5 * sin(_t * 18.0)) * 5.0 if talking else 0.0
	if open > 1.0:
		draw_circle(top + Vector2(0, 58), 2.0 + open * 0.6, Color("#7a2e2e"))
	else:
		draw_arc(top + Vector2(0, 54), 7.0, 0.3, PI - 0.3, 10, Color("#7a2e2e"), 2.0)
	# Hat
	draw_colored_polygon(PackedVector2Array([top + Vector2(-44, 26), top + Vector2(44, 26), top + Vector2(34, 18), top + Vector2(-34, 18)]), HAT.darkened(0.2))
	draw_colored_polygon(PackedVector2Array([top + Vector2(-26, 20), top + Vector2(26, 20), top + Vector2(14 + sin(_t) * 2.0, -38)]), HAT)
	draw_circle(top + Vector2(-6, 2), 3.0, GOLD)
	draw_set_transform(Vector2.ZERO)


func _draw_counter(w: float, h: float, y: float) -> void:
	draw_rect(Rect2(0, y, w * 1.05, h - y), WOOD)
	draw_rect(Rect2(0, y, w * 1.05, 14), WOOD_LIGHT)
	draw_rect(Rect2(0, y + 14, w * 1.05, 4), WOOD_DARK)
	var x := 30.0
	while x < w:
		draw_line(Vector2(x, y + 30), Vector2(x, h), WOOD_DARK, 2.0)
		x += 90.0


func _draw_candle(base: Vector2) -> void:
	var flick := sin(_t * 9.0) * 1.5 + sin(_t * 23.0) * 0.8
	draw_circle(base + Vector2(0, -44), 40.0 + flick, Color(1.0, 0.75, 0.35, 0.10))
	draw_circle(base + Vector2(0, -44), 22.0 + flick, Color(1.0, 0.8, 0.4, 0.14))
	draw_rect(Rect2(base.x - 7, base.y - 34, 14, 34), Color("#efe6d2"))
	draw_colored_polygon(PackedVector2Array([base + Vector2(-5, -36), base + Vector2(5, -36), base + Vector2(flick * 0.6, -54)]), Color("#ffb347"))
	draw_circle(base + Vector2(0, -38), 3.0, Color("#fff3c4"))


func _draw_cat(base: Vector2) -> void:
	var cat := Color("#1f1a17")
	draw_circle(base + Vector2(0, -14), 16.0, cat)
	draw_colored_polygon(PackedVector2Array([base + Vector2(-16, -14), base + Vector2(16, -14), base + Vector2(16, 0), base + Vector2(-16, 0)]), cat)
	draw_circle(base + Vector2(-18, -24), 10.0, cat)
	draw_colored_polygon(PackedVector2Array([base + Vector2(-26, -30), base + Vector2(-22, -42), base + Vector2(-17, -32)]), cat)
	draw_colored_polygon(PackedVector2Array([base + Vector2(-17, -32), base + Vector2(-12, -42), base + Vector2(-10, -29)]), cat)
	draw_line(base + Vector2(-23, -25), base + Vector2(-19, -25), Color("#d4c25a"), 1.5)
	var sway := sin(_t * 1.3) * 8.0
	var tail := PackedVector2Array()
	for i in 9:
		var f := i / 8.0
		tail.append(base + Vector2(16 + f * 22.0, -4 - f * 18.0 + sin(f * PI) * 4.0 + sway * f * f))
	draw_polyline(tail, cat, 5.0, true)
