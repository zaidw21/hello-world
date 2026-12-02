extends Control
## Badr: a side-view defensive fight at the wells.
## Saif blocks, parries (block just as a blow lands) and strikes to disarm.
## A beaten fighter drops his sword and flees: no one dies, no blood, no kill
## count. Saif's courage drains when he is hit; at zero, Nana rewinds.
## The last wave holds a young conscript who kneels and asks for mercy: the
## battle pauses (mercy_moment) until the level runner resolves it.
## The wider battle is only distant dust and banners; companions never appear.

signal finished(success: bool)
signal mercy_moment

const Puppet := preload("res://scripts/puppet.gd")
const DESIGN := Vector2(1280, 720)
const GROUND := 610.0
const WELL_X := 170.0
const SPEED := 230.0
const REACH := 118.0
const ENGAGE := 100.0
const PARRY_WINDOW := 0.28
const STRIKE_TIME := 0.38
const HURT := 0.12
const END_TIME := 1.0
const FIG := 1.3             # character scale on the battlefield

const KINDS := {
	"fighter": {"resolve": 3, "windup": 0.8, "speed": 120.0, "robe": "#5a2f38", "wrap": "#3a2630"},
	"veteran": {"resolve": 5, "windup": 0.6, "speed": 140.0, "robe": "#2f3a5a", "wrap": "#1f2638"},
	"conscript": {"resolve": 2, "windup": 1.0, "speed": 100.0, "robe": "#7a6a52", "wrap": "#5c4f3c"},
}

var spec: Dictionary = {}
var hint_text := ""

var _x := 330.0
var _facing := 1.0
var _walk := 0.0
var _moving := false
var _blocking := false
var _block_time := 0.0
var _strike := -1.0
var _hurt := 0.0
var _courage := 1.0
var _enemies: Array = []
var _swords: Array = []      # dropped swords: {pos, vel, rot, spin, rest}
var _flashes: Array = []     # {pos, text, t, colour}
var _waves: Array = []
var _wave := -1
var _spawn_x := 1360.0
var _t := 0.0
var _paused := false
var _prisoner = null
var _done := false
var _success := false
var _end_left := 0.0
var _touch := {}             # touch index -> button name
var _prev_strike_key := false
var _dust: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_waves = spec.get("waves", [["fighter"]])
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 14:
		_dust.append([rng.randf_range(560, 1280), rng.randf_range(0, TAU), rng.randf_range(40, 90)])
	_next_wave()


# --- public, used by the level runner and tests -----------------------------

## After the mercy choice: the conscript is taken prisoner and given water.
func resolve_mercy() -> void:
	for e in _enemies:
		if e.state == "plead":
			e.state = "prisoner"
			e.timer = 0.0
			_prisoner = e
	_paused = false


func _finish(success: bool) -> void:
	if _done:
		return
	_done = true
	_success = success
	_end_left = END_TIME


# --- loop ------------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	for fl in _flashes:
		fl.t += delta
	_flashes = _flashes.filter(func(fl): return fl.t < 0.9)
	_update_swords(delta)
	if _done:
		_end_left -= delta
		if _end_left <= 0.0 and _end_left > -1000.0:
			_end_left = -INF
			finished.emit(_success)
		return
	if _paused:
		return

	_read_input(delta)
	_courage = minf(1.0, _courage + 0.015 * delta)
	for e in _enemies:
		_update_enemy(e, delta)
	_enemies = _enemies.filter(func(e): return e.state != "gone")

	if _courage <= 0.0:
		_finish(false)
		return
	var active := _enemies.filter(func(e): return e.state not in ["prisoner"])
	if active.is_empty():
		if _wave + 1 < _waves.size():
			_next_wave()
		elif _prisoner == null or _prisoner.timer > 1.6:
			_finish(true)


