extends Control
## Plays a level: title card, then each beat in order (narration, arena,
## revelation, today), then a completion card. UI is built in code from the
## level JSON so that writers never touch scenes. Failing an arena never costs
## a life: Nana rewinds it.

signal _choice_made(choice: Dictionary)

const ArenaScript := preload("res://scripts/arena.gd")
const BattleScript := preload("res://scripts/battle.gd")
const BackdropScript := preload("res://scripts/backdrop.gd")

var level: Dictionary


func _ready() -> void:
	level = GameState.current_level
	if level.is_empty():
		_back_to_map()
		return
	_play()


func _play() -> void:
	await _title_card()
	for beat in level.get("beats", []):
		await _play_beat(beat)
	GameState.complete_level(level.get("id", ""))
	await _complete_card()
	_back_to_map()


func _play_beat(beat: Dictionary) -> void:
	match beat.get("type"):
		"narration":
			await _enter(beat.get("backdrop", "night"))
			await _narration(beat.get("lines", []))
		"stealth", "herd", "hide":
			if beat.has("pre"):
				await _enter(beat.get("backdrop", "night"))
				await _narration(beat.pre)
			await _arena(beat)
		"battle":
			if beat.has("pre"):
				await _enter(beat.get("backdrop", "dawn"))
				await _narration(beat.pre)
			await _battle(beat)
		"guidance":
			await _guidance(beat)
		"revelation":
			await _revelation(beat)
		"today":
			await _today(beat)
		_:
			push_warning("Unknown beat type: %s" % beat.get("type"))


# --- title and completion cards ---------------------------------------------

func _title_card() -> void:
	await _enter(level.get("title_backdrop", "night"))
	var col := _centered_column(10)
	var place: Dictionary = level.get("map", {})
	col.add_child(UI.label((ContentDB.t("LEVEL_N") % int(level.get("number", 0))).to_upper(), 16, UI.GOLD, UI.body_bold))
	col.add_child(UI.label(ContentDB.t(level.get("title", "")), 64, UI.MARBLE, UI.display_font))
	col.add_child(UI.label(ContentDB.t(level.get("courage", "")), 22, UI.GOLD_SOFT))
	col.add_child(UI.label("%s · %s CE" % [ContentDB.t(place.get("place", "")), str(place.get("year_ce", ""))], 16, Color(UI.MARBLE, 0.6)))
	_fade_in_children(col)
	var tap := _tap_layer()
	var timer := get_tree().create_timer(3.2)
	await _first(tap.pressed, timer.timeout)


func _complete_card() -> void:
	await _enter("revelation")
	var col := _centered_column(14)
	col.add_child(UI.label(ContentDB.t("LEVEL_COMPLETE"), 48, UI.MARBLE, UI.display_font))
	col.add_child(UI.label(ContentDB.t(level.get("courage", "")), 22, UI.GOLD_SOFT))
	var stars := Control.new()
	stars.custom_minimum_size = Vector2(260, 70)
	stars.draw.connect(func(): _draw_progress_stars(stars))
	col.add_child(stars)
	var back := UI.button(ContentDB.t("BACK_TO_MAP"))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(back)
	_fade_in_children(col)
	await back.pressed


## Pattern as progress: one inlaid star per v1 level, filled as levels are completed.
func _draw_progress_stars(c: Control) -> void:
	var slots := ContentDB.v1_slots()
	var n := slots.size()
	for i in n:
		var p := Vector2(c.size.x * (i + 0.5) / n, c.size.y * 0.5)
		var pts := UI.star_points(p, 24.0, 0.7)
		var done: bool = GameState.completed.has(slots[i].get("id", ""))
		if done:
			c.draw_colored_polygon(pts, UI.GOLD)
		pts.append(pts[0])
		c.draw_polyline(pts, UI.GOLD if done else Color(UI.MARBLE, 0.35), 2.0, true)


# --- narration -------------------------------------------------------------

