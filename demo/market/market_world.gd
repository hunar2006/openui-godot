class_name MarketWorld
extends Control
## The night market: Mira's shop, Bram's notice board and Tilda's forge.
## Everything is drawn in _draw(), no image assets. The game fills in stock,
## quests and forge heat; the world shows them.

signal person_clicked(who: String)

const ORDER := ["mira", "bram", "tilda"]
const NAMES := {"mira": "Mira", "bram": "Bram", "tilda": "Tilda"}
const ROLES := {"mira": "Curios", "bram": "Notice Board", "tilda": "Forge"}
## Where each keeper stands, as a fraction of the stall width from its center.
const STAND := {"mira": 0.0, "bram": 0.26, "tilda": -0.04}

const SKY_TOP := Color("#0e1530")
const SKY_LOW := Color("#2a2f5a")
const WOOD := Color("#7a4a28")
const WOOD_LIGHT := Color("#9a6236")
const WOOD_DARK := Color("#4f2f19")
const STONE := Color("#5b5550")
const GOLD := Color("#e8b84a")

## Mira's shelves: item name -> units left.
var stock: Dictionary = {}
## Bram's board: [{id, status}] with status "open", "accepted" or "done".
var quests: Array = []
## Who has something new to say: who -> true.
var marks: Dictionary = {}
## Who is talking right now ("" for nobody).
var talking := ""
## Who the player is talking to ("" for nobody). Others dim a little.
var focus := ""
## Forge glow, 0 to 1. Crafting sets it to 1 and it cools down.
var heat := 0.25
var lantern_lit := false

var _t := 0.0
var _hover := ""
var _blink := {}
var _sparks: Array = []
var _flies: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 18:
		_flies.append(Vector3(rng.randf(), rng.randf_range(0.35, 0.8), rng.randf() * TAU))
	for who in ORDER:
		_blink[who] = [0.0, randf_range(1.0, 4.0)]


func _process(delta: float) -> void:
	_t += delta
	for who in ORDER:
		var b: Array = _blink[who]
		b[1] -= delta
		if b[1] <= 0.0:
			b[0] = 0.14
			b[1] = randf_range(2.0, 5.0)
		b[0] = maxf(b[0] - delta, 0.0)
	heat = move_toward(heat, 0.25, delta * 0.35)
	if heat > 0.6 and randf() < heat * 0.5:
		spark_burst(2)
	for s in _sparks:
		s["v"].y += 520.0 * delta
		s["p"] += s["v"] * delta
		s["life"] -= delta
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s["life"] > 0.0)
	queue_redraw()


func scale_factor() -> float:
	return clampf(size.y / 800.0, 0.6, 1.6)


func ground_y() -> float:
	return size.y * 0.8


func stall_center(who: String) -> Vector2:
	var i := ORDER.find(who)
	return Vector2(size.x * (0.18 + 0.32 * i), ground_y())


## Where a person's feet are, in world coordinates.
func person_base(who: String) -> Vector2:
	return stall_center(who) + Vector2(size.x * 0.26 * STAND[who], -size.y * 0.13)


## A rectangle around a person, for clicks and highlights.
func person_rect(who: String) -> Rect2:
	var k := scale_factor()
	var b := person_base(who)
	return Rect2(b.x - 70 * k, b.y - 220 * k, 140 * k, 240 * k)


func person_head(who: String) -> Vector2:
	return person_base(who) + Vector2(0, -150 * scale_factor())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h := _who_at((event as InputEventMouseMotion).position)
		if h != _hover:
			_hover = h
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" else Control.CURSOR_ARROW
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var who := _who_at(mb.position)
			if who != "":
				accept_event()
				person_clicked.emit(who)


func _who_at(p: Vector2) -> String:
	for who in ORDER:
		var r := person_rect(who).grow(10)
		# Clicking the stall itself counts too.
		var c := stall_center(who)
		var stall := Rect2(c.x - size.x * 0.13, size.y * 0.25, size.x * 0.26, ground_y() - size.y * 0.25)
		if r.has_point(p) or stall.has_point(p):
			return who
	return ""


func spark_burst(count: int = 24) -> void:
	var c := stall_center("tilda") + Vector2(size.x * 0.07, -size.y * 0.1)
	for i in count:
		_sparks.append({"p": c, "v": Vector2(randf_range(-260, 260), randf_range(-420, -120)), "life": randf_range(0.3, 0.9)})


# ---------------------------------------------------------------------------

