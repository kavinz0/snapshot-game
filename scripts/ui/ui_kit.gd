class_name UiKit
extends RefCounted
## Design tokens and small builders. Colours were measured from the two target screens
## (documentation/DESIGN.md), so every screen shares one look.

const INK := Color("131619")
const PANEL := Color(0.075, 0.086, 0.098, 0.80)
const PANEL_SOLID := Color("1b1f25")
const RAISED := Color("262b33")
const LINE := Color(1, 1, 1, 0.13)
const TEXT := Color("f6f4ea")
const MUTED := Color("aeb2ba")
const ICON := Color("cfd1dc")
const BLUE := Color("3f7df5")
const GREEN := Color("86e08f")
const ICE := Color("a4dcf5") ## what everybody shares, and subjects out of reach
const AMBER := Color("ffc266")
const TIERS := {"casual": Color("6fd08c"), "skilled": Color("7db4ff"), "expert": Color("c39bff")} ## how good a bot is
const RED := Color("ff7a72")

const RADIUS := 14
const GAP := 10

static var _fonts := {}
static var _flats := {}


static func font(weight: int) -> Font:
	if not _fonts.has(weight):
		var ts := TextServerManager.get_primary_interface()
		var f := FontVariation.new()
		f.base_font = load("res://assets/fonts/Inter.ttf")
		f.variation_opentype = {ts.name_to_tag("wght"): weight}
		f.opentype_features = {ts.name_to_tag("tnum"): 1}
		_fonts[weight] = f
	return _fonts[weight]


static func label(text: String, size := 16, weight := 500, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func box(color := PANEL, radius := RADIUS, pad_x := 14, pad_y := 9, border := LINE, border_width := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.corner_detail = 6
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	s.border_color = border
	s.set_border_width_all(border_width)
	return s


## A plain filled box, kept between frames because sliders and the clock draw with it.
static func flat(color: Color, radius: int) -> StyleBoxFlat:
	var key := [color, radius]
	if not _flats.has(key):
		if _flats.size() > 96: # glowing colours make new boxes; start over now and then
			_flats.clear()
		_flats[key] = box(color, radius, 0, 0, Color.TRANSPARENT, 0)
	return _flats[key]


static func panel(style: StyleBox = null) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style if style else box())
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func icon(id: String, size := 22.0, color := TEXT) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load("res://assets/icons/%s.svg" % id)
	t.custom_minimum_size = Vector2(size, size)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.modulate = color
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func row(gap := GAP) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", gap)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


static func column(gap := GAP) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", gap)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


static func button(text: String, primary := false, size := 17) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", font(650 if primary else 560))
	b.add_theme_font_size_override("font_size", size)
	var base := BLUE if primary else RAISED
	for state in [["normal", base], ["hover", base.lightened(0.10)], ["pressed", base.darkened(0.12)], ["disabled", Color(base, 0.4)]]:
		b.add_theme_stylebox_override(state[0], box(state[1], 12, 22, 12, Color(1, 1, 1, 0.0 if primary else 0.10)))
	var ring := box(Color.TRANSPARENT, 14, 22, 12, TEXT, 2)
	ring.set_expand_margin_all(3)
	b.add_theme_stylebox_override("focus", ring)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, TEXT)
	b.mouse_entered.connect(func() -> void: Sfx.play("zoom_tick", -14.0))
	b.pressed.connect(func() -> void: Sfx.play("toggle", -8.0))
	return b


## A small square button that shows only an icon. The tooltip carries its name and key.
static func icon_button(id: String, hint: String) -> Button:
	var b := Button.new()
	b.icon = load("res://assets/icons/%s.svg" % id)
	b.expand_icon = true
	b.tooltip_text = hint
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(36, 34)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in [["normal", 0.72], ["hover", 0.92], ["pressed", 1.0], ["disabled", 0.45]]:
		b.add_theme_stylebox_override(state[0], box(Color(INK.lightened(0.08) if state[0] == "hover" else INK, state[1]), 9, 8, 7, Color(1, 1, 1, 0.16)))
	b.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.28))
	return b


## Puts an icon right beside centred text, which Button cannot do on its own.
static func fill_button(b: Button, icon_id: String, text: String, size := 14, weight := 580, icon_size := 17.0) -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := row(8)
	line.add_child(icon(icon_id, icon_size))
	line.add_child(label(text, size, weight))
	center.add_child(line)
	b.add_child(center)
	b.text = ""
	b.draw.connect(func() -> void: center.modulate.a = 0.36 if b.disabled else 1.0)


## Above a group of objectives. Shared ones have two people beside them, individual ones a single
## person, also when the words are folded away.
static func whose(shared: bool) -> HBoxContainer:
	var r := row(8)
	var color := ICE if shared else MUTED
	r.add_child(icon("people" if shared else "person", 16, color))
	r.add_child(label("Shared by everyone" if shared else "Only yours", 13, 620, color))
	return r


## Keycap plus what it does.
static func key_hint(key: String, action: String) -> HBoxContainer:
	var r := row(7)
	var cap := panel(box(Color(1, 1, 1, 0.13), 6, 8, 3, Color(1, 1, 1, 0.20)))
	cap.add_child(label(key, 13, 650))
	r.add_child(cap)
	r.add_child(label(action, 14, 480, MUTED))
	return r


static func pin(c: Control, preset: Control.LayoutPreset, margin := Vector2(24, 20)) -> void:
	c.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH if c.anchor_left == 0.5 else (Control.GROW_DIRECTION_BEGIN if c.anchor_left == 1.0 else Control.GROW_DIRECTION_END)
	c.grow_vertical = Control.GROW_DIRECTION_BOTH if c.anchor_top == 0.5 else (Control.GROW_DIRECTION_BEGIN if c.anchor_top == 1.0 else Control.GROW_DIRECTION_END)
	var dx := margin.x if c.anchor_left == 0.0 else (-margin.x if c.anchor_left == 1.0 else 0.0)
	var dy := margin.y if c.anchor_top == 0.0 else (-margin.y if c.anchor_top == 1.0 else 0.0)
	c.offset_left += dx
	c.offset_right += dx
	c.offset_top += dy
	c.offset_bottom += dy