func _narration(lines: Array) -> void:
	for line in lines:
		await _say(ContentDB.t("SPEAKER_" + str(line.get("speaker", "nana")).to_upper()),
				ContentDB.t(line.get("text", "")))


## A caption that types itself out. First tap finishes the line; the next moves on.
func _say(speaker: String, text: String) -> void:
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UI.NIGHT_DEEP, 0.93)
	box.border_color = Color(UI.GOLD, 0.8)
	box.border_width_top = 2
	box.corner_radius_top_left = 18
	box.corner_radius_top_right = 18
	box.content_margin_left = 32
	box.content_margin_right = 32
	box.content_margin_top = 18
	box.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", box)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 24
	panel.offset_right = -24
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(col)
	col.add_child(UI.label(speaker, 22, UI.GOLD, UI.display_font, HORIZONTAL_ALIGNMENT_LEFT))
	var body := UI.label(text, 22, UI.MARBLE, UI.body_font, HORIZONTAL_ALIGNMENT_LEFT)
	body.custom_minimum_size.y = 64
	body.visible_ratio = 0.0
	col.add_child(body)
	var more := UI.label("›", 30, UI.GOLD, UI.body_bold, HORIZONTAL_ALIGNMENT_RIGHT)
	more.modulate.a = 0.0
	col.add_child(more)

	panel.modulate.a = 0.0
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.2)
	var speed: float = 42.0 * float(GameState.settings.get("narration_speed", 1.0))
	var tw := create_tween()
	tw.tween_property(body, "visible_ratio", 1.0, maxf(0.4, text.length() / speed))
	tw.tween_callback(func(): _blink(more))

	var tap := _tap_layer()
	await tap.pressed
	if tw.is_running():
		tw.kill()
		body.visible_ratio = 1.0
		_blink(more)
		await tap.pressed
	tap.queue_free()
	panel.queue_free()


func _blink(c: CanvasItem) -> void:
	if not is_instance_valid(c):
		return
	var tw := c.create_tween().set_loops()
	tw.tween_property(c, "modulate:a", 1.0, 0.45)
	tw.tween_property(c, "modulate:a", 0.25, 0.45)


# --- arena -----------------------------------------------------------------

func _arena(beat: Dictionary) -> void:
	while true:
		await _enter("")
		var arena := ArenaScript.new()
		arena.mode = beat.get("type")
		arena.spec = beat.get("arena", {})
		arena.hint_text = ContentDB.t("DRAG_HINT")
		arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(arena)
		_banner(ContentDB.t(beat.get("prompt", "")))
		var success: bool = await arena.finished
		if success:
			return
		await _say(ContentDB.t("SPEAKER_NANA"), ContentDB.t(beat.get("rewind", "NANA_REWIND")))


func _banner(text: String) -> void:
	var pill := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UI.NIGHT_DEEP, 0.85)
	box.set_corner_radius_all(20)
	box.border_color = Color(UI.GOLD, 0.5)
	box.set_border_width_all(1)
	box.content_margin_left = 18
	box.content_margin_right = 18
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	pill.add_theme_stylebox_override("panel", box)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	pill.custom_minimum_size.x = 460
	pill.offset_left = -230
	pill.offset_right = 230
	pill.offset_top = 14
	var l := UI.label(text, 17, UI.MARBLE)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(l)
	add_child(pill)


# --- battle ----------------------------------------------------------------

func _battle(beat: Dictionary) -> void:
	while true:
		await _enter("")
		var battle := BattleScript.new()
		battle.spec = beat.get("battle", {})
		battle.hint_text = ContentDB.t("BATTLE_HINT")
		battle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(battle)
		_banner(ContentDB.t(beat.get("prompt", "")))
		battle.mercy_moment.connect(_on_mercy.bind(battle, beat.get("mercy", {})))
		var success: bool = await battle.finished
		if success:
			return
		await _say(ContentDB.t("SPEAKER_NANA"), ContentDB.t(beat.get("rewind", "NANA_REWIND_BATTLE")))


