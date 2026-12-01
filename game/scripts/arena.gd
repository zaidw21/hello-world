extends Control
## Top-down arena for the mechanic, drawn in code until the final art arrives.
## Shadow is safe; torchlight and a watcher's sight raise suspicion, and the
## player is caught only when it fills. Modes:
##   stealth  reach the goal
##   herd     lead the flock over every footprint on the path
##   hide     keep still until the trackers leave (moving near one is heard)
## Geometry comes from the level JSON, in a 1280x720 design space.

signal finished(success: bool)

const DESIGN := Vector2(1280, 720)
const PLAYER_SPEED := 175.0
const SHADOW_SEEN_DISTANCE := 32.0
const HEARD_DISTANCE := 220.0
const SHEEP_FOLLOW := 46.0
const TRACK_ERASE_DISTANCE := 24.0
const SUSPICION_RISE := 1.5     # per second while seen (full in ~0.7 s)
const SUSPICION_FALL := 0.7
const END_TIME := 0.7

const C_ROOF := Color("#3a3046")
const C_ROOF_LINE := Color("#4a3d55")
const C_SHADOW := Color("#0f1528")
const C_FLAME := Color("#ff9d3a")
const C_WATCHER := Color("#7a3a2c")
const C_SHEEP := Color("#ece4d4")

var mode := "stealth"
var spec: Dictionary = {}
var hint_text := ""

