extends Control
## Procedural scene backdrops, standing in for the illustrator's parallax plates.
##   night       Mecca rooftops under a full moon (the Hijrah night)
##   revelation  deep night, a slowly turning gold star pattern, rising motes
##   dusk        Lucknow old-city rooftops at dusk, with kites (Today scenes)
## Pre-Islamic Mecca is drawn as flat-roofed mud-brick houses: no domes or minarets.

var kind := "night"

var _t := 0.0
var _stars: Array = []     # [Vector2 (0..1), phase, size]
var _layers: Array = []    # [[Rect2 in 0..1 space], colour, drift]
var _motes: Array = []     # [Vector2 (0..1), speed, size]
var _kites: Array = []     # [Vector2 (0..1), phase, colour]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	for i in 90:
		_stars.append([Vector2(rng.randf(), rng.randf() * 0.6), rng.randf() * TAU, rng.randf_range(0.6, 1.8)])
	var colours := _layer_colours()
	for li in colours.size():
		var rects: Array = []
		var x := -0.05
		var base := 0.62 + li * 0.1
		while x < 1.1:
			var w := rng.randf_range(0.05, 0.13)
			var h := rng.randf_range(0.05, 0.16) * (1.0 - li * 0.2)
			rects.append(Rect2(x, base - h, w, 1.0))
			x += w + rng.randf_range(-0.01, 0.02)
		_layers.append([rects, colours[li], 0.004 * (li + 1)])
	for i in 40:
		_motes.append([Vector2(rng.randf(), rng.randf()), rng.randf_range(0.02, 0.06), rng.randf_range(1.0, 3.0)])
	for i in 4:
		_kites.append([Vector2(rng.randf_range(0.1, 0.9), rng.randf_range(0.12, 0.4)), rng.randf() * TAU,
				[UI.SANDSTONE, UI.EMERALD, UI.GOLD, UI.LAPIS][i]])


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _layer_colours() -> Array:
	match kind:
		"dusk":
			return [Color("#7d4a5a"), Color("#4f3350"), Color("#2c2038")]
		"dawn", "rain", "camp":
			return []
		"revelation":
			return []
		_:
			return [Color("#28365c"), Color("#1d2846"), Color("#141c33")]


func _draw() -> void:
	var s := size
	match kind:
		"dawn":
			_gradient(Color("#3d4f86"), Color("#f0b46a"), s)
			_glow(s * Vector2(0.7, 0.66), s.y * 0.45, Color("#ffd79a"), 0.3)
			draw_circle(s * Vector2(0.7, 0.66), s.y * 0.06, Color("#fff0c8"))
			_dune_band(s, 0.7, Color("#c98d5c"), 0.008)
			for i in 5:
				var bx := s.x * (0.12 + i * 0.07) + sin(_t * 0.5 + i) * 3.0
				var by := s.y * 0.72
				draw_line(Vector2(bx, by), Vector2(bx, by - 34), Color("#4a3426"), 2.0)
				draw_colored_polygon(PackedVector2Array([Vector2(bx, by - 34), Vector2(bx + 16 + sin(_t * 3.0 + i) * 2, by - 30), Vector2(bx, by - 24)]),
						[UI.MARBLE, UI.EMERALD, UI.MARBLE, Color("#2c2c2c"), UI.MARBLE][i])
			_dune_band(s, 0.8, Color("#b8784a"), 0.012)
			return
		"camp":
			_gradient(Color("#1b2140"), Color("#8a4f45"), s)
			for st in _stars:
				var a: float = 0.3 + 0.3 * sin(_t * 1.3 + st[1])
				draw_circle(st[0] * s * Vector2(1.0, 0.7), st[2], Color(UI.MARBLE, a))
			_dune_band(s, 0.72, Color("#3a2a3a"), 0.009)
			_dune_band(s, 0.84, Color("#24192a"), 0.014)
			for i in 4:
				var p := Vector2(s.x * (0.18 + i * 0.22), s.y * (0.86 + (i % 2) * 0.04))
				_glow(p, 60.0, Color("#ff9d3a"), 0.5 + 0.1 * sin(_t * 9.0 + i))
				draw_colored_polygon(PackedVector2Array([p + Vector2(-7, 0), p + Vector2(0, -16 - sin(_t * 13.0 + i) * 3), p + Vector2(7, 0)]), Color("#ffb347"))
			return
		"rain":
			_gradient(Color("#0d1324"), Color("#26304f"), s)
			_dune_band(s, 0.78, Color("#1a2238"), 0.01)
			for i in 160:
				var x := fposmod(i * 73.3 + _t * 140.0, s.x + 60.0) - 30.0
				var y := fposmod(i * 131.7 + _t * 620.0, s.y)
				draw_line(Vector2(x, y), Vector2(x - 6, y + 18), Color(0.75, 0.82, 1.0, 0.28), 1.2)
			return
		"dusk":
			_gradient(Color("#3c4f8a"), Color("#e89a63"), s)
			_sun(s)
			for k in _kites:
				_kite(k, s)
		"revelation":
			_gradient(UI.NIGHT_DEEP, Color("#0b1022"), s)
			_glow(s * Vector2(0.5, 0.42), s.y * 0.55, UI.GOLD, 0.16)
			var rot := _t * 0.05
			for i in 3:
				var r := s.y * (0.22 + i * 0.12)
				var pts := UI.star_points(s * Vector2(0.5, 0.42), r, 0.74, rot * (1 if i % 2 == 0 else -1))
				pts.append(pts[0])
				draw_polyline(pts, Color(UI.GOLD, 0.22 - i * 0.05), 1.5, true)
			for m in _motes:
				var p: Vector2 = m[0]
				var y := fposmod(p.y - _t * m[1], 1.0)
				var a := sin(y * PI) * 0.7
				draw_circle(Vector2(p.x * s.x, y * s.y), m[2], Color(UI.GOLD_SOFT, a))
			return
		_:
			_gradient(UI.NIGHT_DEEP, Color("#2a3a66"), s)
			for st in _stars:
				var a: float = 0.45 + 0.4 * sin(_t * 1.3 + st[1])
				draw_circle(st[0] * s, st[2], Color(UI.MARBLE, a))
			_moon(s)

	for li in _layers.size():
		var layer: Array = _layers[li]
		var drift: float = sin(_t * 0.15) * layer[2] * s.x
		for r in layer[0]:
			var rect := Rect2(r.position * s + Vector2(drift, 0), r.size * s)
			draw_rect(rect, layer[1])
			# Parapet notches and a lit window here and there.
			draw_rect(Rect2(rect.position - Vector2(2, 4), Vector2(rect.size.x + 4, 4)), layer[1])
			if li == _layers.size() - 1 and int(r.position.x * 100) % 3 == 0:
				var win := Rect2(rect.position + Vector2(rect.size.x * 0.4, 14), Vector2(6, 9))
				var lit := UI.GOLD if kind != "dusk" else Color("#ffd28a")
				draw_rect(win, Color(lit, 0.55 + 0.1 * sin(_t * 2.0 + r.position.x * 40)))