func _next_wave() -> void:
	_wave += 1
	var kinds: Array = _waves[_wave]
	for i in kinds.size():
		var k: Dictionary = KINDS.get(kinds[i], KINDS.fighter)
		_enemies.append({
			"kind": kinds[i], "x": _spawn_x + i * 150.0, "facing": -1.0, "state": "approach",
			"timer": 0.0, "resolve": k.resolve, "max": k.resolve, "windup": k.windup,
			"speed": k.speed, "walk": randf() * TAU, "recoil": 0.0, "sword": true,
			"look": {"robe": Color(k.robe), "wrap": Color(k.wrap), "skin": Color("#9c6b50"),
					"sash": Color("#2a1e18"), "litham": kinds[i] != "conscript"},
		})


func _read_input(delta: float) -> void:
	var left := Input.is_action_pressed("ui_left") or Input.is_physical_key_pressed(KEY_A) or _touch.values().has("left")
	var right := Input.is_action_pressed("ui_right") or Input.is_physical_key_pressed(KEY_D) or _touch.values().has("right")
	var block := Input.is_physical_key_pressed(KEY_K) or Input.is_physical_key_pressed(KEY_SHIFT) or _touch.values().has("block")
	var strike_key := Input.is_physical_key_pressed(KEY_J) or Input.is_physical_key_pressed(KEY_SPACE)
	if strike_key and not _prev_strike_key:
		_try_strike()
	_prev_strike_key = strike_key

	if block and not _blocking:
		_block_time = 0.0
	_blocking = block and _strike < 0.0
	_block_time += delta

	_hurt = maxf(0.0, _hurt - delta)
	if _strike >= 0.0:
		_strike += delta / STRIKE_TIME
		if _strike >= 0.45 and _strike - delta / STRIKE_TIME < 0.45:
			_land_strike()
		if _strike >= 1.0:
			_strike = -1.0

	var dir := (1.0 if right else 0.0) - (1.0 if left else 0.0)
	_moving = dir != 0.0 and _hurt <= 0.0
	if _moving:
		_facing = dir
		var speed := SPEED * (0.45 if _blocking else 1.0)
		_x = clampf(_x + dir * speed * delta, WELL_X + 60.0, DESIGN.x - 60.0)
		_walk += delta * 9.0
	# Do not walk through an enemy that is fighting.
	for e in _enemies:
		if e.state in ["approach", "windup", "recover", "stagger"] and absf(e.x - _x) < 70.0:
			_x = e.x - 70.0 * signf(e.x - _x)


func _try_strike() -> void:
	if _strike < 0.0 and _hurt <= 0.0:
		_strike = 0.0
		_blocking = false


func _land_strike() -> void:
	for e in _enemies:
		if e.state not in ["approach", "windup", "recover", "stagger"]:
			continue
		var d: float = (e.x - _x) * _facing
		if d > 0.0 and d < REACH:
			var dmg := 2 if e.state == "windup" else 1
			e.resolve -= dmg
			e.state = "stagger"
			e.timer = 0.0
			e.recoil = 1.0
			e.x += 28.0 * _facing
			_flash(Vector2(e.x, GROUND - 150), ContentDB.t("FX_INTERRUPT") if dmg == 2 else "", UI.GOLD_SOFT)
			if e.resolve <= 0:
				_beaten(e)
			return


func _beaten(e: Dictionary) -> void:
	if e.kind == "conscript":
		e.state = "plead"
		e.sword = false
		_drop_sword(Vector2(e.x, GROUND - 90), e.facing)
		_paused = true
		mercy_moment.emit()
	else:
		e.state = "flee"
		e.sword = false
		e.facing = 1.0 if e.x >= _x else -1.0
		_drop_sword(Vector2(e.x, GROUND - 90), e.facing)
		_flash(Vector2(e.x, GROUND - 170), ContentDB.t("FX_DISARMED"), UI.GOLD)


