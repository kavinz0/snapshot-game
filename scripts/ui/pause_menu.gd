class_name PauseMenu
extends Control
## Pause and settings. Every control applies immediately and is saved.

signal resume
signal restart
signal quit_to_title
signal forget_entries ## delete every photo this player entered for judging
signal forget_rank ## delete rank and ranked matches

var _heading: Label
var _round_buttons: Array[Control] = []
var _resume: Button
var _restart: Button
var _leave: Button
var _graphics_note: Label
var _controls := ControlsMenu.new()
var _entries := DeleteLine.new()
var _entries_text := _entries.text
var _entries_button := _entries.button
var _rank := DeleteLine.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.04, 0.05, 0.62)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var p := UiKit.panel(UiKit.box(UiKit.PANEL_SOLID, 18, 28, 24))
	p.custom_minimum_size.x = 600
	center.add_child(p)
	var col := UiKit.column(9)
	p.add_child(col)
	_heading = UiKit.label("Paused", 26, 720)
	col.add_child(_heading)
	_slider(col, "Mouse sensitivity", 0.2, 3.0, Settings.mouse_sensitivity, func(v: float) -> String: return "%.2f" % v, func(v: float) -> void: Settings.mouse_sensitivity = v)
	_slider(col, "Volume", 0.0, 1.0, Settings.volume, func(v: float) -> String: return "%d%%" % roundi(v * 100), func(v: float) -> void: Settings.volume = v)
	_slider(col, "Effects volume", 0.0, 1.0, Settings.effects_volume, func(v: float) -> String: return "%d%%" % roundi(v * 100), func(v: float) -> void: Settings.effects_volume = v)
	_slider(col, "Music and park volume", 0.0, 1.0, Settings.music_volume, func(v: float) -> String: return "%d%%" % roundi(v * 100), func(v: float) -> void: Settings.music_volume = v)
	_choice(col)
	var switches := GridContainer.new()
	switches.columns = 2
	switches.add_theme_constant_override("h_separation", 34)
	switches.add_theme_constant_override("v_separation", 6)
	col.add_child(switches)
	_toggle(switches, "Invert vertical look", Settings.invert_y, func(v: bool) -> void: Settings.invert_y = v)
	_steps(switches, "Camera movement", {"Full": 1.0, "Half": 0.5, "Off": 0.0}, Settings.camera_motion, func(v: float) -> void: Settings.camera_motion = v)
	_toggle(switches, "Reduced motion", Settings.reduced_effects, func(v: bool) -> void: Settings.reduced_effects = v)
	_toggle(switches, "Softer disruption", Settings.soft_flash, func(v: bool) -> void: Settings.soft_flash = v)
	_toggle(switches, "Fullscreen", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN, func(v: bool) -> void: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if v else DisplayServer.WINDOW_MODE_WINDOWED))
	var keys := _line(switches, "Keys")
	var change := UiKit.button("Change keys", false, 15)
	change.pressed.connect(func() -> void: _controls.open())
	keys.add_child(change)
	_entries.really.connect(func() -> void: forget_entries.emit())
	col.add_child(_entries)
	_rank.really.connect(func() -> void: forget_rank.emit())
	col.add_child(_rank)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	col.add_child(gap)
	_resume = UiKit.button("Resume", true)
	_resume.pressed.connect(func() -> void: resume.emit())
	col.add_child(_resume)
	var line := UiKit.row(10)
	for spec: Array in [["Restart round", restart], ["Leave to menu", quit_to_title]]:
		var b := UiKit.button(spec[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: (spec[1] as Signal).emit())
		if spec[1] == restart:
			_restart = b
		else:
			_leave = b
		line.add_child(b)
	_round_buttons.append(line)
	col.add_child(line)
	add_child(_controls)
	_controls.closed.connect(func() -> void: change.grab_focus())


## `live`: a match with others goes on behind this menu, `ranked`: one that counts.
func open(in_round: bool, live := false, ranked := false) -> void:
	_heading.text = ("The match goes on" if live else "Paused") if in_round else "Settings"
	_restart.visible = not live
	_leave.text = ("Leave and come last" if ranked else "Leave the match") if live else "Leave to menu"
	_resume.text = "Resume" if in_round else "Done"
	for b in _round_buttons:
		b.visible = in_round
	_note()
	_entries.offer("Photos you entered for judging", Settings.entry_code != "")
	_rank.offer("Your rank and ranked matches", Settings.rank_code != "" and not ranked) # the server would refuse
	visible = true
	_resume.grab_focus.call_deferred()


## What the match server answered.
func entries_gone(done: bool) -> void:
	_tell(_entries, done, "Your entered photos are deleted" if done else "That did not work. Please try again")


func rank_gone(why: String) -> void:
	_tell(_rank, why == "", {"": "Your rank and matches are deleted", "in a match": "Not during a ranked match. Try again after it"}.get(why, "That did not work. Please try again"))


func _tell(line: DeleteLine, done: bool, what: String) -> void:
	if done and is_visible_in_tree():
		_resume.grab_focus() # its button is about to go
	line.tell(what, done)


func _unhandled_input(event: InputEvent) -> void:
	if visible and not _controls.visible and event.is_action_pressed("pause"):
		resume.emit()
		get_viewport().set_input_as_handled()


func _line(col: Container, caption: String) -> HBoxContainer:
	var r := UiKit.row(14)
	r.custom_minimum_size.y = 32
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l := UiKit.label(caption, 16, 480)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(l)
	col.add_child(r)
	return r


func _slider(col: Container, caption: String, lo: float, hi: float, value: float, show_value: Callable, apply: Callable) -> void:
	var r := _line(col, caption)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01
	s.value = value
	s.custom_minimum_size.x = 210
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.add_theme_stylebox_override("slider", UiKit.box(Color(1, 1, 1, 0.16), 3, 0, 3, Color.TRANSPARENT, 0))
	for area in ["grabber_area", "grabber_area_highlight"]:
		s.add_theme_stylebox_override(area, UiKit.box(UiKit.BLUE, 3, 0, 3, Color.TRANSPARENT, 0))
	var out := UiKit.label(show_value.call(value), 15, 620)
	out.custom_minimum_size.x = 48
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(v: float) -> void:
		out.text = show_value.call(v)
		apply.call(v)
		Settings.changed.emit())
	s.drag_ended.connect(func(_c: bool) -> void: Settings.save())
	r.add_child(s)
	r.add_child(out)


