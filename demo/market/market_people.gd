class_name MarketPeople
extends RefCounted
## The three stallkeepers, drawn with plain shapes on any CanvasItem so the
## world and the dialogue portrait share one drawing.

const LOOKS := {
	"mira": {"robe": Color("#3f5f7a"), "trim": Color("#e8b84a"), "hair": Color("#c9662f"), "skin": Color("#e9b98f"), "hat": "witch", "hat_color": Color("#5b3a7a")},
	"bram": {"robe": Color("#3e5a3a"), "trim": Color("#b08d57"), "hair": Color("#cfcac0"), "skin": Color("#d9a37c"), "hat": "helm", "hat_color": Color("#8a8f96"), "beard": true},
	"tilda": {"robe": Color("#8a3b2e"), "trim": Color("#5a4636"), "hair": Color("#2b1d14"), "skin": Color("#b9835a"), "hat": "bandana", "hat_color": Color("#d9a441"), "apron": true},
}


## Draws a stallkeeper standing with their feet at [param base], scaled by [param k].
## [param t] is the time in seconds; [param mouth] opens the mouth (0 to 1).
static func draw_person(ci: CanvasItem, who: String, base: Vector2, k: float, t: float, blink: bool, mouth: float, head_only := false) -> void:
	var look: Dictionary = LOOKS[who]
	ci.draw_set_transform(base, 0.0, Vector2(k, k))
	var bob := sin(t * 1.6 + who.length()) * 2.0
	var top := Vector2(0, -170 + bob)
	if not head_only:
		_draw_body(ci, look, top)
	# Hair behind the head
	if look["hat"] != "helm":
		ci.draw_circle(top + Vector2(0, 44), 31.0, look["hair"])
		if who == "mira":
			ci.draw_colored_polygon(PackedVector2Array([top + Vector2(-32, 44), top + Vector2(32, 44), top + Vector2(36, 92), top + Vector2(-36, 92)]), look["hair"])
	ci.draw_circle(top + Vector2(0, 46), 26.0, look["skin"])
	if look.get("beard", false):
		ci.draw_colored_polygon(PackedVector2Array([top + Vector2(-24, 50), top + Vector2(24, 50), top + Vector2(16, 82), top + Vector2(0, 90), top + Vector2(-16, 82)]), look["hair"])
	var eye_h := 1.0 if blink else 4.5
	for ex in [-9.0, 9.0]:
		ci.draw_rect(Rect2(top.x + ex - 2.5, top.y + 42 - eye_h * 0.5, 5, eye_h), Color("#2b1d14"))
	ci.draw_circle(top + Vector2(-15, 54), 4.0, Color(0.9, 0.4, 0.4, 0.35))
	ci.draw_circle(top + Vector2(15, 54), 4.0, Color(0.9, 0.4, 0.4, 0.35))
	var mouth_y := 62.0 if look.get("beard", false) else 58.0
	if mouth > 0.2:
		ci.draw_circle(top + Vector2(0, mouth_y), 2.0 + mouth * 3.0, Color("#7a2e2e"))
	else:
		ci.draw_arc(top + Vector2(0, mouth_y - 4), 7.0, 0.3, PI - 0.3, 10, Color("#7a2e2e"), 2.0)
	_draw_hat(ci, look, top, t)
	ci.draw_set_transform(Vector2.ZERO)


static func _draw_body(ci: CanvasItem, look: Dictionary, top: Vector2) -> void:
	var robe: Color = look["robe"]
	ci.draw_colored_polygon(PackedVector2Array([top + Vector2(-36, 70), top + Vector2(36, 70), top + Vector2(60, 175), top + Vector2(-60, 175)]), robe)
	ci.draw_colored_polygon(PackedVector2Array([top + Vector2(-36, 70), top + Vector2(-12, 70), top + Vector2(-20, 175), top + Vector2(-60, 175)]), robe.darkened(0.25))
	if look.get("apron", false):
		ci.draw_colored_polygon(PackedVector2Array([top + Vector2(-24, 88), top + Vector2(24, 88), top + Vector2(34, 175), top + Vector2(-34, 175)]), look["trim"])
		ci.draw_line(top + Vector2(-24, 88), top + Vector2(-30, 72), look["trim"], 3.0)
		ci.draw_line(top + Vector2(24, 88), top + Vector2(30, 72), look["trim"], 3.0)
		# Bare forearms of a smith.
		ci.draw_line(top + Vector2(-38, 96), top + Vector2(-48, 130), look["skin"], 11.0)
		ci.draw_line(top + Vector2(38, 96), top + Vector2(48, 130), look["skin"], 11.0)
	else:
		ci.draw_line(top + Vector2(-30, 98), top + Vector2(30, 98), look["trim"], 3.0)


static func _draw_hat(ci: CanvasItem, look: Dictionary, top: Vector2, t: float) -> void:
	var c: Color = look["hat_color"]
	match look["hat"]:
		"witch":
			ci.draw_colored_polygon(PackedVector2Array([top + Vector2(-44, 26), top + Vector2(44, 26), top + Vector2(34, 18), top + Vector2(-34, 18)]), c.darkened(0.2))
			ci.draw_colored_polygon(PackedVector2Array([top + Vector2(-26, 20), top + Vector2(26, 20), top + Vector2(14 + sin(t) * 2.0, -38)]), c)
			ci.draw_circle(top + Vector2(-6, 2), 3.0, Color("#e8b84a"))
		"helm":
			ci.draw_arc(top + Vector2(0, 40), 28.0, PI, TAU, 20, c, 12.0)
			ci.draw_rect(Rect2(top.x - 34, top.y + 34, 68, 7), c.darkened(0.2))
			ci.draw_line(top + Vector2(0, 8), top + Vector2(0, 34), c.lightened(0.25), 4.0)
		"bandana":
			ci.draw_arc(top + Vector2(0, 46), 27.0, PI + 0.25, TAU - 0.25, 18, c, 11.0)
			ci.draw_colored_polygon(PackedVector2Array([top + Vector2(22, 30), top + Vector2(40 + sin(t * 2.0) * 3.0, 22), top + Vector2(36, 38)]), c.darkened(0.15))
