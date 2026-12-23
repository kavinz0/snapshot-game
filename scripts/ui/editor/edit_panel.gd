class_name EditPanel
extends PanelContainer
## The right side of the editor: Adjustments, Presets and Tools. It only reports what the player
## asks for; EditScreen decides and then calls sync().

signal adjusted(id: String, value: float)
signal settled ## a drag or click ended
signal preset_used(slot: int, to_all: bool)
signal preset_saved(slot: int)
signal aspect_chosen(shape: float)
signal size_chosen(share: float)
signal angle_chosen(degrees: float)
signal crop_cleared
signal tab_changed

const TABS := [["Adjustments", "sliders"], ["Presets", "sparkles"], ["Tools", "crop"]]

var tab := 0
var sliders := {} ## adjustment id -> EditSlider

var _tab_buttons: Array[Button] = []
var _pages: Array[Control] = []
var _chosen := [0, 0, 0] ## selected row on each tab
var _rows: Array = [[], [], []]
var _preset_cards: Array[PhotoCard] = []
var _preset_buttons: Array[Button] = []
var _aspects: Array[Button] = []
var _size: EditSlider
var _angle: EditSlider
var _clear: Button


func _init() -> void:
	add_theme_stylebox_override("panel", UiKit.box(Color("15181d"), 14, 6, 6, Color(1, 1, 1, 0.10)))


func _ready() -> void:
	var col := UiKit.column(6)
	add_child(col)
	var tabs := UiKit.row(4)
	col.add_child(tabs)
	for i in TABS.size():
		var b := Button.new()
		UiKit.fill_button(b, TABS[i][1], TABS[i][0], 15, 580, 20.0)
		b.focus_mode = FOCUS_NONE
		b.custom_minimum_size.y = 48
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio = 1.28 if i == 0 else 1.0
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.pressed.connect(func() -> void: open_tab(i))
		tabs.add_child(b)
		_tab_buttons.append(b)
	for page: Control in [_adjustments(), _presets(), _tools()]:
		page.size_flags_vertical = SIZE_EXPAND_FILL
		col.add_child(page)
		_pages.append(page)
	open_tab(0, true)


func open_tab(i: int, quiet := false) -> void:
	tab = posmod(i, TABS.size())
	for k in TABS.size():
		var on := k == tab
		_pages[k].visible = on
		for state in ["normal", "hover", "pressed"]:
			var s := UiKit.box(Color("272a35") if on else (Color(1, 1, 1, 0.05) if state == "hover" else Color.TRANSPARENT), 9, 8, 6, UiKit.BLUE if on else Color.TRANSPARENT, 0)
			s.border_width_bottom = 4 if on else 0
			s.corner_radius_bottom_left = 4 if on else 9
			s.corner_radius_bottom_right = 4 if on else 9
			_tab_buttons[k].add_theme_stylebox_override(state, s)
		_tab_buttons[k].modulate = Color.WHITE if on else Color(1, 1, 1, 0.78)
	if not quiet:
		Sfx.play("select", -8.0)
		settled.emit()
		tab_changed.emit()


## The preset workshop only edits looks, so it hides the other tabs.
func only_adjustments(on: bool) -> void:
	_tab_buttons[1].visible = not on
	_tab_buttons[2].visible = not on
	open_tab(0, true)


# --- pages ----------------------------------------------------------------------------------

func _row(page: int, s: EditSlider) -> EditSlider:
	var index: int = _rows[page].size()
	_rows[page].append(s)
	s.picked.connect(func() -> void: choose(index))
	s.released.connect(func() -> void: settled.emit())
	s.chosen = index == 0
	return s


func _adjustments() -> Control:
	var col := UiKit.column(0)
	for id: String in PhotoEdit.ADJUSTMENTS:
		var s := _row(0, EditSlider.for_adjustment(id))
		s.moved.connect(func(v: float) -> void: adjusted.emit(id, v))
		sliders[id] = s
		col.add_child(s)
	return col


func _small_button(text: String, icon: String) -> Button:
	var b := UiKit.button("", false, 14)
	b.focus_mode = FOCUS_NONE
	b.custom_minimum_size.y = 38
	UiKit.fill_button(b, icon, text, 14, 560, 16.0)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled"]:
		var s := (b.get_theme_stylebox(state) as StyleBoxFlat).duplicate() as StyleBoxFlat
		s.set_corner_radius_all(9)
		s.content_margin_left = 8
		s.content_margin_right = 8
		s.content_margin_top = 8
		s.content_margin_bottom = 8
		b.add_theme_stylebox_override(state, s)
	return b


func _presets() -> Control:
	var col := UiKit.column(10)
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 8)
	pad.add_child(col)
	for i in 3:
		var line := UiKit.row(12)
		line.size_flags_vertical = SIZE_EXPAND_FILL
		var card := PhotoCard.new(104)
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		card.size_flags_stretch_ratio = 1.25
		card.pressed.connect(func() -> void: preset_used.emit(i, false))
		_preset_cards.append(card)
		line.add_child(card)
		var side := UiKit.column(8)
		side.alignment = BoxContainer.ALIGNMENT_CENTER
		side.size_flags_horizontal = SIZE_EXPAND_FILL
		var all := _small_button("Use on all", "all")
		all.pressed.connect(func() -> void: preset_used.emit(i, true))
		side.add_child(all)
		var keep := _small_button("Save look here", "save")
		keep.tooltip_text = "Replaces this preset with the sliders as they are now"
		keep.pressed.connect(func() -> void: preset_saved.emit(i))
		side.add_child(keep)
		_preset_buttons.append_array([all, keep])
		line.add_child(side)
		col.add_child(line)
	return pad