func _draw() -> void:
	_draw_sky()
	_draw_roofs()
	_draw_lights()
	for who in ORDER:
		_draw_stall(who)
	_draw_ground()
	for who in ORDER:
		_draw_counter_front(who)
	for s in _sparks:
		var a: float = clampf(s["life"] * 2.0, 0.0, 1.0)
		draw_circle(s["p"], 2.2, Color(1.0, 0.75, 0.3, a))
	for f in _flies:
		var p := Vector2(fmod(f.x + sin(_t * 0.2 + f.z) * 0.03 + 1.0, 1.0) * size.x, f.y * size.y + sin(_t * 0.9 + f.z) * 14.0)
		var glow := 0.5 + 0.5 * sin(_t * 3.0 + f.z * 3.0)
		draw_circle(p, 6.0, Color(0.9, 1.0, 0.5, 0.08 * glow))
		draw_circle(p, 1.8, Color(0.95, 1.0, 0.6, 0.7 * glow))


func _draw_sky() -> void:
	var h := size.y
	# The camera zooms in, so the backdrop runs a screen past each edge.
	var l := -size.x
	var r := size.x * 2.0
	draw_polygon(PackedVector2Array([Vector2(l, -h), Vector2(r, -h), Vector2(r, h), Vector2(l, h)]),
		PackedColorArray([SKY_TOP, SKY_TOP, SKY_LOW, SKY_LOW]))
	var moon := Vector2(size.x * 0.88, h * 0.12)
	draw_circle(moon, 70.0, Color(1, 1, 0.85, 0.05))
	draw_circle(moon, 34.0, Color("#f4ecc8"))
	draw_circle(moon + Vector2(-12, -6), 30.0, SKY_TOP.lerp(SKY_LOW, 0.15))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 140:
		var p := Vector2((rng.randf() * 2.0 - 0.5) * size.x, rng.randf() * h * 0.45)
		var tw := 0.4 + 0.6 * absf(sin(_t * rng.randf_range(0.5, 2.0) + i))
		draw_circle(p, rng.randf_range(0.8, 1.8), Color(1, 1, 0.9, tw * 0.8))


func _draw_roofs() -> void:
	var h := size.y
	var base := h * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var x := -size.x
	var c := Color("#161a33")
	while x < size.x * 2.0:
		var w := rng.randf_range(90, 170)
		var top := base - rng.randf_range(40, 140)
		draw_rect(Rect2(x, top, w, h - top), c)
		draw_colored_polygon(PackedVector2Array([Vector2(x - 8, top), Vector2(x + w + 8, top), Vector2(x + w * 0.5, top - rng.randf_range(30, 60))]), c)
		if rng.randf() < 0.7:
			var lit := 0.6 + 0.2 * sin(_t * 0.7 + x)
			draw_rect(Rect2(x + w * 0.3, top + 30, 14, 18), Color(1.0, 0.8, 0.4, lit * 0.7))
		x += w + rng.randf_range(4, 30)


func _draw_lights() -> void:
	var y := size.y * 0.16
	var pts := PackedVector2Array()
	for i in 41:
		var f := i / 40.0
		pts.append(Vector2((f * 2.0 - 0.5) * size.x, y + sin(f * TAU) * size.y * 0.04 + sin(_t + f * 6.0) * 2.0))
	draw_polyline(pts, Color("#2a2420"), 2.0, true)
	var colors := [Color("#ffcf6b"), Color("#ff8a65"), Color("#9ccc65"), Color("#64b5f6"), Color("#ce93d8")]
	for i in range(2, 40, 3):
		var p := pts[i] + Vector2(0, 8)
		var c: Color = colors[i % colors.size()]
		var a := 0.75 + 0.25 * sin(_t * 2.0 + i)
		draw_circle(p, 14.0, Color(c, 0.12 * a))
		draw_circle(p, 5.0, Color(c, a))