func _toggle(col: Container, caption: String, value: bool, apply: Callable) -> void:
	var r := _line(col, caption)
	var b := UiKit.button("On" if value else "Off", false, 15)
	b.toggle_mode = true
	b.button_pressed = value
	b.custom_minimum_size.x = 84
	b.toggled.connect(func(v: bool) -> void:
		b.text = "On" if v else "Off"
		apply.call(v)
		Settings.save())
	r.add_child(b)


## One button that goes round a few values.
func _steps(col: Container, caption: String, values: Dictionary, value: float, apply: Callable) -> void:
	var r := _line(col, caption)
	var names := values.keys()
	var b := UiKit.button("", false, 15)
	b.text = names[maxi(values.values().find(value), 0)]
	b.custom_minimum_size.x = 84
	b.pressed.connect(func() -> void:
		b.text = names[(names.find(b.text) + 1) % names.size()]
		apply.call(values[b.text])
		Settings.save())
	r.add_child(b)


func _choice(col: Container) -> void:
	var r := _line(col, "Graphics")
	var group := ButtonGroup.new()
	var box := UiKit.row(4)
	for id: String in ["auto", "performance", "balanced", "quality"]:
		var b := UiKit.button({"auto": "Auto", "performance": "Low", "balanced": "Medium", "quality": "High"}[id], false, 14)
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, UiKit.box(UiKit.BLUE if state == "pressed" else UiKit.RAISED, 9, 12, 7, Color(1, 1, 1, 0.1)))
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = Settings.graphics_profile == id
		b.pressed.connect(func() -> void:
			Graphics.choose(id)
			_note())
		box.add_child(b)
	r.add_child(box)
	_graphics_note = UiKit.label("", 13, 460, UiKit.MUTED)
	col.add_child(_graphics_note)


func _note() -> void:
	var s := Graphics.internal_size()
	_graphics_note.text = "3D drawn at %d × %d. Photos are the same size on every setting." % [s.x, s.y]
