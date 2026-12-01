extends SceneTree
## Renders a screenshot of each screen in Level 3 for visual review.
## Needs a display (e.g. xvfb-run). Run:
##   xvfb-run godot --fixed-fps 60 --path game -s res://tests/screenshot_tour.gd -- <out_dir>

var out_dir := "user://tour"
var shot := 0
var _last := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _run() -> void:
	var state = root.get_node("GameState")
	state.completed.clear()
	state.codex.clear()
	change_scene_to_file("res://scenes/main.tscn")
	await _frames(90)
	await _capture("map")
	state.current_level = root.get_node("ContentDB").levels[0]
	change_scene_to_file("res://scenes/level.tscn")
	for i in 400:
		await _frames(75)
		var scene = current_scene
		if scene == null:
			continue
		if scene.name == "JourneyMap":
			await _frames(60)
			await _capture("map_after")
			break
		var sig := _signature(scene)
		if sig != _last:
			_last = sig
			await _capture(sig.left(24).validate_filename())
		_advance(scene)
	quit()


func _signature(node: Node) -> String:
	for c in node.get_children():
		if c.has_method("_finish"):
			return "arena_" + str(c.mode)
	var texts: Array = []
	for l in node.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.modulate.a > 0.5:
			texts.append(l.text)
	return " ".join(texts)


func _advance(node: Node) -> void:
	for c in node.get_children():
		if c.has_method("_finish") and not c._done:
			c._finish(true)
			return
	var buttons := node.find_children("*", "Button", true, false)
	for i in range(buttons.size() - 1, -1, -1):
		var b: Button = buttons[i]
		if b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			return


func _capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	shot += 1
	img.save_png("%s/%02d_%s.png" % [out_dir, shot, name])


func _frames(n: int) -> void:
	for i in n:
		await process_frame