## A beaten conscript kneels and asks for mercy. Taking him prisoner is the way
## forward; raising the sword brings the guidance instead, and the choice again.
func _on_mercy(battle: Control, mercy: Dictionary) -> void:
	await get_tree().create_timer(0.6).timeout
	for line in mercy.get("lines", []):
		await _say(ContentDB.t("SPEAKER_" + str(line.get("speaker", "nana")).to_upper()), ContentDB.t(line.get("text", "")))
	while true:
		var picked := await _choice_card(ContentDB.t(mercy.get("prompt", "")), mercy.get("choices", []))
		await _say(ContentDB.t("SPEAKER_NANA"), ContentDB.t(picked.get("response", "")))
		if picked.get("ok", false):
			break
	if is_instance_valid(battle):
		battle.resolve_mercy()


func _choice_card(prompt: String, choices: Array) -> Dictionary:
	var card := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UI.NIGHT_DEEP, 0.94)
	box.border_color = Color(UI.GOLD, 0.7)
	box.set_border_width_all(1)
	box.set_corner_radius_all(18)
	box.content_margin_left = 26
	box.content_margin_right = 26
	box.content_margin_top = 20
	box.content_margin_bottom = 22
	card.add_theme_stylebox_override("panel", box)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.custom_minimum_size = Vector2(520, 0)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	card.add_child(col)
	col.add_child(UI.label(prompt, 20, UI.MARBLE, UI.body_font, HORIZONTAL_ALIGNMENT_LEFT))
	for choice in choices:
		var b := Button.new()
		b.theme_type_variation = "ChoiceButton"
		b.text = ContentDB.t(choice.get("text", ""))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.pressed.connect(func(): _choice_made.emit(choice))
		col.add_child(b)
	_fade_in_children(col)
	var picked: Dictionary = await _choice_made
	card.queue_free()
	return picked


# --- guidance --------------------------------------------------------------

## A card of the rules the Prophet ﷺ set for conduct in war, each with its
## source, shown before a battle level.
func _guidance(beat: Dictionary) -> void:
	await _enter(beat.get("backdrop", "rain"))
	var card := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UI.MARBLE, 0.97)
	box.set_corner_radius_all(18)
	box.shadow_color = Color(0, 0, 0, 0.4)
	box.shadow_size = 18
	box.content_margin_left = 30
	box.content_margin_right = 30
	box.content_margin_top = 22
	box.content_margin_bottom = 24
	card.add_theme_stylebox_override("panel", box)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.custom_minimum_size = Vector2(640, 0)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)
	col.add_child(UI.label(ContentDB.t(beat.get("title", "")).to_upper(), 14, UI.SANDSTONE, UI.body_bold, HORIZONTAL_ALIGNMENT_LEFT))
	for item in beat.get("items", []):
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		var text := UI.label(ContentDB.t(item.get("text", "")), 18, UI.INK, UI.body_font, HORIZONTAL_ALIGNMENT_LEFT)
		text.custom_minimum_size.x = 580
		row.add_child(text)
		row.add_child(UI.label(ContentDB.t(item.get("ref", "")), 13, Color(UI.INK, 0.55), UI.body_font, HORIZONTAL_ALIGNMENT_LEFT))
		col.add_child(row)
	var go := UI.button(ContentDB.t(beat.get("button", "CONTINUE")))
	go.size_flags_horizontal = Control.SIZE_SHRINK_END
	col.add_child(go)
	_fade_in_children(col)
	await go.pressed


# --- revelation ------------------------------------------------------------

