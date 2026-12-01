extends Control
## Main menu: the journey map. Places unlock as you play; the pattern under
## the title fills in as levels are completed.

const MapView := preload("res://scripts/map_view.gd")

var _map: Control
var _detail: VBoxContainer
var _slot: Dictionary = {}


func _ready() -> void:
	_build()
	Fade.reveal()


func _build() -> void:
	for c in get_children():
		c.queue_free()

	var bg := ColorRect.new()
	bg.color = UI.MARBLE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 16)
	row.add_theme_constant_override("separation", 24)
	add_child(row)

	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 360
	side.add_theme_constant_override("separation", 6)
	row.add_child(side)

	side.add_child(UI.label(ContentDB.t("GAME_TITLE"), 42, UI.LAPIS, UI.display_font, HORIZONTAL_ALIGNMENT_LEFT))
	side.add_child(UI.label(ContentDB.t("GAME_PITCH"), 17, Color(UI.INK, 0.75), UI.body_font, HORIZONTAL_ALIGNMENT_LEFT))
	var stars := Control.new()
	stars.custom_minimum_size = Vector2(200, 30)
	stars.draw.connect(func(): _draw_pattern(stars))
	side.add_child(stars)

	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 4)
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_detail)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	side.add_child(footer)
	footer.add_child(UI.label(ContentDB.t("CODEX_COUNT") % GameState.codex.size(), 15, Color(UI.INK, 0.7), UI.body_font, HORIZONTAL_ALIGNMENT_LEFT))
	var lang := OptionButton.new()
	for code in ContentDB.LOCALES:
		lang.add_item(ContentDB.t("LANG_" + code.to_upper()))
	lang.select(ContentDB.LOCALES.find(GameState.settings.locale))
	lang.item_selected.connect(func(i: int):
		GameState.set_locale(ContentDB.LOCALES[i])
		_build.call_deferred()
	)
	lang.add_theme_font_size_override("font_size", 15)
	footer.add_child(lang)
	var sound := UI.button(ContentDB.t("SOUND_ON") if GameState.settings.get("ambience", true) else ContentDB.t("SOUND_OFF"), true)
	sound.add_theme_color_override("font_color", UI.INK)
	sound.add_theme_font_size_override("font_size", 15)
	sound.custom_minimum_size.y = 0
	sound.pressed.connect(func():
		Ambience.set_enabled(not GameState.settings.get("ambience", true))
		GameState.save_progress()
		sound.text = ContentDB.t("SOUND_ON") if GameState.settings.ambience else ContentDB.t("SOUND_OFF")
	)
	footer.add_child(sound)

	_map = MapView.new()
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.slots = ContentDB.v1_slots()
	_map.selected.connect(_show)
	row.add_child(_map)

	# Start on the first playable level that isn't finished yet.
	var start: Dictionary = {}
	for s in _map.slots:
		if not s.get("upcoming", false) and (start.is_empty() or not GameState.completed.has(s.get("id"))):
			start = s
			if not GameState.completed.has(s.get("id")):
				break
	if not start.is_empty():
		_map.current = start.get("id", "")
		_show(start)


func _show(slot: Dictionary) -> void:
	_slot = slot
	for c in _detail.get_children():
		c.queue_free()
	var place: Dictionary = slot.get("map", {})
	_detail.add_child(UI.label((ContentDB.t("LEVEL_N") % int(slot.get("number", 0))).to_upper(), 14, UI.SANDSTONE, UI.body_bold, HORIZONTAL_ALIGNMENT_LEFT))
	_detail.add_child(UI.label(ContentDB.t(slot.get("title", "")), 34, UI.INK, UI.display_font, HORIZONTAL_ALIGNMENT_LEFT))
	_detail.add_child(UI.label(ContentDB.t(slot.get("courage", "")), 17, UI.EMERALD, UI.body_bold, HORIZONTAL_ALIGNMENT_LEFT))
	_detail.add_child(UI.label("%s · %s CE" % [ContentDB.t(place.get("place", "")), str(place.get("year_ce", ""))], 15, Color(UI.INK, 0.6), UI.body_font, HORIZONTAL_ALIGNMENT_LEFT))
	if slot.has("blurb"):
		var blurb := UI.label(ContentDB.t(slot.blurb), 15, Color(UI.INK, 0.85), UI.body_font, HORIZONTAL_ALIGNMENT_LEFT)
		blurb.custom_minimum_size.x = 340
		_detail.add_child(blurb)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 6
	_detail.add_child(spacer)
	if slot.get("upcoming", false):
		_detail.add_child(UI.label(ContentDB.t("COMING_SOON"), 16, Color(UI.INK, 0.5), UI.body_bold, HORIZONTAL_ALIGNMENT_LEFT))
		return
	var play := UI.button(ContentDB.t("PLAY_AGAIN") if GameState.completed.has(slot.get("id")) else ContentDB.t("PLAY"))
	play.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	play.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	play.custom_minimum_size.x = 160
	play.disabled = not GameState.is_unlocked(slot.get("id", ""))
	play.pressed.connect(_start_level.bind(slot))
	_detail.add_child(play)


## Pattern as progress: one inlaid star per v1 level.
func _draw_pattern(c: Control) -> void:
	var slots := ContentDB.v1_slots()
	for i in slots.size():
		var p := Vector2(16 + i * 40, c.size.y * 0.5)
		var pts := UI.star_points(p, 14.0, 0.7)
		var done: bool = GameState.completed.has(slots[i].get("id", ""))
		if done:
			c.draw_colored_polygon(pts, UI.GOLD)
		pts.append(pts[0])
		c.draw_polyline(pts, UI.GOLD if done else Color(UI.INK, 0.3), 1.5, true)


func _start_level(level: Dictionary) -> void:
	GameState.current_level = ContentDB.level_by_id(level.get("id", ""))
	await Fade.cover()
	get_tree().change_scene_to_file("res://scenes/level.tscn")
