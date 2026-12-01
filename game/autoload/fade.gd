extends CanvasLayer
## Scene transitions through a jaali (lattice screen): diamonds grow until they
## close the view, then shrink away. Input is blocked while covered.

const CELL := 46.0

var _amount := 0.0
var _view: Control


func _ready() -> void:
	layer = 100
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_jaali)
	add_child(_view)


func cover(duration := 0.4) -> void:
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	await _tween_to(1.0, duration)


func reveal(duration := 0.45) -> void:
	await _tween_to(0.0, duration)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Cover, run the swap, reveal.
func swap(between: Callable) -> void:
	await cover()
	await between.call()
	await reveal()


func _tween_to(value: float, duration: float) -> void:
	var tw := create_tween()
	tw.tween_method(_set_amount, _amount, value, duration).set_trans(Tween.TRANS_SINE)
	await tw.finished


func _set_amount(v: float) -> void:
	_amount = v
	_view.queue_redraw()


func _draw_jaali() -> void:
	if _amount <= 0.001:
		return
	var size := _view.size
	if _amount >= 0.999:
		_view.draw_rect(Rect2(Vector2.ZERO, size), UI.NIGHT_DEEP)
		return
	var half := CELL * 0.72 * _amount
	if half < 1.5:
		return
	var cols := int(size.x / CELL) + 2
	var rows := int(size.y / CELL) + 2
	for y in rows:
		for x in cols:
			var c := Vector2(x * CELL + (CELL * 0.5 if y % 2 else 0.0), y * CELL)
			var pts := PackedVector2Array([c + Vector2(0, -half), c + Vector2(half, 0), c + Vector2(0, half), c + Vector2(-half, 0)])
			_view.draw_colored_polygon(pts, UI.NIGHT_DEEP)
			if _amount < 0.85:
				pts.append(pts[0])
				_view.draw_polyline(pts, Color(UI.GOLD, 0.5 * (1.0 - _amount)), 1.0)