var _player := Vector2.ZERO
var _facing := Vector2.RIGHT
var _pointer = null          # design-space Vector2 while held, else null
var _shadows: Array[Rect2] = []
var _torches: Array = []     # [{pos, r}]
var _watchers: Array = []    # [{path, idx, pos, dir, speed, range, fov, alert}]
var _goal := {}
var _flock: Array[Vector2] = []
var _tracks: Array = []      # [{pos, angle}]
var _tracks_total := 0
var _time_left := 0.0
var _suspicion := 0.0
var _t := 0.0
var _walk := 0.0
var _done := false
var _end_left := 0.0
var _success := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_player = _vec(spec.get("start", [100, 360]))
	for r in spec.get("shadows", []):
		_shadows.append(Rect2(r[0], r[1], r[2], r[3]))
	for t in spec.get("torches", []):
		_torches.append({"pos": Vector2(t[0], t[1]), "r": float(t[2])})
	for w in spec.get("watchers", []):
		var path: Array = []
		for p in w.get("path", []):
			path.append(_vec(p))
		_watchers.append({
			"path": path, "idx": 1 % path.size(), "pos": path[0],
			"dir": Vector2.RIGHT, "speed": float(w.get("speed", 60)),
			"range": float(w.get("range", 200)), "fov": deg_to_rad(float(w.get("fov_deg", 70))),
			"alert": 0.0,
		})
	if spec.has("goal"):
		var g: Array = spec.goal
		_goal = {"pos": Vector2(g[0], g[1]), "r": float(g[2])}
	for i in int(spec.get("flock", 0)):
		_flock.append(_player + Vector2(-20 - i * 10, (i % 3 - 1) * 14))
	var raw_tracks: Array = spec.get("tracks", [])
	for i in raw_tracks.size():
		var p := _vec(raw_tracks[i])
		var nxt := _vec(raw_tracks[mini(i + 1, raw_tracks.size() - 1)])
		var ang := (nxt - p).angle() if i < raw_tracks.size() - 1 else (p - _vec(raw_tracks[maxi(i - 1, 0)])).angle()
		_tracks.append({"pos": p, "angle": ang})
	_tracks_total = _tracks.size()
	_time_left = float(spec.get("duration", 0))


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if _done:
		_end_left -= delta
		if _end_left <= 0.0 and _end_left > -1000.0:
			_end_left = -INF
			finished.emit(_success)
		return

	var moved := _move_player(delta)
	_move_watchers(delta)
	_move_flock(delta)

	var seen := _is_seen()
	var heard := mode == "hide" and moved and _near_watcher(HEARD_DISTANCE)
	if seen or heard:
		_suspicion += (SUSPICION_RISE * (1.8 if heard else 1.0)) * delta
	else:
		_suspicion -= SUSPICION_FALL * delta
	_suspicion = clampf(_suspicion, 0.0, 1.0)
	if _suspicion >= 1.0:
		_finish(false)
		return

	match mode:
		"stealth":
			if not _goal.is_empty() and _player.distance_to(_goal.pos) < _goal.r:
				_finish(true)
		"herd":
			if _tracks.is_empty():
				_finish(true)
		"hide":
			_time_left -= delta
			if _time_left <= 0.0:
				_finish(true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_pointer = _to_design(event.position) if event.pressed else null
	elif event is InputEventScreenDrag:
		_pointer = _to_design(event.position)


func _move_player(delta: float) -> bool:
	var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if dir == Vector2.ZERO and _pointer != null and _player.distance_to(_pointer) > 6.0:
		dir = (_pointer - _player).normalized()
	if dir == Vector2.ZERO:
		return false
	_facing = dir
	_walk += delta * 10.0
	_player = (_player + dir * PLAYER_SPEED * delta).clamp(Vector2(10, 10), DESIGN - Vector2(10, 10))
	return true


func _move_watchers(delta: float) -> void:
	for w in _watchers:
		var path: Array = w.path
		if path.size() < 2:
			continue
		var target: Vector2 = path[w.idx]
		var to_target: Vector2 = target - w.pos
		if to_target.length() < 2.0:
			w.idx = (w.idx + 1) % path.size()
			continue
		w.dir = w.dir.slerp(to_target.normalized(), minf(1.0, delta * 4.0))
		w.pos += to_target.normalized() * minf(w.speed * delta, to_target.length())


func _move_flock(delta: float) -> void:
	var leader := _player
	for i in _flock.size():
		var gap := leader - _flock[i]
		if gap.length() > SHEEP_FOLLOW * 0.5:
			_flock[i] += gap.normalized() * minf(PLAYER_SPEED * 0.95 * delta, gap.length() - SHEEP_FOLLOW * 0.5)
		leader = _flock[i]
	for i in range(_tracks.size() - 1, -1, -1):
		for sheep in _flock:
			if sheep.distance_to(_tracks[i].pos) < TRACK_ERASE_DISTANCE:
				_tracks.remove_at(i)
				break


func _in_shadow(p: Vector2) -> bool:
	for r in _shadows:
		if r.has_point(p):
			return true
	return false


func _is_seen() -> bool:
	var hidden := _in_shadow(_player)
	var seen := false
	if not hidden:
		for t in _torches:
			if _player.distance_to(t.pos) < t.r:
				seen = true
	for w in _watchers:
		var d: Vector2 = _player - w.pos
		var sees: bool = not (hidden and d.length() > SHADOW_SEEN_DISTANCE) \
				and d.length() < w.range and absf(w.dir.angle_to(d)) < w.fov * 0.5
		w.alert = clampf(w.alert + (2.0 if sees else -1.0) * get_process_delta_time(), 0.0, 1.0)
		seen = seen or sees
	return seen


func _near_watcher(distance: float) -> bool:
	for w in _watchers:
		if _player.distance_to(w.pos) < distance:
			return true
	return false


func _finish(success: bool) -> void:
	if _done:
		return
	_done = true
	_success = success
	_end_left = END_TIME
	if not success:
		_suspicion = 1.0


# --- drawing ---------------------------------------------------------------

func _draw() -> void:
	var sc := _scale()
	var shake := Vector2.ZERO
	if _done and not _success:
		shake = Vector2(sin(_t * 70.0), cos(_t * 53.0)) * 6.0 * maxf(_end_left, 0.0)
	draw_set_transform(_offset() + shake, 0.0, Vector2(sc, sc))

	_draw_ground()
	for t in _torches:
		_draw_torch_light(t)
	for r in _shadows:
		_draw_shadow(r)
	if mode == "hide":
		for r in _shadows:
			_draw_cave(r)
	for tr in _tracks:
		_draw_footprints(tr.pos, tr.angle)
	if not _goal.is_empty():
		_draw_goal()
	for w in _watchers:
		_draw_cone(w)
	for t in _torches:
		_draw_flame(t.pos)
	for i in _flock.size():
		_draw_sheep(_flock[i], i)
	for w in _watchers:
		_draw_watcher(w)
	if _pointer != null and not _done:
		draw_arc(_pointer, 16.0 + sin(_t * 6.0) * 2.0, 0.0, TAU, 32, Color(UI.MARBLE, 0.45), 2.0, true)
	_draw_saif()
	_draw_success_burst()

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_hud()


func _draw_ground() -> void:
	draw_rect(Rect2(Vector2.ZERO, DESIGN), C_ROOF)
	for x in range(0, int(DESIGN.x), 64):
		draw_line(Vector2(x, 0), Vector2(x, DESIGN.y), C_ROOF_LINE, 1.0)
	for y in range(0, int(DESIGN.y), 64):
		draw_line(Vector2(0, y), Vector2(DESIGN.x, y), C_ROOF_LINE, 1.0)
	draw_rect(Rect2(Vector2.ZERO, DESIGN), Color(UI.SANDSTONE, 0.5), false, 6.0)


func _draw_shadow(r: Rect2) -> void:
	for i in 3:
		draw_rect(r.grow(10 - i * 4), Color(C_SHADOW, 0.18), true)
	draw_rect(r, Color(C_SHADOW, 0.9 if r.get_area() < 200000.0 else 0.55))
	draw_rect(r, Color(UI.LAPIS, 0.35), false, 1.5)


## The cave of Thawr: rocks around the hiding place, and warm gold light within
## (presence shown only as light, never a figure).
func _draw_cave(r: Rect2) -> void:
	var c := r.get_center() + Vector2(0, r.size.y * 0.2)
	for i in 6:
		draw_circle(c, r.size.x * (0.55 - i * 0.07), Color(UI.GOLD, 0.06 + 0.01 * sin(_t * 1.5)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var outer := r.grow(26)
	var n := 22
	for i in n:
		var k := float(i) / n
		var p: Vector2
		if k < 0.25:
			continue  # the cave mouth opens upward, toward the trackers
		elif k < 0.5:
			p = Vector2(outer.end.x, outer.position.y).lerp(outer.end, (k - 0.25) * 4.0)
		elif k < 0.75:
			p = outer.end.lerp(Vector2(outer.position.x, outer.end.y), (k - 0.5) * 4.0)
		else:
			p = Vector2(outer.position.x, outer.end.y).lerp(outer.position, (k - 0.75) * 4.0)
		var rad := rng.randf_range(12.0, 20.0)
		draw_circle(p + Vector2(3, 4), rad, Color(0, 0, 0, 0.35))
		draw_circle(p, rad, Color("#5a4a44"))
		draw_circle(p + Vector2(-rad * 0.3, -rad * 0.3), rad * 0.45, Color("#6e5c54"))


func _draw_torch_light(t: Dictionary) -> void:
	var flick := 1.0 + 0.04 * sin(_t * 13.0 + t.pos.x) + 0.03 * sin(_t * 7.0 + t.pos.y)
	for i in 6:
		var k := 1.0 - i / 6.0
		draw_circle(t.pos, t.r * flick * k, Color(UI.GOLD, 0.07))
	draw_arc(t.pos, t.r * flick, 0.0, TAU, 48, Color(UI.GOLD, 0.35), 1.5, true)


func _draw_flame(p: Vector2) -> void:
	var h := 12.0 + sin(_t * 17.0 + p.x) * 2.0
	draw_rect(Rect2(p + Vector2(-2, 0), Vector2(4, 12)), Color("#5b4636"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(-6, 0), p + Vector2(0, -h), p + Vector2(6, 0)]), C_FLAME)
	draw_circle(p + Vector2(0, -3), 3.5, Color("#ffe2a0"))


func _draw_cone(w: Dictionary) -> void:
	var pts := PackedVector2Array([w.pos])
	var cols := PackedColorArray([Color(UI.SANDSTONE, 0.38 + 0.3 * w.alert)])
	for k in 13:
		var a: float = w.dir.angle() - w.fov * 0.5 + w.fov * k / 12.0
		pts.append(w.pos + Vector2.from_angle(a) * w.range)
		cols.append(Color(UI.SANDSTONE, 0.03))
	draw_polygon(pts, cols)


func _draw_watcher(w: Dictionary) -> void:
	var p: Vector2 = w.pos
	draw_circle(p + Vector2(2, 3), 13.0, Color(0, 0, 0, 0.35))
	draw_circle(p, 12.0, C_WATCHER)
	draw_circle(p + w.dir * 4.0, 6.5, Color("#c9a38a"))
	var lamp: Vector2 = p + w.dir.rotated(0.9) * 14.0
	draw_circle(lamp, 3.5, C_FLAME)
	if w.alert > 0.05:
		var bob := sin(_t * 10.0) * 2.0
		var c := Color(UI.GOLD, w.alert) if w.alert < 0.7 else Color("#ff5a3c", w.alert)
		draw_string(UI.body_bold, p + Vector2(-5, -22 + bob), "!", HORIZONTAL_ALIGNMENT_CENTER, -1, 30, c)


func _draw_saif() -> void:
	var p := _player
	var hidden := _in_shadow(p)
	var bob := sin(_walk) * 1.5
	draw_circle(p + Vector2(2, 3), 12.0, Color(0, 0, 0, 0.35))
	if hidden:
		draw_arc(p, 18.0, 0.0, TAU, 32, Color(UI.GOLD, 0.35 + 0.15 * sin(_t * 3.0)), 1.5, true)
	var body := Color(UI.MARBLE, 0.75 if hidden else 1.0)
	draw_circle(p + Vector2(0, bob), 11.0, Color("#c8b89c") if hidden else Color("#e4d6bb"))
	draw_circle(p + _facing * 3.5 + Vector2(0, bob), 7.0, body)
	draw_arc(p + Vector2(0, bob), 11.0, _facing.angle() + 1.8, _facing.angle() + 4.5, 12, UI.SANDSTONE, 3.0, true)


func _draw_sheep(p: Vector2, i: int) -> void:
	var bob := sin(_t * 8.0 + i) * 1.2
	draw_circle(p + Vector2(2, 3), 9.0, Color(0, 0, 0, 0.3))
	for o in [Vector2(-4, -2), Vector2(4, -2), Vector2(0, 3), Vector2(-3, 4), Vector2(3, 4)]:
		draw_circle(p + o + Vector2(0, bob), 5.5, C_SHEEP)
	var head_dir := (_player - p).normalized() if _player.distance_to(p) > 1.0 else Vector2.RIGHT
	draw_circle(p + head_dir * 9.0 + Vector2(0, bob), 4.0, Color("#3c332c"))


func _draw_footprints(p: Vector2, ang: float) -> void:
	for side in [-1, 1]:
		var off: Vector2 = Vector2.from_angle(ang + PI / 2.0) * 5.0 * side + Vector2.from_angle(ang) * 4.0 * side
		draw_set_transform(_offset() + (p + off) * _scale(), ang, Vector2(_scale(), _scale()) * Vector2(1.0, 0.55))
		draw_circle(Vector2.ZERO, 5.0, Color(UI.MARBLE, 0.55))
	draw_set_transform(_offset(), 0.0, Vector2(_scale(), _scale()))


func _draw_goal() -> void:
	var pulse := 1.0 + 0.08 * sin(_t * 3.0)
	draw_circle(_goal.pos, _goal.r * pulse, Color(UI.GOLD, 0.12))
	draw_arc(_goal.pos, _goal.r * pulse, 0.0, TAU, 48, UI.GOLD, 3.0, true)
	var star := UI.star_points(_goal.pos, _goal.r * 0.45, 0.6, _t * 0.5)
	draw_colored_polygon(star, Color(UI.GOLD, 0.6))


func _draw_success_burst() -> void:
	if not (_done and _success):
		return
	var k := 1.0 - maxf(_end_left, 0.0) / END_TIME
	draw_arc(_player, 20.0 + k * 220.0, 0.0, TAU, 64, Color(UI.GOLD, 1.0 - k), 4.0, true)
	draw_colored_polygon(UI.star_points(_player, 18.0 + k * 20.0, 0.6, k * 2.0), Color(UI.GOLD_SOFT, 1.0 - k))


func _draw_hud() -> void:
	var s := size
	# Suspicion: a red vignette that closes in, and an eye meter top-left.
	if _suspicion > 0.01:
		var a := _suspicion * 0.55
		for i in 6:
			var w := 6.0 + i * 10.0
			draw_rect(Rect2(Vector2.ZERO, s).grow(-w * 0.5), Color(0.75, 0.12, 0.08, a * (1.0 - i / 6.0) * 0.5), false, w)
	var eye := Vector2(40, 40)
	draw_arc(eye, 18.0, 0.0, TAU, 32, Color(UI.MARBLE, 0.3), 3.0, true)
	if _suspicion > 0.0:
		draw_arc(eye, 18.0, -PI / 2.0, -PI / 2.0 + TAU * _suspicion, 32, Color("#ff6a4a") if _suspicion > 0.6 else UI.GOLD, 4.0, true)
	draw_circle(eye, 6.0, Color(UI.MARBLE, 0.4 + _suspicion * 0.6))

	var info := ""
	match mode:
		"herd":
			info = ContentDB.t("TRACKS_LEFT") % _tracks.size()
			var k := 1.0 - float(_tracks.size()) / maxf(_tracks_total, 1)
			draw_rect(Rect2(70, 36, 160, 8), Color(UI.MARBLE, 0.2))
			draw_rect(Rect2(70, 36, 160 * k, 8), UI.GOLD)
		"hide":
			var total := maxf(float(spec.get("duration", 1)), 0.001)
			var k := clampf(_time_left / total, 0.0, 1.0)
			info = ContentDB.t("KEEP_STILL") % int(ceil(_time_left))
			draw_rect(Rect2(70, 36, 160, 8), Color(UI.MARBLE, 0.2))
			draw_rect(Rect2(70, 36, 160 * k, 8), UI.GOLD)
	if not info.is_empty():
		draw_string(UI.body_bold, Vector2(70, 30), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UI.MARBLE)
	if _t < 3.5 and not hint_text.is_empty() and mode != "hide":
		var a := clampf(3.5 - _t, 0.0, 1.0)
		draw_string(UI.body_font, Vector2(0, s.y - 22), hint_text, HORIZONTAL_ALIGNMENT_CENTER, s.x, 18, Color(UI.MARBLE, a * 0.9))


func _scale() -> float:
	return minf(size.x / DESIGN.x, size.y / DESIGN.y)


func _offset() -> Vector2:
	return (size - DESIGN * _scale()) * 0.5


func _to_design(p: Vector2) -> Vector2:
	return (p - _offset()) / _scale()


func _vec(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))
