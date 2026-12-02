extends RefCounted
## Side-view articulated figures drawn in code: head and headwrap, robe, two-part
## arms and legs, round leather shield (daraqa) and a straight sword.
## Placeholder for the illustrator's rigged characters; only fictional people
## are ever drawn with it.
##
## pose keys (all optional, 0..1 unless noted):
##   walk   phase in radians (advances while moving)
##   guard  shield raised in front
##   swing  strike progress (0 = raised back, 1 = follow-through)
##   recoil knocked back
##   kneel  kneeling, hands raised (asking for mercy)
##   sit    sitting on the ground
##   flee   running away, arms up
##   sword  bool, still holding the sword
##   shield bool
##   bob    breathing offset in px
## look keys: robe, sash, wrap, skin, litham (bool: cloth across the lower face)

const THIGH := 36.0
const SHIN := 36.0
const TORSO := 52.0
const UPPER := 28.0
const FORE := 26.0
const HEAD := 14.0


static func draw(ci: CanvasItem, feet: Vector2, facing: float, pose: Dictionary, look: Dictionary) -> void:
	var f := signf(facing) if facing != 0.0 else 1.0
	var walk: float = pose.get("walk", 0.0)
	var guard: float = pose.get("guard", 0.0)
	var swing: float = pose.get("swing", -1.0)
	var recoil: float = pose.get("recoil", 0.0)
	var kneel: float = pose.get("kneel", 0.0)
	var sit: float = pose.get("sit", 0.0)
	var flee: float = pose.get("flee", 0.0)
	var bob: float = pose.get("bob", 0.0)
	var moving: bool = pose.get("moving", false)

	var robe: Color = look.get("robe", Color("#e8dcc4"))
	var sash: Color = look.get("sash", Color("#b5523b"))
	var wrap: Color = look.get("wrap", Color("#f1e9d8"))
	var skin: Color = look.get("skin", Color("#a8765a"))
	var limb_back := robe.darkened(0.3)
	var skin_back := skin.darkened(0.25)

	# Leg angles (0 = straight down, + = forward).
	var swing_l := sin(walk) * (0.55 if moving else 0.0)
	var t1a := swing_l
	var t2a := -swing_l
	var k1 := maxf(0.0, -sin(walk)) * 0.7 if moving else 0.08
	var k2 := maxf(0.0, sin(walk)) * 0.7 if moving else 0.08
	var lean := -0.25 * recoil + 0.12 * flee + 0.1 * guard
	var hip_drop := 0.0
	if kneel > 0.0:
		t1a = lerpf(t1a, 1.4, kneel)
		k1 = lerpf(k1, -1.5, kneel)
		t2a = lerpf(t2a, -0.2, kneel)
		k2 = lerpf(k2, 2.6, kneel)
		hip_drop = 30.0 * kneel
		lean += 0.25 * kneel
	if sit > 0.0:
		t1a = lerpf(t1a, 1.5, sit)
		k1 = lerpf(k1, -0.3, sit)
		t2a = lerpf(t2a, 1.4, sit)
		k2 = lerpf(k2, -0.5, sit)
		hip_drop = 58.0 * sit
		lean -= 0.1 * sit

	var hip := feet + Vector2(0, -(THIGH + SHIN) + hip_drop + bob * 0.3 - absf(sin(walk)) * (3.0 if moving else 0.0))
	var neck := hip + _dir(lean, f, true) * TORSO
	var head := neck + _dir(lean * 0.6, f, true) * (HEAD + 4) + Vector2(0, bob * 0.2)
	var shoulder := neck + Vector2(0, 6)

	# Arms: back arm (sword), front arm (shield). Angles: 0 = down, + = forward.
	var a_back_u := 0.2
	var a_back_f := 0.5
	var a_front_u := 0.25
	var a_front_f := 0.6
	if moving:
		a_back_u += -sin(walk) * 0.4
		a_front_u += sin(walk) * 0.4
	if guard > 0.0:
		a_front_u = lerpf(a_front_u, 1.35, guard)
		a_front_f = lerpf(a_front_f, 1.55, guard)
	if swing >= 0.0:
		# Wind back high, then cut forward and down.
		var sw := ease(swing, 0.4)
		a_back_u = lerpf(-2.4, 1.2, sw)
		a_back_f = lerpf(-2.6, 1.0, sw)
	if kneel > 0.0:
		a_back_u = lerpf(a_back_u, 2.4, kneel)
		a_back_f = lerpf(a_back_f, 2.9, kneel)
		a_front_u = lerpf(a_front_u, 2.2, kneel)
		a_front_f = lerpf(a_front_f, 2.8, kneel)
	if flee > 0.0:
		a_back_u = lerpf(a_back_u, 2.6, flee)
		a_back_f = lerpf(a_back_f, 3.0, flee)
		a_front_u = lerpf(a_front_u, 2.8, flee)
		a_front_f = lerpf(a_front_f, 3.1, flee)
	if sit > 0.0:
		a_back_u = lerpf(a_back_u, 0.6, sit)
		a_back_f = lerpf(a_back_f, 1.4, sit)
		a_front_u = lerpf(a_front_u, 0.8, sit)
		a_front_f = lerpf(a_front_f, 1.6, sit)

	var elbow_b := shoulder + _dir(a_back_u, f) * UPPER
	var hand_b := elbow_b + _dir(a_back_f, f) * FORE
	var elbow_f := shoulder + _dir(a_front_u, f) * UPPER
	var hand_f := elbow_f + _dir(a_front_f, f) * FORE

	var knee1 := hip + _dir(t1a, f) * THIGH
	var foot1 := knee1 + _dir(t1a - k1, f) * SHIN
	var knee2 := hip + _dir(t2a, f) * THIGH
	var foot2 := knee2 + _dir(t2a - k2, f) * SHIN

	# Shadow (an ellipse built by hand, so the caller's transform is kept).
	var shadow := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		shadow.append(feet + Vector2(cos(a) * 30.0, 2.0 + sin(a) * 6.5))
	ci.draw_colored_polygon(shadow, Color(0, 0, 0, 0.25))

	# Back limbs.
	_limb(ci, [shoulder, elbow_b, hand_b], limb_back, 9.0)
	ci.draw_circle(hand_b, 4.5, skin_back)
	if pose.get("sword", false):
		_sword(ci, hand_b, (hand_b - elbow_b).normalized())
	_limb(ci, [hip, knee2, foot2], skin_back, 9.0)
	_foot(ci, foot2, f, Color("#5b4636").darkened(0.2))

	# Robe (thawb) from shoulders to below the knee, swaying with the stride.
	var hem_c := hip + _dir(lean * 0.3, f) * 30.0
	var sway := sin(walk) * (5.0 if moving else 0.0)
	var robe_pts := PackedVector2Array([
		neck + Vector2(-11 * f, 2), neck + Vector2(11 * f, 2),
		hip + Vector2(14 * f, 0), hem_c + Vector2((19 + sway) * f, 6),
		hem_c + Vector2((-19 + sway) * f, 6), hip + Vector2(-14 * f, 0)])
	ci.draw_colored_polygon(robe_pts, robe)
	ci.draw_line(hip + Vector2(-14, -4), hip + Vector2(14, -4), sash, 6.0)

	# Front leg.
	_limb(ci, [hip + Vector2(0, 6), knee1, foot1], skin, 9.0)
	_foot(ci, foot1, f, Color("#5b4636"))

	# Head and wrap.
	ci.draw_line(neck, head, skin, 8.0)
	ci.draw_circle(head, HEAD, skin)
	ci.draw_circle(head + Vector2(-3 * f, -4), HEAD * 0.98, wrap)
	ci.draw_circle(head + Vector2(5 * f, 2), HEAD * 0.62, skin)
	var tail := PackedVector2Array([head + Vector2(-8 * f, -6), head + Vector2(-20 * f, 8 + sway), head + Vector2(-10 * f, 6)])
	ci.draw_colored_polygon(tail, wrap.darkened(0.1))
	if look.get("litham", false):
		ci.draw_rect(Rect2(head + Vector2(-2 if f > 0 else -12, 2), Vector2(14, 8)), wrap.darkened(0.15))
		ci.draw_circle(head + Vector2(8 * f, -1), 1.6, Color(0.1, 0.08, 0.06))
	else:
		ci.draw_circle(head + Vector2(8 * f, 0), 1.7, Color(0.12, 0.09, 0.07))
		ci.draw_line(head + Vector2(5 * f, 7), head + Vector2(9 * f, 7), Color(0.3, 0.18, 0.14), 1.2)

	# Front arm and shield.
	_limb(ci, [shoulder, elbow_f, hand_f], robe.darkened(0.08), 9.0)
	ci.draw_circle(hand_f, 4.5, skin)
	if pose.get("shield", false):
		var sp := hand_f + Vector2(4 * f, 0)
		ci.draw_circle(sp, 19.0, Color("#6b4a2e"))
		ci.draw_arc(sp, 19.0, 0.0, TAU, 24, Color("#3e2a1a"), 3.0, true)
		ci.draw_arc(sp, 12.0, 0.0, TAU, 20, Color("#8a6440"), 1.5, true)
		ci.draw_circle(sp, 4.0, Color("#c9a227"))