func _revelation(beat: Dictionary) -> void:
	await _enter("revelation")
	var ref: String = beat.get("ayah", "")
	var ayah := ContentDB.ayah(ref)
	var col := _centered_column(18)

	col.add_child(UI.label(ContentDB.t("REVELATION").to_upper(), 15, UI.GOLD, UI.body_bold))
	var arabic := UI.label(ayah.get("arabic", ContentDB.t("AYAH_TEXT_MISSING") % ref), 40, UI.GOLD_SOFT, UI.display_font)
	arabic.text_direction = Control.TEXT_DIRECTION_RTL
	arabic.visible_ratio = 0.0
	col.add_child(arabic)
	var meaning := UI.label("“%s”" % ContentDB.t(beat.get("meaning", "")), 34, UI.MARBLE, UI.display_font)
	meaning.modulate.a = 0.0
	col.add_child(meaning)
	var source := ContentDB.t("QURAN") + " " + ref
	if beat.get("revealed_later", false):
		source += " · " + ContentDB.t("REVEALED_LATER")
	var src := UI.label(source, 15, Color(UI.MARBLE, 0.6))
	src.modulate.a = 0.0
	col.add_child(src)

	var audio_path: String = ayah.get("audio", "")
	if not audio_path.is_empty() and ResourceLoader.exists(audio_path):
		var player := AudioStreamPlayer.new()
		player.stream = load(audio_path)
		add_child(player)
		player.play()  # never cut, looped or put under effects

	var tw := create_tween()
	tw.tween_property(arabic, "visible_ratio", 1.0, 3.0)
	tw.tween_property(meaning, "modulate:a", 1.0, 1.4)
	tw.tween_property(src, "modulate:a", 1.0, 0.8)
	await tw.finished

	var collect := UI.button(ContentDB.t("COLLECT_AYAH"))
	collect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	collect.modulate.a = 0.0
	col.add_child(collect)
	create_tween().tween_property(collect, "modulate:a", 1.0, 0.4)
	await collect.pressed
	GameState.collect_ayah(ref)
	collect.disabled = true
	collect.text = ContentDB.t("COLLECTED")
	var fly := create_tween().set_parallel()
	fly.tween_property(meaning, "scale", Vector2(0.9, 0.9), 0.5)
	fly.tween_property(col, "modulate:a", 0.0, 0.6).set_delay(0.5)
	await fly.finished


# --- today -----------------------------------------------------------------

func _today(beat: Dictionary) -> void:
	await _enter("dusk")
	var card := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UI.MARBLE, 0.96)
	box.set_corner_radius_all(20)
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 18
	box.content_margin_left = 30
	box.content_margin_right = 30
	box.content_margin_top = 24
	box.content_margin_bottom = 26
	card.add_theme_stylebox_override("panel", box)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.custom_minimum_size = Vector2(600, 0)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	card.add_child(col)
	col.add_child(UI.label(ContentDB.t("TODAY_HEADER").to_upper(), 14, UI.SANDSTONE, UI.body_bold, HORIZONTAL_ALIGNMENT_LEFT))
	col.add_child(UI.label(ContentDB.t(beat.get("prompt", "")), 21, UI.INK, UI.body_font, HORIZONTAL_ALIGNMENT_LEFT))
	for choice in beat.get("choices", []):
		var b := Button.new()
		b.theme_type_variation = "ChoiceButton"
		b.text = ContentDB.t(choice.get("text", ""))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.pressed.connect(func(): _choice_made.emit(choice))
		col.add_child(b)
	_fade_in_children(col)
	var picked: Dictionary = await _choice_made

	var out := create_tween()
	out.tween_property(card, "modulate:a", 0.0, 0.3)
	await out.finished
	card.queue_free()
	await _say(ContentDB.t("SPEAKER_NANA"), ContentDB.t(picked.get("response", "")))

	if beat.has("share_card"):
		await _share_card(beat.share_card)