func _draw_ground() -> void:
	var g := ground_y()
	draw_rect(Rect2(-size.x, g, size.x * 3.0, size.y * 2.0 - g), Color("#2e2a2a"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var row := 0
	var y := g + 6.0
	while y < size.y * 1.3:
		var x := -size.x * 0.5 + (row % 2) * 24.0
		while x < size.x * 1.5:
			var w := rng.randf_range(34, 56)
			draw_rect(Rect2(x, y, w - 4, 14), Color("#3b3535").darkened(rng.randf() * 0.2))
			x += w
		y += 18
		row += 1
	# Warm light pooling under each stall.
	for who in ORDER:
		var c := stall_center(who)
		draw_set_transform(c + Vector2(0, 10), 0, Vector2(1.0, 0.22))
		draw_circle(Vector2.ZERO, size.x * 0.13, Color(1.0, 0.7, 0.35, 0.07))
		draw_set_transform(Vector2.ZERO)


func _draw_stall(who: String) -> void:
	var c := stall_center(who)
	var k := scale_factor()
	var w := size.x * 0.26
	var top := size.y * 0.3
	var left := c.x - w * 0.5
	# Back wall
	draw_rect(Rect2(left, top, w, c.y - top), Color("#2b1c13"))
	for i in int(w / 40.0):
		draw_line(Vector2(left + i * 40.0 + 40, top), Vector2(left + i * 40.0 + 40, c.y), Color("#22160f"), 2.0)
	match who:
		"mira":
			_draw_shelf(Vector2(left + w * 0.08, top + size.y * 0.12), w * 0.84, ["Healing Potion", "Lantern", "Map of the Marsh"])
			_draw_shelf(Vector2(left + w * 0.08, top + size.y * 0.25), w * 0.84, ["Iron Sword", "Oak Shield"])
		"bram":
			_draw_board(Vector2(c.x - w * 0.15, top + size.y * 0.05), w * 0.6)
		"tilda":
			_draw_forge(Vector2(c.x + w * 0.26, c.y - size.y * 0.13), k)
	# The keeper, behind the counter.
	var b: Array = _blink[who]
	var mouth := (0.5 + 0.5 * sin(_t * 18.0)) if talking == who else 0.0
	var dim := focus != "" and focus != who
	if _hover == who or focus == who:
		var head := person_head(who)
		draw_circle(head, 90.0 * k, Color(1.0, 0.85, 0.5, 0.10))
	MarketPeople.draw_person(self, who, person_base(who), k, _t, b[0] > 0.0, mouth)
	if dim:
		draw_rect(Rect2(left, top, w, c.y - top), Color(0.05, 0.05, 0.12, 0.35))
	_draw_awning(who, Vector2(left, top), w)


func _draw_awning(who: String, pos: Vector2, w: float) -> void:
	var stripes := {"mira": [Color("#5b3a7a"), Color("#efe1c0")], "bram": [Color("#3e5a3a"), Color("#e9dcb8")], "tilda": [Color("#8a3b2e"), Color("#f0d9a8")]}
	var cols: Array = stripes[who]
	var n := 8
	var sw := w / n
	var depth := size.y * 0.05
	for i in n:
		var x := pos.x + i * sw
		draw_colored_polygon(PackedVector2Array([Vector2(x, pos.y - depth), Vector2(x + sw, pos.y - depth), Vector2(x + sw, pos.y), Vector2(x, pos.y)]), cols[i % 2])
		draw_circle(Vector2(x + sw * 0.5, pos.y), sw * 0.5, cols[i % 2])
	draw_rect(Rect2(pos.x - 6, pos.y - depth - 8, w + 12, 8), WOOD_DARK)
	# Sign
	var font := get_theme_default_font()
	var title: String = NAMES[who] + "'s " + ROLES[who] if who != "bram" else "Bram's " + ROLES[who]
	var fs := int(18 * scale_factor())
	var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var sign_rect := Rect2(pos.x + w * 0.5 - tw * 0.5 - 14, pos.y - depth - 46 * scale_factor(), tw + 28, 34 * scale_factor())
	draw_rect(sign_rect, WOOD)
	draw_rect(sign_rect, WOOD_DARK, false, 3.0)
	draw_string(font, Vector2(sign_rect.position.x + 14, sign_rect.position.y + sign_rect.size.y * 0.72), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#f6e7c4"))
	if marks.get(who, false):
		var head := person_head(who) + Vector2(0, -110 * scale_factor() + sin(_t * 4.0) * 5.0)
		draw_circle(head, 16 * scale_factor(), GOLD)
		draw_string(font, head + Vector2(-4, 8) * scale_factor(), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, int(24 * scale_factor()), Color("#3a2410"))


func _draw_counter_front(who: String) -> void:
	var c := stall_center(who)
	var w := size.x * 0.27
	var y := c.y - size.y * 0.13
	draw_rect(Rect2(c.x - w * 0.5, y, w, c.y - y), WOOD)
	draw_rect(Rect2(c.x - w * 0.5, y, w, 12), WOOD_LIGHT)
	draw_rect(Rect2(c.x - w * 0.5, y + 12, w, 4), WOOD_DARK)
	var x := c.x - w * 0.5 + 30
	while x < c.x + w * 0.5:
		draw_line(Vector2(x, y + 26), Vector2(x, c.y), WOOD_DARK, 2.0)
		x += 70
	if who == "mira":
		_draw_candle(Vector2(c.x - w * 0.36, y))
		_draw_cat(Vector2(c.x + w * 0.34, y))
	elif who == "tilda":
		_draw_anvil(Vector2(c.x - w * 0.3, y), scale_factor())
	elif who == "bram":
		_draw_lantern_post(Vector2(c.x + w * 0.5 + 18, c.y), scale_factor())
	var name_y := c.y + 26 * scale_factor()
	var font := get_theme_default_font()
	if _hover == who and focus == "":
		var label: String = "Talk to " + NAMES[who]
		var fs := int(17 * scale_factor())
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_rect(Rect2(c.x - tw * 0.5 - 12, name_y - fs, tw + 24, fs + 14), Color(0.05, 0.04, 0.03, 0.75))
		draw_string(font, Vector2(c.x - tw * 0.5, name_y + 2), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GOLD)


func _draw_shelf(pos: Vector2, width: float, items: Array) -> void:
	var slot := width / items.size()
	for i in items.size():
		var count: int = mini(int(stock.get(items[i], 0)), 4)
		for k in count:
			_draw_prop(items[i], pos + Vector2(slot * i + 10 + k * (slot - 26) / 4.0, 0), k)
	draw_rect(Rect2(pos.x - 8, pos.y, width + 16, 9), WOOD_LIGHT)
	draw_rect(Rect2(pos.x - 8, pos.y + 9, width + 16, 4), WOOD_DARK)


func _draw_prop(item: String, base: Vector2, k: int) -> void:
	match item:
		"Healing Potion":
			draw_circle(base + Vector2(8, -10), 9.0, Color("#d6455a") if k % 2 == 0 else Color("#e0566a"))
			draw_rect(Rect2(base.x + 5, base.y - 26, 6, 9), Color("#cfd8dc"))
			draw_rect(Rect2(base.x + 4, base.y - 29, 8, 4), Color("#8d6e63"))
			draw_circle(base + Vector2(5, -13), 2.5, Color(1, 1, 1, 0.5))
		"Lantern":
			draw_circle(base + Vector2(9, -14), 14.0, Color(1.0, 0.8, 0.35, 0.12))
			draw_rect(Rect2(base.x + 2, base.y - 24, 14, 20), Color("#2b2b2b"))
			draw_rect(Rect2(base.x + 4, base.y - 21, 10, 15), Color(1.0, 0.78, 0.3, 0.55 + 0.15 * sin(_t * 6.0 + k)))
		"Iron Sword":
			var p := base + Vector2(10, 0)
			draw_line(p, p + Vector2(0, -40), Color("#cfd8dc"), 4.0)
			draw_line(p + Vector2(-8, -10), p + Vector2(8, -10), GOLD, 3.0)
		"Oak Shield":
			draw_circle(base + Vector2(12, -16), 15.0, WOOD)
			draw_arc(base + Vector2(12, -16), 15.0, 0, TAU, 24, Color("#9e9e9e"), 2.5)
		"Map of the Marsh":
			draw_rect(Rect2(base.x, base.y - 12, 26, 12), Color("#e8d5a8"))
			draw_line(base + Vector2(6, -6), base + Vector2(20, -6), Color("#a5482a"), 1.5)


func _draw_board(top_center: Vector2, width: float) -> void:
	var h := size.y * 0.24
	var r := Rect2(top_center.x - width * 0.5, top_center.y, width, h)
	draw_rect(r.grow(8), WOOD_DARK)
	draw_rect(r, Color("#6b4a2e"))
	var n := maxi(quests.size(), 1)
	for i in quests.size():
		var q: Dictionary = quests[i]
		if q.get("status") == "done":
			continue
		var cx := r.position.x + r.size.x * (i + 0.5) / n
		var note := Rect2(cx - 34, r.position.y + 18 + (i % 2) * 14, 68, 84)
		draw_set_transform(note.get_center(), (i - 1) * 0.08, Vector2.ONE)
		var local := Rect2(-note.size * 0.5, note.size)
		draw_rect(local, Color("#efe1bf"))
		for l in 5:
			draw_line(Vector2(-24, -24 + l * 11), Vector2(24 - (l % 2) * 10, -24 + l * 11), Color("#9c8a68"), 2.0)
		var pin := Color("#c0392b") if q.get("status") == "accepted" else Color("#3e7cb1")
		draw_circle(Vector2(0, -36), 5.0, pin)
		if q.get("status") == "accepted":
			draw_string(get_theme_default_font(), Vector2(-28, 34), "TAKEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#c0392b"))
		draw_set_transform(Vector2.ZERO)


func _draw_lantern_post(base: Vector2, k: float) -> void:
	var top := base + Vector2(0, -230 * k)
	draw_line(base, top, Color("#1f1a17"), 6.0)
	draw_line(top, top + Vector2(-26 * k, 0), Color("#1f1a17"), 4.0)
	var lamp := top + Vector2(-26 * k, 24 * k)
	if lantern_lit:
		var flick := 1.0 + 0.08 * sin(_t * 9.0)
		draw_circle(lamp, 70 * k * flick, Color(1.0, 0.8, 0.4, 0.10))
		draw_circle(lamp, 30 * k * flick, Color(1.0, 0.8, 0.4, 0.18))
	draw_rect(Rect2(lamp.x - 10 * k, lamp.y - 16 * k, 20 * k, 30 * k), Color("#2b2b2b"))
	draw_rect(Rect2(lamp.x - 7 * k, lamp.y - 12 * k, 14 * k, 22 * k), Color(1.0, 0.8, 0.35, 0.85) if lantern_lit else Color("#3a3a46"))


func _draw_forge(base: Vector2, k: float) -> void:
	var w := 150.0 * k
	var h := 150.0 * k
	var r := Rect2(base.x - w * 0.5, base.y - h, w, h)
	draw_rect(Rect2(r.position.x + w * 0.32, r.position.y - 90 * k, w * 0.36, 90 * k), Color("#3d3a3f"))
	draw_rect(r, STONE)
	for row in 6:
		for col in 4:
			var bx := r.position.x + col * w / 4.0 + (row % 2) * w / 8.0
			draw_rect(Rect2(bx, r.position.y + row * h / 6.0, w / 4.0 - 3, h / 6.0 - 3), STONE.darkened(0.1 + 0.05 * ((row + col) % 2)), false, 1.5)
	var mouth := Rect2(r.position.x + w * 0.2, r.position.y + h * 0.4, w * 0.6, h * 0.42)
	var glow := 0.55 + 0.45 * heat + 0.08 * sin(_t * 7.0)
	draw_circle(mouth.get_center(), w * (0.7 + heat * 0.5), Color(1.0, 0.45, 0.1, 0.10 * glow))
	draw_rect(mouth, Color(1.0, 0.42 + 0.2 * heat, 0.12, glow))
	draw_rect(Rect2(mouth.position.x, mouth.end.y - 10 * k, mouth.size.x, 10 * k), Color("#ffdd88"))


func _draw_anvil(base: Vector2, k: float) -> void:
	var c := Color("#30343b")
	draw_rect(Rect2(base.x - 10 * k, base.y - 34 * k, 20 * k, 30 * k), c)
	draw_colored_polygon(PackedVector2Array([base + Vector2(-46, -48) * k, base + Vector2(30, -48) * k, base + Vector2(52, -40) * k, base + Vector2(30, -34) * k, base + Vector2(-34, -34) * k]), c.lightened(0.1))
	draw_line(base + Vector2(-40, -48) * k, base + Vector2(28, -48) * k, c.lightened(0.35), 2.0)


func _draw_candle(base: Vector2) -> void:
	var flick := sin(_t * 9.0) * 1.5 + sin(_t * 23.0) * 0.8
	draw_circle(base + Vector2(0, -44), 36.0 + flick, Color(1.0, 0.75, 0.35, 0.10))
	draw_rect(Rect2(base.x - 6, base.y - 30, 12, 30), Color("#efe6d2"))
	draw_colored_polygon(PackedVector2Array([base + Vector2(-5, -32), base + Vector2(5, -32), base + Vector2(flick * 0.6, -50)]), Color("#ffb347"))


func _draw_cat(base: Vector2) -> void:
	var cat := Color("#1f1a17")
	draw_circle(base + Vector2(0, -14), 15.0, cat)
	draw_circle(base + Vector2(-17, -23), 9.0, cat)
	draw_colored_polygon(PackedVector2Array([base + Vector2(-25, -29), base + Vector2(-21, -40), base + Vector2(-16, -31)]), cat)
	draw_colored_polygon(PackedVector2Array([base + Vector2(-16, -31), base + Vector2(-11, -40), base + Vector2(-9, -28)]), cat)
	var sway := sin(_t * 1.3) * 8.0
	var tail := PackedVector2Array()
	for i in 9:
		var f := i / 8.0
		tail.append(base + Vector2(15 + f * 20.0, -4 - f * 16.0 + sway * f * f))
	draw_polyline(tail, cat, 5.0, true)
