class_name ThemeIntro
extends Control
## The theme of a match, before its countdown: what it is about and the five objectives. Alone, the
## player starts when ready; online the countdown comes at the server's moment. It names no places,
## because finding them is part of the match. The park is not drawn behind it.

signal start
signal back

var _picture := TextureRect.new()
var _title: Label
var _line: Label
var _about: Label
var _tip: Label
var _facts: Label
var _heading: Label
var _list: VBoxContainer
var _button: Button
var _leave: Button
var _wait: Label
var _alone := true


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var dark := ColorRect.new()
	dark.color = Backdrop.DEEP
	dark.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(dark)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_picture)
	_picture.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_shade(Vector2(0, 0), Vector2(1, 0), 0.86)) # dark where the words are
	add_child(_shade(Vector2(0, 1), Vector2(0, 0.35), 0.80))

	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 56 if side in ["left", "right"] else 44)
	add_child(pad)
	var page := UiKit.column(20)
	pad.add_child(page)
	var top := UiKit.row(26)
	top.add_child(Brand.mark(44))
	top.add_child(Brand.wide("SNAPSHOT", 21, 460, 0.36))
	page.add_child(top)

	var both := UiKit.row(48)
	both.size_flags_vertical = SIZE_EXPAND_FILL
	page.add_child(both)
	var words := UiKit.column(12)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	both.add_child(words)
	_title = Brand.wide("", 42, 660, 0.06)
	words.add_child(_title)
	_line = _wrapped(21, 460, Color("eceded"))
	words.add_child(_line)
	_about = _wrapped(16, 560, UiKit.AMBER)
	words.add_child(_about)
	var tip := UiKit.row(14)
	tip.add_child(UiKit.icon("bulb", 26, Color("d8dadd")))
	_tip = _wrapped(16, 460, Color("d8dadd"))
	_tip.size_flags_horizontal = SIZE_EXPAND_FILL
	tip.add_child(_tip)
	words.add_child(tip)

	var panel := UiKit.panel(UiKit.box(Color(UiKit.PANEL_SOLID, 0.90), 16, 24, 20))
	panel.custom_minimum_size.x = 420
	panel.size_flags_vertical = SIZE_SHRINK_CENTER
	both.add_child(panel)
	var col := UiKit.column(12)
	panel.add_child(col)
	_heading = UiKit.label("", 20, 680)
	col.add_child(_heading)
	_list = UiKit.column(9)
	col.add_child(_list)

	var foot := UiKit.row(14)
	_facts = UiKit.label("", 16, 480, Color("d8dadd"))
	_facts.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(_facts)
	_wait = UiKit.label("", 22, 640)
	foot.add_child(_wait)
	_leave = UiKit.button("Back", false, 17)
	_leave.pressed.connect(func() -> void: back.emit())
	foot.add_child(_leave)
	_button = UiKit.button("Start", true, 19)
	_button.custom_minimum_size.x = 170
	_button.pressed.connect(func() -> void: start.emit())
	foot.add_child(_button)
	page.add_child(foot)
	visibility_changed.connect(func() -> void:
		if not visible:
			_picture.texture = null) # it takes no memory during the match


static func _wrapped(size: int, weight: int, color: Color) -> Label:
	var l := UiKit.label("", size, weight, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func _shade(from: Vector2, to: Vector2, strength: float) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(Backdrop.DEEP, strength))
	g.set_color(1, Color(Backdrop.DEEP, 0.0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_from = from
	t.fill_to = to
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.mouse_filter = MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return r


func open(t: MatchTheme, objectives: Array[Objective], config: MatchConfig, alone: bool) -> void:
	_alone = alone
	_picture.texture = load(t.picture) if ResourceLoader.exists(t.picture) else null
	_title.text = t.title.to_upper()
	_line.text = t.line
	_about.text = "   ·   ".join(t.direction)
	_tip.text = t.concepts.pick_random()
	_facts.text = "%s   ·   %s photography, %s editing" % [MapInfo.named(t.map).title, MatchConfig.clock_text(config.photo_seconds), MatchConfig.clock_text(config.edit_seconds)]
	_heading.text = "Your five objectives"
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var last: Variant = null if objectives.any(func(o: Objective) -> bool: return o.shared) else false
	for o in objectives:
		if o.shared != last:
			last = o.shared
			_list.add_child(UiKit.whose(o.shared))
		var r := UiKit.row(12)
		r.add_child(UiKit.icon(o.icon, 24))
		r.add_child(UiKit.label(o.title, 17, 540))
		_list.add_child(r)
	_button.visible = alone
	_leave.visible = alone
	_wait.visible = not alone
	_wait.text = ""
	visible = true
	if alone:
		_button.grab_focus()
	modulate.a = 1.0 if Settings.reduced_effects else 0.0
	if modulate.a < 1.0:
		create_tween().tween_property(self, "modulate:a", 1.0, 0.25)


## `left` are the seconds until the countdown of an online match.
func tick(left: float) -> void:
	if not _alone:
		_wait.text = "Starts in %d" % maxi(ceili(left), 1)


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		back.emit()