func _update_enemy(e: Dictionary, delta: float) -> void:
	e.timer += delta
	e.recoil = maxf(0.0, e.recoil - delta * 3.0)
	match e.state:
		"approach":
			var gap: float = e.x - _x
			e.facing = -1.0 if gap > 0.0 else 1.0
			var want := ENGAGE
			# Queue behind whoever is already fighting.
			for o in _enemies:
				if o != e and o.state in ["windup", "recover", "stagger"] and absf(o.x - _x) < absf(gap):
					want = ENGAGE + 120.0
			if absf(gap) > want:
				e.x -= signf(gap) * e.speed * delta
				e.walk += delta * 8.0
			elif want == ENGAGE:
				e.state = "windup"
				e.timer = 0.0
		"windup":
			if e.timer >= e.windup:
				_enemy_hit(e)
		"recover":
			if e.timer >= 0.8:
				e.state = "approach"
		"stagger":
			if e.timer >= 0.55:
				e.state = "approach"
		"flee":
			e.x += e.facing * 260.0 * delta
			e.walk += delta * 12.0
			if e.x < -100.0 or e.x > DESIGN.x + 100.0:
				e.state = "gone"
		"prisoner":
			# Walks to the well and sits; Saif brings him water.
			if absf(e.x - (WELL_X + 70.0)) > 6.0:
				e.facing = -1.0
				e.x -= 90.0 * delta
				e.walk += delta * 6.0
				e.timer = 0.0


func _enemy_hit(e: Dictionary) -> void:
	var in_reach: bool = absf(e.x - _x) < ENGAGE + 30.0
	var facing_him: bool = signf(e.x - _x) == _facing
	if in_reach and _blocking and facing_him:
		if _block_time <= PARRY_WINDOW:
			e.resolve -= 2
			e.state = "stagger"
			e.recoil = 1.0
			e.x += 40.0 * _facing
			_flash(Vector2(e.x, GROUND - 160), ContentDB.t("FX_PARRY"), UI.GOLD)
			if e.resolve <= 0:
				_beaten(e)
		else:
			e.state = "recover"
			_x -= 16.0 * _facing
			_flash(Vector2(_x + 30 * _facing, GROUND - 120), ContentDB.t("FX_BLOCKED"), UI.MARBLE)
	elif in_reach:
		_courage = maxf(0.0, _courage - HURT)
		_hurt = 0.35
		_strike = -1.0
		_x = clampf(_x - 34.0 * signf(e.x - _x), WELL_X + 60.0, DESIGN.x - 60.0)
		e.state = "recover"
	else:
		e.state = "recover"
	e.timer = 0.0


func _drop_sword(p: Vector2, facing: float) -> void:
	_swords.append({"pos": p, "vel": Vector2(-facing * 120.0, -260.0), "rot": 0.0, "spin": 9.0 * -facing, "rest": false})


func _update_swords(delta: float) -> void:
	for s in _swords:
		if s.rest:
			continue
		s.vel.y += 900.0 * delta
		s.pos += s.vel * delta
		s.rot += s.spin * delta
		if s.pos.y >= GROUND - 4.0:
			s.pos.y = GROUND - 4.0
			s.rest = true
			s.rot = 0.05


func _flash(p: Vector2, text: String, colour: Color) -> void:
	if not text.is_empty():
		_flashes.append({"pos": p, "text": text, "t": 0.0, "colour": colour})


# --- touch controls --------------------------------------------------------

func _buttons() -> Dictionary:
	var s := size
	var r := minf(s.y * 0.075, 48.0)
	return {
		"left": [Vector2(r * 1.4, s.y - r * 1.3), r],
		"right": [Vector2(r * 3.8, s.y - r * 1.3), r],
		"block": [Vector2(s.x - r * 4.0, s.y - r * 1.3), r],
		"strike": [Vector2(s.x - r * 1.5, s.y - r * 1.6), r * 1.15],
	}


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			var b := _button_at(event.position)
			if b == "strike":
				_try_strike()
			elif not b.is_empty():
				_touch[event.index] = b
		else:
			_touch.erase(event.index)
	elif event is InputEventScreenDrag and _touch.has(event.index):
		var b := _button_at(event.position)
		if b in ["left", "right", "block"]:
			_touch[event.index] = b


func _button_at(p: Vector2) -> String:
	var bs := _buttons()
	for name in bs:
		if p.distance_to(bs[name][0]) < bs[name][1] * 1.3:
			return name
	return ""


# --- drawing ---------------------------------------------------------------

