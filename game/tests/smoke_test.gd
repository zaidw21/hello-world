extends SceneTree
## Headless smoke test: plays every level end to end by pressing whatever
## button is on screen and clearing each arena, then checks progress and codex.
## Also checks the arena's caught/cleared rules.
## Run: godot --headless --path game -s res://tests/smoke_test.gd

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var db = root.get_node("ContentDB")
	var state = root.get_node("GameState")
	_check(db.levels.size() >= 1, "levels loaded")
	_check(db.t("GAME_TITLE") == "Seerah Journey", "strings loaded")
	state.completed.clear()
	state.codex.clear()

	await _arena_rules()
	await _battle_rules()

	for level in db.levels:
		state.current_level = level
		change_scene_to_file("res://scenes/level.tscn")
		var ok := false
		for frame in 20000:
			await process_frame
			var scene = current_scene
			if scene == null:
				continue
			if scene.name == "JourneyMap" and frame > 5:
				ok = true
				break
			_poke(scene)
		_check(ok, "%s plays through to the map" % level.id)
		_check(state.completed.has(level.id), "%s marked complete" % level.id)
	_check(state.codex.has("9:40"), "9:40 collected into the codex")
	_check(state.codex.has("3:123"), "3:123 collected into the codex")

	print("SMOKE %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)


func _poke(node: Node) -> void:
	# Clear an arena if one is showing, else press the last visible button.
	for c in node.get_children():
		if c.has_signal("finished") and c.has_method("_finish") and not c._done:
			c._finish(true)
			return
	var buttons := node.find_children("*", "Button", true, false)
	for i in range(buttons.size() - 1, -1, -1):
		var b: Button = buttons[i]
		if b.is_visible_in_tree() and not b.disabled and not b.is_queued_for_deletion():
			b.pressed.emit()
			return


func _arena_rules() -> void:
	var Arena = load("res://scripts/arena.gd")
	var base := {"start": [100, 100], "goal": [400, 100, 30], "shadows": [], "torches": [[100, 100, 50]], "watchers": []}

	var a = Arena.new()
	a.spec = base
	a.size = Vector2(1280, 720)
	root.add_child(a)
	var result := [null]
	a.finished.connect(func(s): result[0] = s)
	await process_frame
	_check(result[0] == null, "suspicion builds before you are caught")
	await _frames(120)
	_check(result[0] == false, "standing in torchlight gets you caught")
	a.queue_free()

	var hidden := base.duplicate(true)
	hidden.shadows = [[0, 0, 300, 300]]
	var b = Arena.new()
	b.spec = hidden
	root.add_child(b)
	var r2 := [null]
	b.finished.connect(func(s): r2[0] = s)
	await _frames(120)
	_check(r2[0] == null, "shadow hides you from torchlight")
	b._player = Vector2(400, 100)
	await _frames(90)
	_check(r2[0] == true, "reaching the goal clears the stealth arena")
	b.queue_free()

	var herd = Arena.new()
	herd.mode = "herd"
	herd.spec = {"start": [100, 100], "flock": 3, "tracks": [[120, 100]], "shadows": [[0, 0, 1280, 720]]}
	root.add_child(herd)
	var r3 := [null]
	herd.finished.connect(func(s): r3[0] = s)
	for i in 60:
		herd._player += Vector2(3, 0)
		await process_frame
	await _frames(90)
	_check(r3[0] == true, "the flock erases the tracks")
	herd.queue_free()


func _battle_rules() -> void:
	var Battle = load("res://scripts/battle.gd")
	var b = Battle.new()
	b.spec = {"waves": [["fighter"]]}
	b.size = Vector2(1280, 720)
	root.add_child(b)
	await process_frame
	var e = b._enemies[0]
	e.x = b._x + 90.0
	e.state = "windup"
	e.timer = 10.0
	await _frames(3)
	_check(b._courage < 1.0, "an unblocked blow costs courage")

	b._touch[0] = "block"
	await _frames(2)
	var before: int = e.resolve
	e.x = b._x + 90.0
	e.state = "windup"
	e.timer = e.windup - 0.05
	await _frames(10)
	_check(e.resolve == before - 2, "a parry weakens the attacker")
	b._touch.clear()

	for i in 6:
		if e.state == "flee" or e.state == "gone":
			break
		await _frames(40)
		e.x = b._x + 90.0
		e.state = "approach"
		b._try_strike()
		await _frames(30)
	_check(e.state in ["flee", "gone"] and not e.sword, "a beaten fighter drops his sword and flees")
	b.queue_free()

	var m = Battle.new()
	m.spec = {"waves": [["conscript"]]}
	m.size = Vector2(1280, 720)
	root.add_child(m)
	var flags := {"mercy": false, "won": null}
	m.mercy_moment.connect(func(): flags.mercy = true)
	m.finished.connect(func(s): flags.won = s)
	await process_frame
	var c = m._enemies[0]
	for i in 6:
		if flags.mercy:
			break
		await _frames(40)
		c.x = m._x + 90.0
		c.state = "approach"
		m._try_strike()
		await _frames(30)
	_check(flags.mercy and m._paused, "the conscript asks for mercy and the fight pauses")
	m.resolve_mercy()
	await _frames(600)
	_check(c.state == "prisoner" and flags.won == true, "he is taken prisoner and the wells are held")
	m.queue_free()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(cond: bool, what: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + what)
	if not cond:
		failures += 1
