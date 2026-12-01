extends Node
## Shared palette, fonts and the theme applied to the whole game window.
## Colours come from the build plan's art direction swatches.

const MARBLE := Color("#f4efe6")
const MARBLE_DIM := Color("#e7dcc8")
const SANDSTONE := Color("#b5523b")
const LAPIS := Color("#23408e")
const EMERALD := Color("#1f6f5c")
const GOLD := Color("#c9a227")
const GOLD_SOFT := Color("#e2c55c")
const NIGHT := Color("#1e2a4a")
const NIGHT_DEEP := Color("#121a30")
const INK := Color("#2a241d")

const FONT_DIR := "res://assets/fonts/"

var body_font: Font
var body_bold: Font
var display_font: Font
var theme: Theme
var _display_sizes: Dictionary = {}


func _ready() -> void:
	var deva: Font = load(FONT_DIR + "noto-sans-devanagari-devanagari-400-normal.woff2")
	var urdu: Font = load(FONT_DIR + "noto-nastaliq-urdu-arabic-400-normal.woff2")
	var arabic: Font = load(FONT_DIR + "amiri-arabic-700-normal.woff2")
	body_font = _font("noto-sans-latin-400-normal.woff2", [deva, urdu])
	body_bold = _font("noto-sans-latin-600-normal.woff2", [deva, urdu])
	display_font = _font("amiri-latin-700-normal.woff2", [arabic, deva, urdu])
	theme = _build_theme()
	get_tree().root.theme = theme


## A Label with the game's type settings.
func label(text: String, size: int, color: Color, font: Font = null,
		align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	# Wrapping short labels makes containers reserve height for lines that never
	# appear, so only longer text wraps.
	if text.length() > 32:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = align
	if font == display_font:
		font = _display_at(size)
	l.add_theme_font_override("font", font if font else body_font)
	l.add_theme_font_size_override("font_size", int(size * GameState.settings.get("text_scale", 1.0)))
	l.add_theme_color_override("font_color", color)
	return l


## A primary (gold) or secondary (outline) button.
func button(text: String, secondary := false) -> Button:
	var b := Button.new()
	b.text = text
	if secondary:
		b.theme_type_variation = "SecondaryButton"
	b.custom_minimum_size = Vector2(0, 48)
	return b


## Points of an eight-pointed star (two overlapping squares), for motifs.
func star_points(center: Vector2, r: float, inner := 0.72, rot := 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 16:
		var a := rot + TAU * i / 16.0 - PI / 2.0
		var rr := r if i % 2 == 0 else r * inner
		pts.append(center + Vector2.from_angle(a) * rr)
	return pts


## Amiri's line box is very tall (room for Arabic marks); trim it for Latin titles.
func _display_at(size: int) -> Font:
	if not _display_sizes.has(size):
		var v := FontVariation.new()
		v.base_font = display_font
		v.spacing_top = -int(size * 0.3)
		v.spacing_bottom = -int(size * 0.32)
		_display_sizes[size] = v
	return _display_sizes[size]


func _font(file: String, fallbacks: Array) -> Font:
	var f: Font = load(FONT_DIR + file)
	var typed: Array[Font] = []
	for fb in fallbacks:
		typed.append(fb)
	f.fallbacks = typed
	return f


func _box(bg: Color, radius := 24, border := Color(0, 0, 0, 0), border_w := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	if border_w > 0:
		s.border_color = border
		s.set_border_width_all(border_w)
	s.anti_aliasing = true
	return s


func _build_theme() -> Theme:
	var t := Theme.new()
	t.default_font = body_font
	t.default_font_size = 20

	for type in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, _box(GOLD))
		t.set_stylebox("hover", type, _box(GOLD_SOFT))
		t.set_stylebox("pressed", type, _box(GOLD.darkened(0.18)))
		t.set_stylebox("disabled", type, _box(Color(INK, 0.12)))
		t.set_stylebox("focus", type, _box(Color(0, 0, 0, 0), 24, MARBLE, 2))
		t.set_font("font", type, body_bold)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, type, NIGHT_DEEP)
		t.set_color("font_disabled_color", type, Color(INK, 0.45))

	t.set_type_variation("SecondaryButton", "Button")
	t.set_stylebox("normal", "SecondaryButton", _box(Color(0, 0, 0, 0), 24, GOLD, 2))
	t.set_stylebox("hover", "SecondaryButton", _box(Color(GOLD, 0.15), 24, GOLD, 2))
	t.set_stylebox("pressed", "SecondaryButton", _box(Color(GOLD, 0.3), 24, GOLD, 2))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "SecondaryButton", GOLD)

	# Choice chips in the Today scenes: marble cards, ink text, left aligned.
	t.set_type_variation("ChoiceButton", "Button")
	var chip := _box(MARBLE, 14, Color(INK, 0.15), 1)
	chip.content_margin_top = 14
	chip.content_margin_bottom = 14
	t.set_stylebox("normal", "ChoiceButton", chip)
	var chip_hover := chip.duplicate()
	chip_hover.border_color = GOLD
	chip_hover.set_border_width_all(2)
	t.set_stylebox("hover", "ChoiceButton", chip_hover)
	t.set_stylebox("pressed", "ChoiceButton", _box(MARBLE_DIM, 14, GOLD, 2))
	t.set_font("font", "ChoiceButton", body_font)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "ChoiceButton", INK)

	var popup := _box(MARBLE, 12, Color(INK, 0.2), 1)
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", NIGHT_DEEP)
	t.set_stylebox("hover", "PopupMenu", _box(Color(GOLD, 0.35), 8))
	return t