func _gradient(top: Color, bottom: Color, s: Vector2) -> void:
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)]),
			PackedColorArray([top, top, bottom, bottom]))


func _dune_band(s: Vector2, top: float, c: Color, freq: float) -> void:
	var pts := PackedVector2Array([Vector2(0, s.y)])
	for x in range(0, int(s.x) + 30, 30):
		pts.append(Vector2(x, s.y * top - 26.0 * (0.5 + 0.5 * sin(x * freq + top * 10.0))))
	pts.append(Vector2(s.x, s.y))
	draw_colored_polygon(pts, c)


func _glow(c: Vector2, r: float, colour: Color, strength: float) -> void:
	for i in 8:
		var k := 1.0 - i / 8.0
		draw_circle(c, r * k, Color(colour, strength * (1.0 - k) * 0.5 + 0.01))


func _moon(s: Vector2) -> void:
	var c := Vector2(s.x * 0.8, s.y * 0.2)
	_glow(c, s.y * 0.22, UI.MARBLE, 0.18)
	draw_circle(c, s.y * 0.06, Color("#f1ead8"))
	draw_circle(c + Vector2(-s.y * 0.015, s.y * 0.01), s.y * 0.012, Color("#dcd2bc"))
	draw_circle(c + Vector2(s.y * 0.02, -s.y * 0.018), s.y * 0.008, Color("#dcd2bc"))


func _sun(s: Vector2) -> void:
	var c := Vector2(s.x * 0.25, s.y * 0.62)
	_glow(c, s.y * 0.35, Color("#ffcf8a"), 0.35)
	draw_circle(c, s.y * 0.07, Color("#ffd9a0"))


func _kite(k: Array, s: Vector2) -> void:
	var p: Vector2 = k[0] * s + Vector2(sin(_t * 0.8 + k[1]) * 10, cos(_t * 1.1 + k[1]) * 6)
	var w := 11.0
	var pts := PackedVector2Array([p + Vector2(0, -w), p + Vector2(w, 0), p + Vector2(0, w * 1.2), p + Vector2(-w, 0)])
	draw_colored_polygon(pts, k[2])
	draw_line(p + Vector2(0, w * 1.2), p + Vector2(-30, s.y * 0.5), Color(UI.MARBLE, 0.25), 1.0)