static func _dir(a: float, f: float, up := false) -> Vector2:
	if up:
		return Vector2(sin(a) * f, -cos(a))
	return Vector2(sin(a) * f, cos(a))


static func _limb(ci: CanvasItem, pts: Array, c: Color, w: float) -> void:
	for i in pts.size() - 1:
		ci.draw_line(pts[i], pts[i + 1], c, w, true)
		ci.draw_circle(pts[i + 1], w * 0.5, c)
	ci.draw_circle(pts[0], w * 0.5, c)


static func _foot(ci: CanvasItem, p: Vector2, f: float, c: Color) -> void:
	ci.draw_line(p + Vector2(-3 * f, 0), p + Vector2(9 * f, 0), c, 5.0, true)


static func _sword(ci: CanvasItem, hand: Vector2, along: Vector2) -> void:
	var tip := hand + along * 52.0
	ci.draw_line(hand - along * 8.0, hand, Color("#3a2a1c"), 4.0, true)
	ci.draw_line(hand + along.orthogonal() * 7.0, hand - along.orthogonal() * 7.0, Color("#8a6a2a"), 3.0, true)
	ci.draw_line(hand, tip, Color("#cfd3d8"), 3.5, true)
	ci.draw_line(hand, tip, Color(1, 1, 1, 0.5), 1.0, true)
