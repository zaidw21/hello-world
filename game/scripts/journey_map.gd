extends Control
## Main menu: the journey map. Places unlock as you play.
## Placeholder layout until the miniature-style map art arrives.

const C_MARBLE := Color("#f4efe6")
const C_LAPIS := Color("#23408e")
const C_INK := Color("#1b1b1b")


func _ready() -> void:
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()

	var bg := ColorRect.new()
	bg.color = C_MARBLE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 48)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 16)
	add_child(col)

	col.add_child(_label(ContentDB.t("GAME_TITLE"), 40, C_LAPIS))
	col.add_child(_label(ContentDB.t("GAME_PITCH"), 20, C_INK))

	for level in ContentDB.levels:
		var b := Button.new()
		var place: Dictionary = level.get("map", {})
		b.text = "%s · %s · %s %s" % [
			ContentDB.t(level.get("title", "")),
			ContentDB.t(level.get("courage", "")),
			ContentDB.t(place.get("place", "")),
			str(place.get("year_ce", "")),
		]
		if GameState.completed.has(level.get("id")):
			b.text += "  ✓"
		b.disabled = not GameState.is_unlocked(level.get("id", ""))
		b.custom_minimum_size = Vector2(560, 56)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(_start_level.bind(level))
		col.add_child(b)

	col.add_child(_label(ContentDB.t("CODEX_COUNT") % GameState.codex.size(), 18, C_INK))

	var lang := OptionButton.new()
	lang.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for code in ContentDB.LOCALES:
		lang.add_item(ContentDB.t("LANG_" + code.to_upper()))
	lang.select(ContentDB.LOCALES.find(GameState.settings.locale))
	lang.item_selected.connect(func(i: int):
		GameState.set_locale(ContentDB.LOCALES[i])
		_build.call_deferred()
	)
	col.add_child(lang)


func _start_level(level: Dictionary) -> void:
	GameState.current_level = level
	get_tree().change_scene_to_file("res://scenes/level.tscn")


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l
