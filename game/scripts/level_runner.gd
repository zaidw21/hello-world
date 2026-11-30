extends Control
## Plays a level's beats in order: narration, arena (stealth / herd / hide),
## revelation, today. UI is built in code from the level JSON so that writers
## never touch scenes. Failing an arena never costs a life: Nana rewinds it.

signal _advance
signal _choice_made(choice: Dictionary)

const ArenaScript := preload("res://scripts/arena.gd")
const C_MARBLE := Color("#f4efe6")
const C_NIGHT := Color("#1e2a4a")
const C_GOLD := Color("#c9a227")
const C_INK := Color("#1b1b1b")

var level: Dictionary


func _ready() -> void:
	level = GameState.current_level
	if level.is_empty():
		_back_to_map()
		return
	_play()


func _play() -> void:
	for beat in level.get("beats", []):
		await _play_beat(beat)
	GameState.complete_level(level.get("id", ""))
	_back_to_map()


func _play_beat(beat: Dictionary) -> void:
	match beat.get("type"):
		"narration":
			await _narration(beat)
		"stealth", "herd", "hide":
			if beat.has("pre"):
				await _narration({"lines": beat.pre})
			await _arena(beat)
		"revelation":
			await _revelation(beat)
		"today":
			await _today(beat)
		_:
			push_warning("Unknown beat type: %s" % beat.get("type"))


# --- narration -------------------------------------------------------------

func _narration(beat: Dictionary) -> void:
	for line in beat.get("lines", []):
		_clear(C_NIGHT)
		_caption(ContentDB.t("SPEAKER_" + str(line.get("speaker", "nana")).to_upper()),
				ContentDB.t(line.get("text", "")))
		await _tap_anywhere()


# --- arena -----------------------------------------------------------------

func _arena(beat: Dictionary) -> void:
	while true:
		_clear(C_NIGHT)
		var arena := ArenaScript.new()
		arena.mode = beat.get("type")
		arena.spec = beat.get("arena", {})
		arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(arena)
		var prompt := _label(ContentDB.t(beat.get("prompt", "")), 22, C_MARBLE)
		prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(prompt)
		prompt.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		prompt.offset_top = 16
		var success: bool = await arena.finished
		if success:
			return
		_caption(ContentDB.t("SPEAKER_NANA"), ContentDB.t(beat.get("rewind", "NANA_REWIND")))
		await _tap_anywhere()


# --- revelation ------------------------------------------------------------

func _revelation(beat: Dictionary) -> void:
	_clear(C_NIGHT)
	var ref: String = beat.get("ayah", "")
	var ayah := ContentDB.ayah(ref)
	var box := _centered_column()

	var arabic := _label(ayah.get("arabic", ContentDB.t("AYAH_TEXT_MISSING") % ref), 40, C_GOLD)
	arabic.text_direction = Control.TEXT_DIRECTION_RTL
	arabic.visible_ratio = 0.0
	box.add_child(arabic)

	var meaning := _label(ContentDB.t(beat.get("meaning", "")), 26, C_MARBLE)
	meaning.modulate.a = 0.0
	box.add_child(meaning)

	var source := ContentDB.t("QURAN") + " " + ref
	if beat.get("revealed_later", false):
		source += " · " + ContentDB.t("REVEALED_LATER")
	box.add_child(_label(source, 18, Color(C_MARBLE, 0.7)))

	var audio_path: String = ayah.get("audio", "")
	if not audio_path.is_empty() and ResourceLoader.exists(audio_path):
		var player := AudioStreamPlayer.new()
		player.stream = load(audio_path)
		add_child(player)
		player.play()  # never cut, looped or put under effects

	var tw := create_tween()
	tw.tween_property(arabic, "visible_ratio", 1.0, 4.0)
	tw.tween_property(meaning, "modulate:a", 1.0, 1.5)
	await tw.finished

	var collect := Button.new()
	collect.text = ContentDB.t("COLLECT_AYAH")
	box.add_child(collect)
	await collect.pressed
	GameState.collect_ayah(ref)


# --- today -----------------------------------------------------------------

func _today(beat: Dictionary) -> void:
	_clear(C_MARBLE)
	var box := _centered_column()
	box.add_child(_label(ContentDB.t("TODAY_HEADER"), 18, Color(C_INK, 0.6)))
	box.add_child(_label(ContentDB.t(beat.get("prompt", "")), 24, C_INK))
	for choice in beat.get("choices", []):
		var b := Button.new()
		b.text = ContentDB.t(choice.get("text", ""))
		b.pressed.connect(func(): _choice_made.emit(choice))
		box.add_child(b)
	var picked: Dictionary = await _choice_made

	_clear(C_MARBLE)
	_caption(ContentDB.t("SPEAKER_NANA"), ContentDB.t(picked.get("response", "")))
	await _tap_anywhere()

	if beat.has("share_card"):
		await _share_card(beat.share_card)


func _share_card(card: Dictionary) -> void:
	_clear(C_MARBLE)
	var outer := _centered_column()
	# 9:16, sized for WhatsApp status first.
	var panel := ColorRect.new()
	panel.color = C_NIGHT
	panel.custom_minimum_size = Vector2(252, 400)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	outer.add_child(panel)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 18)
	panel.add_child(col)
	col.add_child(_label(ContentDB.t(card.get("courage", "")), 20, C_GOLD))
	col.add_child(_label(ContentDB.t(card.get("meaning", "")), 26, C_MARBLE))
	col.add_child(_label(ContentDB.t("QURAN") + " " + str(card.get("ayah", "")), 18, Color(C_MARBLE, 0.7)))
	col.add_child(_label(ContentDB.t("GAME_TITLE"), 16, Color(C_MARBLE, 0.5)))

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.add_child(row)
	var save := Button.new()
	save.text = ContentDB.t("SAVE_CARD")
	save.pressed.connect(_save_card.bind(panel, save))
	row.add_child(save)
	var done := Button.new()
	done.text = ContentDB.t("CONTINUE")
	row.add_child(done)
	await done.pressed


## Saves the card as a PNG. Sending it to WhatsApp needs the Android share
## intent plugin (not in this commit).
func _save_card(panel: Control, button: Button) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var xf := get_viewport().get_final_transform() * panel.get_global_transform_with_canvas()
	var rect := Rect2i(xf * Rect2(Vector2.ZERO, panel.size))
	img.get_region(rect).save_png("user://share_%s.png" % level.get("id", "card"))
	button.text = ContentDB.t("CARD_SAVED")


# --- helpers ---------------------------------------------------------------

func _clear(bg: Color) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var rect := ColorRect.new()
	rect.color = bg
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = 320
	l.add_theme_font_size_override("font_size", int(font_size * GameState.settings.text_scale))
	l.add_theme_color_override("font_color", color)
	return l


func _centered_column() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 20)
	add_child(box)
	return box


func _caption(speaker: String, text: String) -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_top = -200
	add_child(panel)
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 20)
	panel.add_child(pad)
	var col := VBoxContainer.new()
	pad.add_child(col)
	var who := _label(speaker, 18, C_GOLD)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	col.add_child(who)
	var body := _label(text, 24, C_MARBLE)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	col.add_child(body)


func _tap_anywhere() -> void:
	var b := Button.new()
	b.flat = true
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.focus_mode = Control.FOCUS_NONE
	add_child(b)
	await b.pressed


func _back_to_map() -> void:
	get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
