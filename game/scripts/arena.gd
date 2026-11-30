extends Control
## Top-down arena drawn without final art, so the mechanic can be playtested first.
## Shadow is safe; torchlight and a watcher's line of sight are danger.
## Modes:
##   stealth  reach the goal
##   herd     lead the flock over every track on the path
##   hide     keep still until the trackers leave (moving near one is heard)
## Geometry comes from the level JSON, in a 1280x720 design space.

signal finished(success: bool)

const DESIGN := Vector2(1280, 720)
const PLAYER_SPEED := 170.0
const PLAYER_RADIUS := 12.0
const SHADOW_SEEN_DISTANCE := 32.0
const HEARD_DISTANCE := 220.0
const SHEEP_FOLLOW := 46.0
const TRACK_ERASE_DISTANCE := 22.0

const C_GROUND := Color("#2a3558")
const C_SHADOW := Color("#121a30")
const C_TORCH := Color("#c9a227")
const C_WATCHER := Color("#b5523b")
const C_PLAYER := Color("#f4efe6")
const C_GOAL := Color("#c9a227")
const C_SHEEP := Color("#e8e1d4")

var mode := "stealth"
var spec: Dictionary = {}

var _player := Vector2.ZERO
var _pointer = null          # design-space Vector2 while held, else null
var _shadows: Array[Rect2] = []
var _torches: Array = []     # [{pos, r}]
var _watchers: Array = []    # [{path, idx, pos, dir, speed, range, fov}]
var _goal := {}
var _flock: Array[Vector2] = []
var _tracks: Array[Vector2] = []
var _time_left := 0.0
var _done := false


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
		})
	if spec.has("goal"):
		var g: Array = spec.goal
		_goal = {"pos": Vector2(g[0], g[1]), "r": float(g[2])}
	for i in int(spec.get("flock", 0)):
		_flock.append(_player + Vector2(-20 - i * 10, (i % 3 - 1) * 14))
	for p in spec.get("tracks", []):
		_tracks.append(_vec(p))
	_time_left = float(spec.get("duration", 0))


func _process(delta: float) -> void:
	if _done:
		return
	var moved := _move_player(delta)
	_move_watchers(delta)
	_move_flock(delta)
	queue_redraw()

	if _is_seen() or (mode == "hide" and moved and _near_watcher(HEARD_DISTANCE)):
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
	if dir == Vector2.ZERO and _pointer != null and _player.distance_to(_pointer) > 4.0:
		dir = (_pointer - _player).normalized()
	if dir == Vector2.ZERO:
		return false
	_player = (_player + dir * PLAYER_SPEED * delta).clamp(Vector2.ZERO, DESIGN)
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
		w.dir = to_target.normalized()
		w.pos += w.dir * minf(w.speed * delta, to_target.length())


func _move_flock(delta: float) -> void:
	var leader := _player
	for i in _flock.size():
		var gap := leader - _flock[i]
		if gap.length() > SHEEP_FOLLOW * 0.5:
			_flock[i] += gap.normalized() * minf(PLAYER_SPEED * 0.95 * delta, gap.length() - SHEEP_FOLLOW * 0.5)
		leader = _flock[i]
	for i in range(_tracks.size() - 1, -1, -1):
		for sheep in _flock:
			if sheep.distance_to(_tracks[i]) < TRACK_ERASE_DISTANCE:
				_tracks.remove_at(i)
				break


func _in_shadow(p: Vector2) -> bool:
	for r in _shadows:
		if r.has_point(p):
			return true
	return false


func _is_seen() -> bool:
	var hidden := _in_shadow(_player)
	if not hidden:
		for t in _torches:
			if _player.distance_to(t.pos) < t.r:
				return true
	for w in _watchers:
		var d: Vector2 = _player - w.pos
		if hidden and d.length() > SHADOW_SEEN_DISTANCE:
			continue
		if d.length() < w.range and absf(w.dir.angle_to(d)) < w.fov * 0.5:
			return true
	return false


func _near_watcher(distance: float) -> bool:
	for w in _watchers:
		if _player.distance_to(w.pos) < distance:
			return true
	return false


func _finish(success: bool) -> void:
	_done = true
	finished.emit(success)


func _draw() -> void:
	var s := _scale()
	draw_set_transform(_offset(), 0.0, Vector2(s, s))
	draw_rect(Rect2(Vector2.ZERO, DESIGN), C_GROUND)
	for t in _torches:
		draw_circle(t.pos, t.r, Color(C_TORCH, 0.18))
		draw_circle(t.pos, 6.0, C_TORCH)
	for r in _shadows:
		draw_rect(r, C_SHADOW)
	for p in _tracks:
		draw_circle(p, 4.0, Color(C_PLAYER, 0.5))
	if not _goal.is_empty():
		draw_arc(_goal.pos, _goal.r, 0.0, TAU, 48, C_GOAL, 3.0)
	for w in _watchers:
		var cone := PackedVector2Array([w.pos])
		for k in 9:
			var a: float = w.dir.angle() - w.fov * 0.5 + w.fov * k / 8.0
			cone.append(w.pos + Vector2.from_angle(a) * w.range)
		draw_colored_polygon(cone, Color(C_WATCHER, 0.22))
		draw_circle(w.pos, 10.0, C_WATCHER)
	for sheep in _flock:
		draw_circle(sheep, 8.0, C_SHEEP)
	draw_circle(_player, PLAYER_RADIUS, C_PLAYER)
	if mode == "hide":
		var total := maxf(float(spec.get("duration", 1)), 0.001)
		draw_rect(Rect2(40, DESIGN.y - 30, (DESIGN.x - 80) * clampf(_time_left / total, 0.0, 1.0), 8), C_TORCH)


func _scale() -> float:
	return minf(size.x / DESIGN.x, size.y / DESIGN.y)


func _offset() -> Vector2:
	return (size - DESIGN * _scale()) * 0.5


func _to_design(p: Vector2) -> Vector2:
	return (p - _offset()) / _scale()


func _vec(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))