func _draw() -> void:
	var sc := minf(size.x / DESIGN.x, size.y / DESIGN.y)
	var off := (size - DESIGN * sc) * 0.5
	var shake := Vector2.ZERO
	if _hurt > 0.0:
		shake = Vector2(sin(_t * 80.0), cos(_t * 61.0)) * 5.0 * _hurt
	# Sky fills the whole screen; the battlefield is scaled to fit.
	_draw_sky()
	draw_set_transform(off + shake, 0.0, Vector2(sc, sc))
	_draw_field()
	for s in _swords:
		_draw_dropped_sword(s)
	var drawn := _enemies.duplicate()
	drawn.sort_custom(func(a, b): return a.x < b.x)
	for e in drawn:
		_draw_enemy(e)
	_draw_saif()
	for fl in _flashes:
		var a: float = 1.0 - fl.t / 0.9
		draw_string(UI.body_bold, fl.pos + Vector2(-80, -fl.t * 40.0), fl.text, HORIZONTAL_ALIGNMENT_CENTER, 160, 26, Color(fl.colour, a))
	if _done and _success:
		var k := 1.0 - maxf(_end_left, 0.0) / END_TIME
		draw_arc(Vector2(_x, GROUND - 80), 30.0 + k * 300.0, 0.0, TAU, 64, Color(UI.GOLD, 1.0 - k), 4.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_hud()


func _draw_sky() -> void:
	var s := size
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)]),
			PackedColorArray([Color("#3d4f86"), Color("#3d4f86"), Color("#f0b46a"), Color("#f0b46a")]))
	var sun := Vector2(s.x * 0.72, s.y * 0.62)
	for i in 8:
		draw_circle(sun, s.y * (0.4 - i * 0.045), Color("#ffd79a", 0.08))
	draw_circle(sun, s.y * 0.06, Color("#fff0c8"))


func _draw_field() -> void:
	# Far dunes, the distant battle (dust and banners only), near ground.
	_dunes(470.0, Color("#c98d5c"), 0.004, 40.0)
	for d in _dust:
		var p := Vector2(d[0] + sin(_t * 0.4 + d[1]) * 12.0, 470.0 - d[2] * 0.4)
		draw_circle(p, d[2] * (0.8 + 0.1 * sin(_t + d[1])), Color("#e3b98a", 0.35))
	for i in 6:
		var bx := 640.0 + i * 105.0 + sin(_t * 0.6 + i) * 6.0
		var by := 440.0 - (i % 2) * 14.0
		draw_line(Vector2(bx, by), Vector2(bx, by - 46), Color("#4a3426"), 2.0)
		var flag := PackedVector2Array([Vector2(bx, by - 46), Vector2(bx + 22 + sin(_t * 3.0 + i) * 3, by - 40), Vector2(bx, by - 33)])
		draw_colored_polygon(flag, [UI.SANDSTONE, Color("#2c2c2c"), UI.MARBLE][i % 3])
	_dunes(530.0, Color("#b8784a"), 0.006, 30.0)
	draw_rect(Rect2(0, GROUND, DESIGN.x, DESIGN.y - GROUND), Color("#a7673e"))
	draw_rect(Rect2(0, GROUND - 6, DESIGN.x, 10), Color("#c08455"))
	# Firm, rain-darkened sand (8:11) with puddles catching the dawn.
	for i in 7:
		var px := 260.0 + i * 160.0
		draw_set_transform_matrix(_base_xf() * Transform2D(0.0, Vector2(1.0, 0.18), 0.0, Vector2(px, GROUND + 40 + (i % 3) * 18)))
		draw_circle(Vector2.ZERO, 60.0, Color("#f0c08a", 0.35))
	draw_set_transform_matrix(_base_xf())
	_draw_wells()


func _base_xf() -> Transform2D:
	var sc := minf(size.x / DESIGN.x, size.y / DESIGN.y)
	var off := (size - DESIGN * sc) * 0.5
	return Transform2D(0.0, Vector2(sc, sc), 0.0, off)