func _share_card(card: Dictionary) -> void:
	await _enter("dusk")
	var outer := _centered_column(16)
	# 9:16, sized for WhatsApp status first.
	var panel := Control.new()
	panel.custom_minimum_size = Vector2(225, 400)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.draw.connect(func(): _draw_share_card(panel))
	outer.add_child(panel)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 26)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	col.add_child(UI.label(ContentDB.t(card.get("courage", "")).to_upper(), 12, UI.GOLD, UI.body_bold))
	col.add_child(UI.label("“%s”" % ContentDB.t(card.get("meaning", "")), 24, UI.MARBLE, UI.display_font))
	col.add_child(UI.label(ContentDB.t("QURAN") + " " + str(card.get("ayah", "")), 13, Color(UI.MARBLE, 0.7)))
	col.add_child(UI.label(ContentDB.t("GAME_TITLE"), 14, Color(UI.GOLD_SOFT, 0.8), UI.display_font))

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	outer.add_child(row)
	var save := UI.button(ContentDB.t("SAVE_CARD"), true)
	save.pressed.connect(_save_card.bind(panel, save))
	row.add_child(save)
	var done := UI.button(ContentDB.t("CONTINUE"))
	row.add_child(done)
	_fade_in_children(outer)
	await done.pressed


func _draw_share_card(c: Control) -> void:
	var s := c.size
	c.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)]),
			PackedColorArray([UI.NIGHT, UI.NIGHT, UI.NIGHT_DEEP, UI.NIGHT_DEEP]))
	c.draw_rect(Rect2(Vector2(8, 8), s - Vector2(16, 16)), UI.GOLD, false, 1.5)
	c.draw_rect(Rect2(Vector2(13, 13), s - Vector2(26, 26)), Color(UI.GOLD, 0.4), false, 1.0)
	for corner in [Vector2(8, 8), Vector2(s.x - 8, 8), Vector2(8, s.y - 8), Vector2(s.x - 8, s.y - 8)]:
		c.draw_colored_polygon(UI.star_points(corner, 7.0, 0.55), UI.GOLD)
	var star := UI.star_points(Vector2(s.x * 0.5, s.y - 34), 12.0, 0.72)
	star.append(star[0])
	c.draw_polyline(star, UI.GOLD, 1.5, true)


## Saves the card as a PNG. Sending it to WhatsApp needs the Android share
## intent plugin (not in this build).
func _save_card(panel: Control, button: Button) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var xf := get_viewport().get_final_transform() * panel.get_global_transform_with_canvas()
	var rect := Rect2i(xf * Rect2(Vector2.ZERO, panel.size))
	img.get_region(rect).save_png("user://share_%s.png" % level.get("id", "card"))
	button.text = ContentDB.t("CARD_SAVED")


# --- helpers ---------------------------------------------------------------

## Close the jaali, swap in a fresh scene with the given backdrop, open it.
func _enter(backdrop: String) -> void:
	await Fade.cover()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var base := ColorRect.new()
	base.color = UI.NIGHT_DEEP
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	if not backdrop.is_empty():
		var bd := BackdropScript.new()
		bd.kind = backdrop
		bd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(bd)
	Fade.reveal()


func _centered_column(separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 32)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", separation)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	return box


func _fade_in_children(parent: Control) -> void:
	var i := 0
	for c in parent.get_children():
		if c is CanvasItem:
			c.modulate.a = 0.0
			var tw := create_tween()
			tw.tween_interval(0.12 * i)
			tw.tween_property(c, "modulate:a", 1.0, 0.45)
			i += 1


func _tap_layer() -> Button:
	var b := Button.new()
	b.flat = true
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.focus_mode = Control.FOCUS_NONE
	add_child(b)
	return b


## Wait for whichever of two signals fires first.
func _first(a: Signal, b: Signal) -> void:
	var state := {"done": false}
	var fire := func(_x = null):
		state.done = true
	a.connect(fire, CONNECT_ONE_SHOT)
	b.connect(fire, CONNECT_ONE_SHOT)
	while not state.done:
		await get_tree().process_frame
	if a.is_connected(fire):
		a.disconnect(fire)
	if b.is_connected(fire):
		b.disconnect(fire)


func _back_to_map() -> void:
	await Fade.cover()
	get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
