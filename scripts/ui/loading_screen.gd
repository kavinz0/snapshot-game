class_name LoadingScreen
extends Control
## Covers every way into a map. The bar shows finished pieces of real work, never time that passed.

signal back
signal retry

var busy := false ## a map is being loaded
var failed := false

var _backdrop: Backdrop
var _title: Label
var _line: Label
var _facts: VBoxContainer
var _bar := Control.new()
var _percent: Label
var _stage: Label
var _tip: Label
var _tip_row: Control
var _choice: HBoxContainer
var _loader: StepLoader
var _shown := 0.0
var _fade: Tween


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var dark := ColorRect.new()
	dark.color = Backdrop.DEEP
	dark.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(dark)
	_backdrop = Backdrop.new()
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_backdrop.shade("left", 0.80)
	_backdrop.shade("low", 0.80)

	var top := UiKit.column(12)
	var name_row := UiKit.row(26)
	name_row.add_child(Brand.mark(44))
	name_row.add_child(Brand.wide("SNAPSHOT", 21, 460, 0.36))
	top.add_child(name_row)
	var what := UiKit.row(18)
	what.add_child(Brand.wide("WORLD INITIALIZATION", 11, 520, 0.22, Color("d8dadd")))
	what.add_child(_rule(190))
	top.add_child(what)
	add_child(top)
	UiKit.pin(top, PRESET_TOP_LEFT, Vector2(44, 34))

	var about := UiKit.column(10)
	var icon := UiKit.icon("picture", 56, Color("b9bcc0"))
	icon.size_flags_horizontal = SIZE_SHRINK_BEGIN
	about.add_child(icon)
	_title = Brand.wide("", 40, 640, 0.07)
	about.add_child(_title)
	_line = UiKit.label("", 20, 440, Color("eceded"))
	about.add_child(_line)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	about.add_child(gap)
	_facts = UiKit.column(7)
	about.add_child(_facts)
	add_child(about)
	UiKit.pin(about, PRESET_CENTER_LEFT, Vector2(64, -26))

	var foot := UiKit.column(10)
	var line := UiKit.row(24)
	_bar.custom_minimum_size.y = 8
	_bar.size_flags_horizontal = SIZE_EXPAND_FILL
	_bar.size_flags_vertical = SIZE_SHRINK_CENTER
	_bar.draw.connect(_draw_bar)
	line.add_child(_bar)
	_percent = UiKit.label("", 26, 520)
	_percent.custom_minimum_size.x = 76
	line.add_child(_percent)
	foot.add_child(line)
	_stage = UiKit.label("", 16, 460, Color("c9ccd0"))
	foot.add_child(_stage)
	_choice = UiKit.row(12)
	var again := UiKit.button("Try again", true, 16)
	again.pressed.connect(func() -> void: retry.emit())
	_choice.add_child(again)
	var menu := UiKit.button("Back to the menu", false, 16)
	menu.pressed.connect(func() -> void: back.emit())
	_choice.add_child(menu)
	foot.add_child(_choice)
	_tip_row = UiKit.row(20)
	_tip_row.add_child(UiKit.icon("bulb", 34, Color("d8dadd")))
	var post := ColorRect.new()
	post.color = Color(1, 1, 1, 0.35)
	post.custom_minimum_size = Vector2(1, 38)
	post.size_flags_vertical = SIZE_SHRINK_CENTER
	_tip_row.add_child(post)
	var words := UiKit.column(3)
	words.add_child(Brand.wide("PHOTOGRAPHY TIP", 11, 600, 0.20))
	_tip = UiKit.label("", 16, 440, Color("d8dadd"))
	words.add_child(_tip)
	_tip_row.add_child(words)
	var space := MarginContainer.new()
	space.add_theme_constant_override("margin_top", 14)
	space.add_child(_tip_row)
	foot.add_child(space)
	add_child(foot)
	foot.set_anchors_preset(PRESET_BOTTOM_WIDE)
	foot.offset_left = 64
	foot.offset_right = -56
	foot.offset_top = -34
	foot.offset_bottom = -34
	foot.grow_vertical = GROW_DIRECTION_BEGIN


static func _rule(width: float) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(1, 1, 1, 0.35)
	r.custom_minimum_size = Vector2(width, 1)
	r.size_flags_vertical = SIZE_SHRINK_CENTER
	r.mouse_filter = MOUSE_FILTER_IGNORE
	return r


func open(map: MapInfo, loader: StepLoader) -> void:
	busy = true
	failed = false
	_loader = loader
	_shown = 0.0
	_backdrop.show_map(map)
	_title.text = map.title.to_upper()
	_line.text = map.line
	for c in _facts.get_children():
		_facts.remove_child(c)
		c.queue_free()
	for f: Array in [["tree", "Environment: " + map.environment], ["sun", "Time: " + map.time], ["cloud", "Weather: " + map.weather]]:
		var r := UiKit.row(20)
		r.add_child(UiKit.icon(f[0], 22, Color("c4c7cb")))
		r.add_child(UiKit.label(f[1], 15, 460, Color("d8dadd")))
		_facts.add_child(r)
	_tip.text = map.next_tip()
	_tip_row.visible = true
	_choice.visible = false
	_stage.text = "Preparing"
	_stage.add_theme_color_override("font_color", Color("c9ccd0"))
	_percent.text = "0%"
	mouse_filter = MOUSE_FILTER_STOP
	if _fade:
		_fade.kill()
	visible = true
	modulate.a = 0.0 if not Settings.reduced_effects else 1.0
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 1.0, 0.2)


func stage() -> String:
	return _loader.stage if _loader else ""


func _process(delta: float) -> void:
	if not visible or _loader == null:
		return
	var goal := _loader.share()
	if _shown != goal:
		_shown = move_toward(_shown, goal, maxf(delta * 2.5, (goal - _shown) * 0.30))
		_percent.text = "%d%%" % int(_shown * 100.0)
		_bar.queue_redraw()
	if busy and _loader.stage != "" and _stage.text != _loader.stage + "...":
		_stage.text = _loader.stage + "..."


func _draw_bar() -> void:
	_bar.draw_style_box(UiKit.flat(Color(1, 1, 1, 0.26), 4), Rect2(Vector2.ZERO, _bar.size))
	if _shown > 0.005:
		_bar.draw_style_box(UiKit.flat(Color.WHITE, 4), Rect2(0, 0, _bar.size.x * _shown, _bar.size.y))


func fail(why: String) -> void:
	busy = false
	failed = true
	_stage.text = "The map could not be loaded: %s." % why
	_stage.add_theme_color_override("font_color", UiKit.RED)
	_tip_row.visible = false
	_choice.visible = true
	(_choice.get_child(0) as Button).grab_focus()


## Nothing is held back to keep this screen up longer: it fades while the map is already running.
func leave() -> void:
	busy = false
	_loader = null
	_shown = 1.0
	_percent.text = "100%"
	_bar.queue_redraw()
	mouse_filter = MOUSE_FILTER_IGNORE
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 0.0, 0.35)
	_fade.tween_callback(func() -> void: visible = false)