func _dunes(y: float, c: Color, freq: float, amp: float) -> void:
	var pts := PackedVector2Array([Vector2(0, DESIGN.y)])
	for x in range(0, int(DESIGN.x) + 40, 40):
		pts.append(Vector2(x, y - amp * (0.5 + 0.5 * sin(x * freq + y))))
	pts.append(Vector2(DESIGN.x, DESIGN.y))
	draw_colored_polygon(pts, c)


func _draw_wells() -> void:
	for i in 2:
		var c := Vector2(WELL_X - 70 + i * 100, GROUND - 6)
		draw_rect(Rect2(c + Vector2(-38, -40), Vector2(76, 40)), Color("#8a7660"))
		for k in 4:
			draw_line(c + Vector2(-38, -40 + k * 10), c + Vector2(38, -40 + k * 10), Color("#6e5c4a"), 1.5)
		draw_rect(Rect2(c + Vector2(-42, -46), Vector2(84, 8)), Color("#9c8770"))
		draw_line(c + Vector2(-30, -46), c + Vector2(-30, -100), Color("#5b4636"), 5.0)
		draw_line(c + Vector2(30, -46), c + Vector2(30, -100), Color("#5b4636"), 5.0)
		draw_line(c + Vector2(-34, -100), c + Vector2(34, -100), Color("#5b4636"), 5.0)
		draw_line(c + Vector2(0, -100), c + Vector2(0, -70 + sin(_t * 1.5 + i) * 4), Color("#3e2f24"), 1.5)
		draw_rect(Rect2(c + Vector2(-7, -72 + sin(_t * 1.5 + i) * 4), Vector2(14, 12)), Color("#6b4a2e"))


func _draw_saif() -> void:
	var swing := _strike if _strike >= 0.0 else -1.0
	var pose := {
		"walk": _walk, "moving": _moving, "guard": 1.0 if _blocking else 0.0, "swing": swing,
		"recoil": _hurt / 0.35, "sword": true, "shield": true, "bob": sin(_t * 2.2) * 2.0,
	}
	if _prisoner != null and absf(_prisoner.x - (WELL_X + 70.0)) <= 6.0 and _enemies.size() <= 1:
		pose.guard = 0.0
	_figure(Vector2(_x, GROUND), _facing, pose,
			{"robe": Color("#ece2cc"), "sash": UI.SANDSTONE, "wrap": Color("#f6f0e2"), "skin": Color("#a8765a")})
	if _blocking:
		draw_arc(Vector2(_x + 38 * _facing, GROUND - 105 * FIG), 44.0, -1.2 if _facing > 0 else PI - 1.2 + 0.0, (1.2 if _facing > 0 else PI + 1.2), 16,
				Color(UI.GOLD, 0.6 if _block_time <= PARRY_WINDOW else 0.25), 3.0, true)


func _draw_enemy(e: Dictionary) -> void:
	var pose := {"walk": e.walk, "moving": e.state in ["approach", "flee"] or (e.state == "prisoner" and e.timer == 0.0),
			"recoil": e.recoil, "sword": e.sword, "shield": false, "bob": sin(_t * 2.0 + e.x) * 1.5}
	match e.state:
		"windup":
			pose.swing = clampf(e.timer / e.windup, 0.0, 1.0) * 0.25
		"recover":
			pose.swing = minf(1.0, 0.45 + e.timer * 1.5) if e.timer < 0.4 else -1.0
		"flee":
			pose.flee = 1.0
		"plead":
			pose.kneel = 1.0
		"prisoner":
			pose.sit = 1.0 if e.timer > 0.0 else 0.0
	_figure(Vector2(e.x, GROUND), e.facing, pose, e.look)
	if e.state == "windup":
		# Telegraph: a glint above the raised sword.
		var g := Vector2(e.x - 26 * e.facing, GROUND - 175 * FIG)
		var a := clampf(e.timer / e.windup, 0.0, 1.0)
		draw_colored_polygon(UI.star_points(g, 6.0 + a * 6.0, 0.35, _t * 4.0), Color(1, 0.95, 0.8, a))
	if e.state in ["approach", "windup", "recover", "stagger"]:
		var w := 44.0
		var p := Vector2(e.x - w * 0.5, GROUND - 190 * FIG)
		draw_rect(Rect2(p, Vector2(w, 5)), Color(0, 0, 0, 0.35))
		draw_rect(Rect2(p, Vector2(w * float(e.resolve) / float(e.max), 5)), Color("#e8dcc4"))
	if e.state == "prisoner" and e.timer > 0.0:
		var cup := Vector2(e.x + 28, GROUND - 52 * FIG)
		draw_rect(Rect2(cup, Vector2(10, 12)), Color("#8a6440"))