func _tools() -> Control:
	var col := UiKit.column(8)
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 8)
	pad.add_child(col)
	col.add_child(UiKit.label("Crop shape", 15, 540))
	var shapes := UiKit.row(6)
	for a: Array in PhotoEdit.ASPECTS:
		var b := Button.new()
		b.text = a[0]
		b.focus_mode = FOCUS_NONE
		b.toggle_mode = true
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio = 1.5 if a[0] == "Original" else 1.0
		b.custom_minimum_size.y = 38
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.add_theme_font_override("font", UiKit.font(560))
		b.add_theme_font_size_override("font_size", 14)
		for state: Array in [["normal", UiKit.RAISED], ["hover", UiKit.RAISED.lightened(0.10)], ["pressed", UiKit.BLUE], ["hover_pressed", UiKit.BLUE], ["disabled", Color(UiKit.RAISED, 0.4)]]:
			b.add_theme_stylebox_override(state[0], UiKit.box(state[1], 9, 6, 6, Color(1, 1, 1, 0.10)))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(c, UiKit.TEXT)
		b.pressed.connect(func() -> void: aspect_chosen.emit(a[1]))
		_aspects.append(b)
		shapes.add_child(b)
	col.add_child(shapes)
	_size = _row(2, _tool_slider("Crop size", "size", 25.0, 100.0, 5.0, 1.0, func(v: float) -> String: return "%d%%" % roundi(v)))
	_size.moved.connect(func(v: float) -> void: size_chosen.emit(v / 100.0))
	col.add_child(_size)
	_angle = _row(2, _tool_slider("Rotation", "rotate", -PhotoEdit.MAX_ANGLE, PhotoEdit.MAX_ANGLE, 1.0, 0.5, func(v: float) -> String: return "0°" if v == 0.0 else PhotoEdit.signed("%+.1f°" % v)))
	_angle.moved.connect(func(v: float) -> void: angle_chosen.emit(v))
	col.add_child(_angle)
	var help := UiKit.label("Drag a corner of the frame to crop, or drag inside it to move it. Rotating trims the empty corners for you.", 14, 460, UiKit.MUTED)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_constant_override("line_spacing", 4)
	col.add_child(help)
	var gap := Control.new()
	gap.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(gap)
	_clear = _small_button("Undo crop and rotation", "reset")
	_clear.pressed.connect(func() -> void: crop_cleared.emit())
	col.add_child(_clear)
	return pad


func _tool_slider(caption: String, icon: String, lo: float, hi: float, step: float, fine: float, show_value: Callable) -> EditSlider:
	var s := EditSlider.new()
	s.caption = caption
	s.icon = load("res://assets/icons/%s.svg" % icon)
	s.lowest = lo
	s.highest = hi
	s.step = step
	s.fine = fine
	s.show_value = show_value
	s.custom_minimum_size.y = 44
	s.size_flags_vertical = SIZE_FILL
	return s


# --- keyboard -------------------------------------------------------------------------------

func choose(index: int) -> void:
	var rows: Array = _rows[tab]
	if rows.is_empty():
		return
	_chosen[tab] = posmod(index, rows.size())
	for k in rows.size():
		rows[k].chosen = k == _chosen[tab]


func move_choice(by: int) -> void:
	settled.emit()
	choose(_chosen[tab] + by)
	if not _rows[tab].is_empty():
		Sfx.play("zoom_tick", -14.0)


func nudge(direction: int, small: bool) -> void:
	if not _rows[tab].is_empty():
		_rows[tab][_chosen[tab]].nudge(direction, small)


# --- showing the current photo --------------------------------------------------------------

func sync(edit: PhotoEdit, can_edit: bool) -> void:
	for id: String in sliders:
		sliders[id].enabled = can_edit
		sliders[id].follow(edit.value(id))
	_size.enabled = can_edit
	_size.follow(roundf(edit.crop_size() * 100.0))
	_angle.enabled = can_edit
	_angle.follow(edit.angle)
	for i in _aspects.size():
		_aspects[i].disabled = not can_edit
		_aspects[i].set_pressed_no_signal(is_equal_approx(PhotoEdit.ASPECTS[i][1], edit.aspect))
	_clear.disabled = not can_edit or not (edit.has_crop() or edit.aspect != PhotoEdit.SOURCE_ASPECT)
	for b in _preset_buttons:
		b.disabled = not can_edit
	for i in _preset_cards.size():
		_preset_cards[i].disabled = not can_edit
		_preset_cards[i].chosen = can_edit and edit.same_look(Settings.presets[i].look)


func show_presets(photo: Photo) -> void:
	for i in _preset_cards.size():
		var e := PhotoEdit.new()
		e.set_look(Settings.presets[i].look)
		_preset_cards[i].show_photo(photo, e)
		_preset_cards[i].caption = Settings.presets[i].name
