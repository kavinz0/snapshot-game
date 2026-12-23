class_name TitleScreen
extends Control
## Opening screen over the live park.

signal play
signal play_online
signal open_settings
signal open_presets

var _hints: HFlowContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.05, 0.06, 0.08, 0.80))
	g.set_color(1, Color(0.05, 0.06, 0.08, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_to = Vector2(0.62, 0)
	tex.width = 128
	tex.height = 4
	shade.texture = tex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var foot := shade.duplicate() as TextureRect # keeps the key hints readable over bright grass
	var up := tex.duplicate() as GradientTexture2D
	up.fill_from = Vector2(0, 1)
	up.fill_to = Vector2(0, 0)
	up.width = 4
	up.height = 64
	foot.texture = up
	add_child(foot)
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -190

	var col := UiKit.column(16)
	var brand := UiKit.row(18)
	var mark := UiKit.icon("camera", 58)
	mark.texture = load("res://assets/icons/aperture.svg")
	brand.add_child(mark)
	var word := UiKit.label("SNAPSHOT", 60, 700)
	var wide := (UiKit.font(700) as FontVariation).duplicate() as FontVariation
	wide.spacing_glyph = 7
	word.add_theme_font_override("font", wide)
	brand.add_child(word)
	col.add_child(brand)
	var pitch := UiKit.label("%d seconds. Five photographs. One park." % MatchConfig.named().photo_seconds, 21, 460, UiKit.TEXT)
	col.add_child(pitch)
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	col.add_child(gap)
	var buttons := UiKit.row(12)
	var go := UiKit.button("Play online", true, 19)
	go.pressed.connect(func() -> void: play_online.emit())
	buttons.add_child(go)
	var solo := UiKit.button("Play solo round", false, 19)
	solo.pressed.connect(func() -> void: play.emit())
	buttons.add_child(solo)
	var presets := UiKit.button("Presets", false, 19)
	presets.pressed.connect(func() -> void: open_presets.emit())
	buttons.add_child(presets)
	var settings := UiKit.button("Settings", false, 19)
	settings.pressed.connect(func() -> void: open_settings.emit())
	buttons.add_child(settings)
	col.add_child(buttons)
	add_child(col)
	UiKit.pin(col, Control.PRESET_CENTER_LEFT, Vector2(72, -20))

	var keys := HFlowContainer.new()
	keys.add_theme_constant_override("h_separation", 22)
	keys.add_theme_constant_override("v_separation", 10)
	_hints = keys
	_show_keys()
	Settings.changed.connect(_show_keys)
	add_child(keys)
	keys.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	keys.offset_left = 72
	keys.offset_right = -72
	keys.offset_top = -96
	keys.offset_bottom = -26
	go.grab_focus.call_deferred()


func _show_keys() -> void:
	for c in _hints.get_children():
		_hints.remove_child(c)
		c.queue_free()
	var k := Settings.key_label
	var walk := "".join(["move_forward", "move_left", "move_back", "move_right"].map(k))
	for h in [[walk, "Move"], [k.call("sprint"), "Sprint"], [k.call("jump"), "Jump, vault"], [k.call("crouch"), "Crouch, slide"], ["Right click", "Raise camera"], ["Left click", "Take photo"], ["Wheel", "Zoom"], [k.call("focus"), "Focus, hold for manual"], [k.call("flash"), "Flash"], [k.call("grid"), "Grid"], [k.call("lens_reset"), "Reset lens"], [k.call("photo_roll"), "Photos so far"], ["%s %s" % [k.call("use_1"), k.call("use_2")], "Use power-ups"], [k.call("target"), "Disrupt a player"]]:
		_hints.add_child(UiKit.key_hint(h[0], h[1]))
