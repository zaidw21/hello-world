extends Control
## The Hijaz in a manuscript-map style: Red Sea, mountain hatching, the route,
## places, and a marker per v1 level. Positions come from each level's
## lon/lat, so new levels place themselves.

signal selected(slot: Dictionary)

const LON := Vector2(36.6, 41.6)   # west, east
const LAT := Vector2(25.4, 20.6)   # north, south
const COAST := [[37.0, 25.4], [37.6, 24.6], [38.1, 24.0], [38.6, 23.2], [39.0, 22.4],
		[39.1, 21.6], [39.3, 21.0], [39.9, 20.6]]
const PLACES := {"PLACE_MEDINA": [39.61, 24.47], "PLACE_BADR": [38.78, 23.73],
		"PLACE_MECCA": [39.83, 21.42]}
const ROUTE := [[39.83, 21.42], [39.85, 21.33], [39.5, 21.9], [39.1, 22.8], [39.0, 23.6], [39.3, 24.2], [39.61, 24.47]]

var slots: Array = []
var current := ""
var _t := 0.0
var _hatch: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 46:
		_hatch.append(Vector2(rng.randf_range(39.6, 41.3), rng.randf_range(21.0, 25.0)))


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func to_px(lon: float, lat: float) -> Vector2:
	var r := _map_rect()
	return r.position + Vector2(inverse_lerp(LON.x, LON.y, lon), inverse_lerp(LAT.x, LAT.y, lat)) * r.size


func _map_rect() -> Rect2:
	return Rect2(Vector2(10, 10), size - Vector2(20, 20))


func _slot_pos(slot: Dictionary) -> Vector2:
	var m: Dictionary = slot.get("map", {})
	return to_px(float(m.get("lon", 39.8)), float(m.get("lat", 21.4)))


func _gui_input(event: InputEvent) -> void:
	var tapped: bool = (event is InputEventScreenTouch and event.pressed) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if not tapped:
		return
	for slot in slots:
		if _slot_pos(slot).distance_to(event.position) < 34.0:
			current = slot.get("id", "")
			selected.emit(slot)
			accept_event()
			return


func _draw() -> void:
	var r := _map_rect()
	# Parchment and sea.
	draw_rect(r, UI.MARBLE_DIM)
	var sea := PackedVector2Array([r.position])
	for c in COAST:
		sea.append(to_px(c[0], c[1]))
	sea.append(Vector2(r.position.x, r.end.y))
	draw_colored_polygon(sea, Color("#a9bddf"))
	for i in 5:
		var y := r.position.y + r.size.y * (0.15 + i * 0.17)
		var x := r.position.x + 24 + (i % 2) * 30
		draw_arc(Vector2(x, y), 10.0, PI * 1.1, PI * 1.9, 8, Color(UI.LAPIS, 0.35), 1.5, true)
		draw_arc(Vector2(x + 22, y), 10.0, PI * 1.1, PI * 1.9, 8, Color(UI.LAPIS, 0.35), 1.5, true)
	var coast := PackedVector2Array()
	for c in COAST:
		coast.append(to_px(c[0], c[1]))
	draw_polyline(coast, Color(UI.SANDSTONE, 0.7), 2.0, true)
	draw_string(UI.display_font, to_px(37.15, 23.0), ContentDB.t("MAP_RED_SEA"), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(UI.LAPIS, 0.6))

	# Hijaz mountains as manuscript hatching.
	for h in _hatch:
		var p := to_px(h.x, h.y)
		draw_polyline(PackedVector2Array([p + Vector2(-7, 4), p + Vector2(0, -6), p + Vector2(7, 4)]), Color(UI.SANDSTONE, 0.35), 1.5, true)

	# The Hijrah route, Mecca to Medina, drawn as a dotted gold path.
	var route := PackedVector2Array()
	for p in ROUTE:
		route.append(to_px(p[0], p[1]))
	for i in route.size() - 1:
		var a := route[i]
		var b := route[i + 1]
		var n := int(a.distance_to(b) / 9.0)
		for k in n:
			if k % 2 == 0:
				draw_line(a.lerp(b, float(k) / n), a.lerp(b, float(k + 1) / n), Color(UI.GOLD, 0.8), 2.0, true)

	for key in PLACES:
		var pl: Array = PLACES[key]
		var p := to_px(pl[0], pl[1])
		draw_circle(p, 3.0, UI.INK)
		draw_string(UI.display_font, p + Vector2(10, -6), ContentDB.t(key), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UI.INK)

	# Level markers.
	for slot in slots:
		var p := _slot_pos(slot)
		var playable: bool = not slot.get("upcoming", false) and GameState.is_unlocked(slot.get("id", ""))
		var done: bool = GameState.completed.has(slot.get("id", ""))
		var is_current: bool = slot.get("id", "") == current
		if is_current:
			draw_arc(p, 30.0 + sin(_t * 3.0) * 2.0, 0.0, TAU, 40, Color(UI.GOLD, 0.6), 2.0, true)
		var pts := UI.star_points(p, 22.0, 0.72, _t * 0.2 if is_current else 0.0)
		var fill := UI.GOLD if done else (UI.NIGHT if playable else Color(UI.INK, 0.25))
		draw_colored_polygon(pts, fill)
		pts.append(pts[0])
		draw_polyline(pts, UI.GOLD, 2.0, true)
		var num := str(slot.get("number", ""))
		draw_string(UI.body_bold, p + Vector2(-20, 6), num, HORIZONTAL_ALIGNMENT_CENTER, 40, 16,
				UI.NIGHT_DEEP if done or not playable else UI.MARBLE)

	# Frame: double gold rule with star corners.
	draw_rect(r, UI.GOLD, false, 2.0)
	draw_rect(r.grow(-6), Color(UI.GOLD, 0.45), false, 1.0)
	for corner in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		draw_colored_polygon(UI.star_points(corner, 9.0, 0.55), UI.GOLD)
