class_name ControlsMenu
extends Control
## Change any key. Press a key's button, then the new key. If another action in the same group had
## that key the two swap, so nothing is ever left without one.

signal closed

## Chrome keeps these for itself and a page never sees them.
const TAKEN := [KEY_MASK_CTRL | KEY_W, KEY_MASK_CTRL | KEY_T, KEY_MASK_CTRL | KEY_N, KEY_MASK_CTRL | KEY_TAB, KEY_F11]
## Shift already means "fine step" or "on every photo" for these.
const SHIFT_HAS_A_JOB := ["edit_less", "edit_more", "edit_prev", "edit_next", "edit_paste", "edit_preset_1", "edit_preset_2", "edit_preset_3"]

var _group := "park"
var _waiting := ""
var _buttons := {}
var _tabs := {}
var _grid: GridContainer
var _note: Label


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.04, 0.05, 0.70)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var p := UiKit.panel(UiKit.box(UiKit.PANEL_SOLID, 18, 26, 20))
	center.add_child(p)
	var col := UiKit.column(12)
	p.add_child(col)
	var head := UiKit.row(8)
	var name_label := UiKit.label("Controls", 24, 720)
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(name_label)
	for g: Array in [["park", "In the park"], ["editing", "Editing"]]:
		var b := UiKit.button(g[1], false, 15)
		b.toggle_mode = true
		b.pressed.connect(func() -> void: _show_group(g[0]))
		head.add_child(b)
		_tabs[g[0]] = b
	col.add_child(head)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 36)
	_grid.add_theme_constant_override("v_separation", 5)
	_grid.custom_minimum_size = Vector2(800, 13 * 36)
	col.add_child(_grid)
	_note = UiKit.label("", 14, 500, UiKit.MUTED)
	col.add_child(_note)
	var foot := UiKit.row(10)
	var back := UiKit.button("Done", true)
	back.pressed.connect(close)
	var again := UiKit.button("Back to original keys")
	again.pressed.connect(func() -> void:
		Settings.reset_keys()
		_show_group(_group)
		_note.text = "All keys are back to how they came.")
	for b: Button in [back, again]:
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		foot.add_child(b)
	col.add_child(foot)


func open() -> void:
	visible = true
	_show_group(_group)


func close() -> void:
	_waiting = ""
	visible = false
	closed.emit()


func _show_group(id: String) -> void:
	_group = id
	_waiting = ""
	for g: String in _tabs:
		_tabs[g].set_pressed_no_signal(g == id)
		_tabs[g].add_theme_stylebox_override("pressed", UiKit.box(UiKit.BLUE, 12, 22, 12, Color.TRANSPARENT))
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_buttons.clear()
	var list: Array = Settings.KEYS[id]
	var rows := ceili(list.size() / 2.0)
	for r in rows: # read down each column, not across
		for k: int in [r, r + rows]:
			_grid.add_child(_line(list[k]) if k < list.size() else Control.new())
	_note.text = "Right click, left click and the wheel also work the camera." if id == "park" else "Hold Shift with less or more for fine steps, and with a preset or paste to change every photo."


func _line(k: Array) -> Control:
	var r := UiKit.row(10)
	r.size_flags_horizontal = SIZE_EXPAND_FILL
	r.custom_minimum_size.y = 31
	var l := UiKit.label(k[1], 15, 480)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	r.add_child(l)
	var b := UiKit.button(" / ".join(Settings.keys_of(k[0]).map(func(c: int) -> String: return Settings.key_name(c))), false, 14)
	b.custom_minimum_size = Vector2(150, 31)
	for state in ["normal", "hover", "pressed", "focus"]:
		var s := (b.get_theme_stylebox(state) as StyleBoxFlat).duplicate() as StyleBoxFlat
		s.set_corner_radius_all(8)
		s.content_margin_top = 4
		s.content_margin_bottom = 4
		s.content_margin_left = 8
		s.content_margin_right = 8
		b.add_theme_stylebox_override(state, s)
	b.pressed.connect(func() -> void: _wait_for(k[0], k[1]))
	r.add_child(b)
	_buttons[k[0]] = b
	return r


func _wait_for(action: String, caption: String) -> void:
	_show_group(_group)
	_waiting = action
	_buttons[action].text = "Press a key"
	_buttons[action].add_theme_stylebox_override("normal", UiKit.box(UiKit.BLUE, 8, 8, 4, Color.TRANSPARENT))
	_buttons[action].grab_focus()
	_note.text = "New key for \"%s\". Esc keeps the old one." % caption


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or event.is_echo():
		return
	var e := event as InputEventKey
	if _waiting == "":
		if e.pressed and e.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close()
		return
	get_viewport().set_input_as_handled()
	var modifier := e.physical_keycode in [KEY_CTRL, KEY_SHIFT, KEY_ALT, KEY_META]
	if e.pressed == modifier: # Ctrl alone counts when it is let go, so Ctrl+K can still be typed
		return
	if e.physical_keycode == KEY_ESCAPE:
		_show_group(_group)
		return
	var code := Settings.code_of(e)
	if _group == "park" or modifier:
		code &= KEY_CODE_MASK
	if _waiting in SHIFT_HAS_A_JOB:
		code &= ~KEY_MASK_SHIFT
	if code in TAKEN or e.physical_keycode == KEY_META:
		_note.text = "The browser keeps %s for itself. Try another key." % Settings.key_name(code)
		return
	var swapped := Settings.rebind(_waiting, code)
	Sfx.play("select", -5.0)
	_show_group(_group)
	if swapped != "":
		_note.text = "\"%s\" had that key, so the two swapped." % swapped