func _figure(feet: Vector2, facing: float, pose: Dictionary, look: Dictionary) -> void:
	draw_set_transform_matrix(_base_xf() * Transform2D(0.0, Vector2(FIG, FIG), 0.0, feet))
	Puppet.draw(self, Vector2.ZERO, facing, pose, look)
	draw_set_transform_matrix(_base_xf())


func _draw_dropped_sword(s: Dictionary) -> void:
	var along := Vector2.from_angle(s.rot)
	var p: Vector2 = s.pos
	draw_line(p - along * 26.0, p + along * 26.0, Color("#cfd3d8"), 3.0, true)
	draw_line(p - along * 26.0, p - along * 34.0, Color("#3a2a1c"), 4.0, true)


func _draw_hud() -> void:
	var s := size
	# Courage meter (no health bar: courage under pressure is the resource).
	draw_string(UI.body_bold, Vector2(24, 34), ContentDB.t("COURAGE_METER"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UI.MARBLE)
	draw_rect(Rect2(24, 44, 200, 10), Color(0, 0, 0, 0.35))
	draw_rect(Rect2(24, 44, 200 * _courage, 10), UI.GOLD if _courage > 0.35 else Color("#ff7a5a"))
	var wave_text := ContentDB.t("WAVE_N") % [mini(_wave + 1, _waves.size()), _waves.size()]
	draw_string(UI.body_bold, Vector2(24, 80), wave_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(UI.MARBLE, 0.85))
	if _hurt > 0.0:
		for i in 5:
			var w := 8.0 + i * 12.0
			draw_rect(Rect2(Vector2.ZERO, s).grow(-w * 0.5), Color(0.7, 0.1, 0.05, _hurt * 0.25 * (1.0 - i / 5.0)), false, w)
	# Touch buttons.
	var bs := _buttons()
	for name in bs:
		var c: Vector2 = bs[name][0]
		var r: float = bs[name][1]
		var held: bool = _touch.values().has(name) or (name == "strike" and _strike >= 0.0) or (name == "block" and _blocking)
		draw_circle(c, r, Color(UI.NIGHT_DEEP, 0.55 if held else 0.35))
		draw_arc(c, r, 0.0, TAU, 40, Color(UI.GOLD, 0.9 if held else 0.55), 2.0, true)
		match name:
			"left", "right":
				var d := -1.0 if name == "left" else 1.0
				draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.35 * d, 0), c + Vector2(-r * 0.2 * d, -r * 0.35), c + Vector2(-r * 0.2 * d, r * 0.35)]), UI.MARBLE)
			"block":
				draw_circle(c, r * 0.45, Color("#6b4a2e"))
				draw_arc(c, r * 0.45, 0.0, TAU, 24, UI.MARBLE, 2.0, true)
				draw_circle(c, r * 0.1, UI.GOLD)
			"strike":
				draw_line(c + Vector2(-r * 0.4, r * 0.4), c + Vector2(r * 0.4, -r * 0.4), UI.MARBLE, 4.0, true)
				draw_line(c + Vector2(-r * 0.5, r * 0.15), c + Vector2(-r * 0.15, r * 0.5), UI.GOLD, 4.0, true)
	if _t < 5.0 and not hint_text.is_empty():
		var a := clampf(5.0 - _t, 0.0, 1.0)
		draw_string(UI.body_font, Vector2(0, 118), hint_text, HORIZONTAL_ALIGNMENT_CENTER, s.x, 15, Color(UI.MARBLE, a * 0.95))
