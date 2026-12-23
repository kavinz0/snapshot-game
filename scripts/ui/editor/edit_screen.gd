class_name EditScreen
extends Control
## The editing phase, laid out after target picture 14. It shows an EditSession and turns clicks
## and keys into calls on it. The same screen, without a clock, is the preset workshop.

signal submit_pressed
signal pause_wanted
signal workshop_closed

const FOOTER := 126.0
const KEY_RUN := 0.6 ## key presses closer together than this undo as one step

var session: EditSession
var workshop := false
var slot := 0 ## preset being edited in the workshop

var stage := EditStage.new()
var panel := EditPanel.new()
var inventory := PhotoInventory.new()
var clock := EditClock.new()

var _titles: Array[String] = []
var _objectives: Array[Objective] = []
var _original := false
var _heading: Label
var _subject: Label
var _pill: PanelContainer
var _pill_icon: TextureRect
var _pill_text: Label
var _pill_state := ""
var _pair := BeforeAfter.new()
var _rating := ScorePreview.new()
var _undo: Button
var _redo: Button
var _zoom_note: Label
var _toast: PanelContainer
var _toast_text: Label
var _toast_fade: Tween
var _film: Array[PhotoCard] = []
var _copy: Button
var _paste: Button
var _reset: Button
var _quick_title: Label
var _quick: Array[PhotoCard] = []
var _submit: Button
var _submit_icon: TextureRect
var _submit_text: Label
var _submit_note: Label
var _edge: Panel
var _edge_box := StyleBoxFlat.new()
var _cover: ColorRect
var _name_bar: HBoxContainer
var _name: LineEdit
var _armed_until := 0.0
var _run_ends := 0.0
var _band := -1
var _second := -1


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	visible = false
	var back := ColorRect.new()
	back.color = UiKit.INK
	back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(back)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side: Array in [["left", 20], ["right", 20], ["top", 8], ["bottom", 16]]:
		m.add_theme_constant_override("margin_" + side[0], side[1])
	add_child(m)
	var page := UiKit.column(14)
	m.add_child(page)
	page.add_child(_header())
	var body := UiKit.row(18)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	page.add_child(body)
	stage.size_flags_horizontal = SIZE_EXPAND_FILL
	stage.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(stage)
	_stage_tools()
	body.add_child(panel)
	page.add_child(_footer())

	add_child(inventory)
	inventory.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	inventory.offset_top = 96
	inventory.chosen.connect(func(i: int) -> void:
		inventory.visible = false
		_choose(i))
	inventory.closed.connect(func() -> void: inventory.visible = false)
	_edge = Panel.new()
	_edge.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_edge.mouse_filter = MOUSE_FILTER_IGNORE
	_edge_box.draw_center = false
	_edge_box.set_border_width_all(4)
	_edge.add_theme_stylebox_override("panel", _edge_box)
	add_child(_edge)
	_cover = ColorRect.new()
	_cover.color = UiKit.INK
	_cover.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_cover.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_cover)

	stage.crop_dragged.connect(func(r: Rect2) -> void: session.shape("Crop", func(e: PhotoEdit) -> void: e.set_crop(r)))
	stage.crop_released.connect(func() -> void: session.seal())
	panel.adjusted.connect(_adjust)
	panel.settled.connect(_settle)
	panel.preset_used.connect(_use_preset)
	panel.preset_saved.connect(_save_preset)
	panel.aspect_chosen.connect(func(a: float) -> void:
		session.seal()
		session.shape("Crop shape", func(e: PhotoEdit) -> void: e.set_aspect(a))
		_refresh()
		Sfx.play("select", -8.0))
	panel.size_chosen.connect(func(s: float) -> void: session.shape("Crop size", func(e: PhotoEdit) -> void: e.set_crop_size(s)))
	panel.angle_chosen.connect(func(a: float) -> void: session.shape("Rotation", func(e: PhotoEdit) -> void: e.set_angle(a)))
	panel.crop_cleared.connect(func() -> void:
		session.seal()
		session.shape("Crop reset", func(e: PhotoEdit) -> void:
			e.aspect = PhotoEdit.SOURCE_ASPECT
			e.crop = Rect2(0, 0, 1, 1)
			e.angle = 0.0))
	panel.tab_changed.connect(_refresh)
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	# The panel takes what a full-height 16:9 photo leaves over, within reason.
	var tall := size.y - 8.0 - 16.0 - 82.0 - FOOTER - 28.0
	panel.custom_minimum_size.x = clampf(size.x - 40.0 - 18.0 - tall * PhotoEdit.SOURCE_ASPECT, 392.0, 680.0)
	_subject.custom_minimum_size.x = clampf((size.x - EditClock.BAR) * 0.5 - 250.0, 140.0, 240.0)


# --- building -------------------------------------------------------------------------------

func _header() -> Control:
	var head := Control.new()
	head.custom_minimum_size.y = 82
	var left := UiKit.row(14)
	left.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	var mark := UiKit.icon("logo", 38)
	left.add_child(mark)
	var word := UiKit.label("SNAPSHOT", 21, 620)
	var wide := (UiKit.font(620) as FontVariation).duplicate() as FontVariation
	wide.spacing_glyph = 2
	word.add_theme_font_override("font", wide)
	left.add_child(word)
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.18)
	line.custom_minimum_size = Vector2(1, 36)
	line.size_flags_vertical = SIZE_SHRINK_CENTER
	left.add_child(line)
	var names := UiKit.column(0)
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	_heading = UiKit.label("", 17, 640)
	names.add_child(_heading)
	_subject = UiKit.label("", 13, 480, UiKit.MUTED)
	_subject.custom_minimum_size.x = 176
	_subject.clip_text = true
	_subject.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(_subject)
	left.add_child(names)
	head.add_child(left)

	head.add_child(clock)
	clock.set_anchors_and_offsets_preset(PRESET_CENTER_TOP, PRESET_MODE_MINSIZE)
	clock.grow_horizontal = GROW_DIRECTION_BOTH
	clock.offset_left = -EditClock.BAR * 0.5
	clock.offset_right = EditClock.BAR * 0.5
	_name_bar = UiKit.row(12)
	_name_bar.add_child(UiKit.label("Preset name", 15, 520, UiKit.MUTED))
	_name = LineEdit.new()
	_name.max_length = Presets.NAME_LENGTH
	_name.custom_minimum_size = Vector2(190, 40)
	_name.add_theme_font_override("font", UiKit.font(620))
	_name.add_theme_font_size_override("font_size", 17)
	_name.add_theme_color_override("font_color", UiKit.TEXT)
	_name.add_theme_color_override("caret_color", UiKit.BLUE)
	_name.add_theme_color_override("selection_color", Color(UiKit.BLUE, 0.5))
	_name.add_theme_stylebox_override("normal", UiKit.box(UiKit.RAISED, 9, 12, 6, Color(1, 1, 1, 0.22)))
	_name.add_theme_stylebox_override("focus", UiKit.box(Color.TRANSPARENT, 9, 12, 6, UiKit.BLUE, 2))
	_name.text_submitted.connect(func(_t: String) -> void: _name.release_focus())
	_name.focus_exited.connect(_rename)
	_name_bar.add_child(_name)
	var original := UiKit.button("Back to original", false, 15)
	original.focus_mode = FOCUS_NONE
	original.pressed.connect(func() -> void:
		var d := Presets.defaults()[slot]
		Settings.presets[slot].name = d.name
		_name.text = d.name
		session.apply_look(d.look, d.name)
		_settle()
		_show_presets()
		_say("%s is back to its original" % d.name))
	_name_bar.add_child(original)
	head.add_child(_name_bar)
	_name_bar.set_anchors_and_offsets_preset(PRESET_CENTER, PRESET_MODE_MINSIZE)
	_name_bar.grow_horizontal = GROW_DIRECTION_BOTH
	_name_bar.grow_vertical = GROW_DIRECTION_BOTH

	_pill = UiKit.panel()
	var inside := UiKit.row(9)
	_pill_icon = UiKit.icon("clock", 20)
	inside.add_child(_pill_icon)
	_pill_text = UiKit.label("", 15, 680)
	inside.add_child(_pill_text)
	_pill.add_child(inside)
	head.add_child(_pill)
	_pill.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT, PRESET_MODE_MINSIZE)
	_pill.grow_horizontal = GROW_DIRECTION_BEGIN
	_pill.grow_vertical = GROW_DIRECTION_BOTH
	return head


func _stage_tools() -> void:
	_pair.changed.connect(_compare)
	stage.add_child(_pair)
	_pair.position = Vector2(14, 12)
	stage.add_child(_rating)
	_rating.position = Vector2(14.0 + _pair.get_combined_minimum_size().x + 8.0, 12)
	_rating.custom_minimum_size.y = _pair.get_combined_minimum_size().y

	var steps := UiKit.row(6)
	_undo = UiKit.icon_button("undo", "")
	_undo.pressed.connect(func() -> void: _travel(session.undo(), "Undid"))
	_redo = UiKit.icon_button("redo", "")
	_redo.pressed.connect(func() -> void: _travel(session.redo(), "Redid"))
	steps.add_child(_undo)
	steps.add_child(_redo)
	stage.add_child(steps)
	steps.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT, PRESET_MODE_MINSIZE)
	steps.grow_horizontal = GROW_DIRECTION_BEGIN
	steps.offset_left -= 14
	steps.offset_right -= 14
	steps.offset_top += 12

	_zoom_note = UiKit.label("", 13, 620)
	_zoom_note.add_theme_stylebox_override("normal", UiKit.box(Color(UiKit.INK, 0.86), 8, 9, 4))
	stage.add_child(_zoom_note)
	_zoom_note.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_MINSIZE)
	_zoom_note.grow_horizontal = GROW_DIRECTION_BEGIN
	_zoom_note.grow_vertical = GROW_DIRECTION_BEGIN
	_zoom_note.offset_right -= 14
	_zoom_note.offset_bottom -= 12

	_toast = UiKit.panel(UiKit.box(Color(UiKit.INK, 0.90), 10, 14, 8, Color(1, 1, 1, 0.18)))
	_toast_text = UiKit.label("", 15, 560)
	_toast.add_child(_toast_text)
	stage.add_child(_toast)
	_toast.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM, PRESET_MODE_MINSIZE)
	_toast.grow_horizontal = GROW_DIRECTION_BOTH
	_toast.grow_vertical = GROW_DIRECTION_BEGIN
	_toast.offset_bottom -= 14
	_toast.modulate.a = 0.0


func _footer() -> Control:
	var foot := UiKit.row(16)
	foot.custom_minimum_size.y = FOOTER
	var film := UiKit.row(6)
	film.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(film)
	for i in RoundRules.OBJECTIVES:
		var c := PhotoCard.new(114)
		c.size_flags_horizontal = SIZE_EXPAND_FILL
		c.size_flags_vertical = SIZE_SHRINK_CENTER
		c.pressed.connect(func() -> void: _choose(i))
		film.add_child(c)
		_film.append(c)

	var tools := UiKit.panel(UiKit.box(UiKit.RAISED, 14, 6, 5, Color(1, 1, 1, 0.13)))
	tools.custom_minimum_size.x = 138
	tools.size_flags_vertical = SIZE_SHRINK_CENTER
	var list := UiKit.column(0)
	tools.add_child(list)
	_copy = _tool_line("COPY SETTINGS", "copy")
	_copy.pressed.connect(func() -> void:
		if session.copy():
			_say("Copied. Crop and rotation stay with each photo")
			Sfx.play("select", -6.0)
			_refresh())
	_paste = _tool_line("PASTE", "paste")
	_paste.pressed.connect(func() -> void: _do_paste())
	_reset = _tool_line("RESET", "reset")
	_reset.pressed.connect(_do_reset)
	for b in [_copy, _paste, _reset]:
		list.add_child(b)
	foot.add_child(tools)

	var quick := UiKit.panel(UiKit.box(Color("15181d"), 14, 8, 6, Color(1, 1, 1, 0.10)))
	quick.size_flags_vertical = SIZE_SHRINK_CENTER
	var q := UiKit.column(2)
	quick.add_child(q)
	_quick_title = UiKit.label("", 14, 600)
	q.add_child(_quick_title)
	var cards := UiKit.row(4)
	q.add_child(cards)
	for i in 3:
		var c := PhotoCard.new(94)
		c.custom_minimum_size.x = 104
		c.pressed.connect(func() -> void: _use_preset(i, false))
		cards.add_child(c)
		_quick.append(c)
	foot.add_child(quick)

	_submit = UiKit.button("", true)
	_submit.focus_mode = FOCUS_NONE
	_submit.custom_minimum_size = Vector2(136, 112)
	_submit.size_flags_vertical = SIZE_SHRINK_CENTER
	_submit.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled"]:
		(_submit.get_theme_stylebox(state) as StyleBoxFlat).set_corner_radius_all(18)
	var stack := UiKit.column(4)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_submit_icon = UiKit.icon("done", 30)
	_submit_icon.size_flags_horizontal = SIZE_SHRINK_CENTER
	stack.add_child(_submit_icon)
	_submit_text = UiKit.label("SUBMIT", 18, 720)
	_submit_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(_submit_text)
	_submit_note = UiKit.label("", 12, 600)
	_submit_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(_submit_note)
	_submit.add_child(stack)
	_submit.pressed.connect(_press_submit)
	foot.add_child(_submit)
	return foot


func _tool_line(text: String, icon: String) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = load("res://assets/icons/%s.svg" % icon)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = FOCUS_NONE
	b.custom_minimum_size.y = 34
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_constant_override("icon_max_width", 17)
	b.add_theme_constant_override("h_separation", 9)
	b.add_theme_font_override("font", UiKit.font(640))
	b.add_theme_font_size_override("font_size", 12)
	for state: Array in [["normal", Color.TRANSPARENT], ["hover", Color(1, 1, 1, 0.09)], ["pressed", Color(1, 1, 1, 0.16)], ["disabled", Color.TRANSPARENT]]:
		b.add_theme_stylebox_override(state[0], UiKit.box(state[1], 8, 6, 3, Color.TRANSPARENT, 0))
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, UiKit.TEXT)
	for c in ["font_disabled_color", "icon_disabled_color"]:
		b.add_theme_color_override(c, Color(1, 1, 1, 0.32))
	return b


# --- opening --------------------------------------------------------------------------------

func open(s: EditSession, objectives: Array[Objective], config := MatchConfig.named()) -> void:
	clock.config = config
	workshop = false
	_objectives = objectives
	_titles.clear()
	for i in objectives.size():
		# "Photograph the dock" is an order for the park; here it is only a name. A shot that met no
		# objective but fills an empty place says so, so nobody mistakes it for a success.
		var t := objectives[i].title.trim_prefix("Photograph ")
		var spare := s.photos[i] != null and s.photos[i].objective < 0
		_titles.append("Spare photo" if spare else t[0].to_upper() + t.substr(1))
	_start(s)
	set_time(config.edit_seconds)


## Edit the three presets on sample photos, without a clock.
func open_workshop(samples: Array[Photo]) -> void:
	workshop = true
	_objectives = []
	_titles.assign(["", "", "", "", ""])
	var s := EditSession.new(samples)
	s.linked = true
	_start(s)
	_edit_slot(0)


func _start(s: EditSession) -> void:
	session = s
	session.edited.connect(_on_edited)
	session.selection_changed.connect(_refresh)
	_original = false
	_band = -1
	_second = -1
	_armed_until = 0.0
	inventory.visible = false
	clock.visible = not workshop
	_pill.visible = not workshop
	_name_bar.visible = workshop
	_quick_title.text = "Choose a preset to edit" if workshop else "Quick Presets"
	_edge.visible = false
	panel.only_adjustments(workshop)
	panel.choose(0)
	_toast.modulate.a = 0.0
	for i in _film.size():
		_film[i].badge = Settings.key_label("edit_photo_%d" % (i + 1))
	_undo.tooltip_text = "Undo (%s)" % Settings.key_label("edit_undo")
	_redo.tooltip_text = "Redo (%s)" % Settings.key_label("edit_redo")
	_copy.tooltip_text = "Copy this photo's sliders (%s)" % Settings.key_label("edit_copy")
	_paste.tooltip_text = "Paste onto this photo (%s)" % Settings.key_label("edit_paste")
	_reset.tooltip_text = "Put this photo back as you took it (%s)" % Settings.key_label("edit_reset")
	_show_submit()
	visible = true
	_refresh()
	_cover.visible = true
	_cover.modulate.a = 1.0
	var t := create_tween()
	t.tween_property(_cover, "modulate:a", 0.0, 0.22).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void: _cover.visible = false)


func close() -> void:
	visible = false
	Sfx.stop_music()


# --- showing --------------------------------------------------------------------------------

## Everything on screen, for a new photo or a new tab.
func _refresh() -> void:
	if session == null:
		return
	for i in _film.size():
		_film[i].show_photo(session.photos[i], session.edits[i])
		_film[i].chosen = i == session.selected
		_film[i].disabled = session.locked
	_show_presets()
	_heading.text = "PRESETS" if workshop else "PHOTO %d OF %d" % [session.selected + 1, session.photos.size()]
	_subject.text = "Sample photo %d" % (session.selected + 1) if workshop else _titles[session.selected]
	_subject.tooltip_text = _subject.text
	_update()


## A slider moves many times a second, so only the photos it reached are drawn again.
func _on_edited() -> void:
	for i in session.touched:
		_film[i].show_photo(session.photos[i], session.edits[i])
	if workshop:
		_quick[slot].view.edit.set_look(session.current().look)
		_quick[slot].view.refresh()
	_update()


func _update() -> void:
	var photo := session.photos[session.selected]
	var edit := session.current()
	stage.locked = session.locked
	stage.show_photo(photo, edit, _original, panel.tab == 2 and not _original and photo != null)
	panel.sync(edit, session.can_edit())
	for i in _film.size():
		_film[i].done = session.confirmed[i] or (session.locked and session.photos[i] != null)
	for i in _quick.size():
		_quick[i].chosen = i == slot if workshop else session.can_edit() and edit.same_look(Settings.presets[i].look)
	_undo.disabled = not session.can_undo()
	_redo.disabled = not session.can_redo()
	_copy.disabled = not session.can_edit()
	_paste.disabled = not session.can_edit() or not session.copied
	_reset.disabled = not session.can_edit() or edit.untouched()
	_pair.original = _original
	_pair.visible = photo != null
	_rating.rate(null if workshop or session.locked else photo, _objectives[session.selected] if not workshop else null, edit)


func _show_presets() -> void:
	var photo := session.photos[session.selected]
	if photo == null and not session.every_photo().is_empty(): # show the presets on something real
		photo = session.photos[session.every_photo()[0]]
	panel.show_presets(photo)
	for i in _quick.size():
		var e := PhotoEdit.new()
		e.set_look(session.current().look if workshop and i == slot else Settings.presets[i].look)
		_quick[i].show_photo(photo, e)
		_quick[i].caption = Settings.presets[i].name
		_quick[i].badge = Settings.key_label("edit_preset_%d" % (i + 1))
		_quick[i].disabled = not workshop and not session.can_edit()


func _show_submit() -> void:
	var armed := _armed_until > 0.0
	_submit_text.text = "DONE" if workshop else ("SUBMITTED" if session.locked else ("SUBMIT ANYWAY" if armed else "SUBMIT"))
	_submit_text.add_theme_font_size_override("font_size", 14 if armed and not session.locked else 18)
	var n := session.not_opened()
	_submit_note.text = "" if not armed or session.locked else ("1 photo not opened" if n == 1 else "%d photos not opened" % n)
	_submit_note.visible = _submit_note.text != ""
	_submit.disabled = session.locked
	_submit.tooltip_text = "" if workshop else "Send in all five photos (%s)" % Settings.key_label("edit_submit")


func _say(text: String) -> void:
	_toast_text.text = text
	_toast.reset_size()
	_toast.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM, PRESET_MODE_MINSIZE)
	_toast.offset_bottom -= 14
	_toast.offset_top -= 14
	if _toast_fade:
		_toast_fade.kill()
	_toast_fade = create_tween()
	_toast.modulate.a = 1.0
	_toast_fade.tween_interval(1.2)
	_toast_fade.tween_property(_toast, "modulate:a", 0.0, 0.2)


func _set_pill(state: String, text: String, tone: Color, filled: bool, icon := "clock") -> void:
	if _pill_state == state + text:
		return
	_pill_state = state + text
	_pill.add_theme_stylebox_override("panel", UiKit.box(tone if filled else Color(tone, 0.24 if state == "building" else 0.10), 20, 17, 9, Color(tone, 0.75)))
	_pill_text.text = text
	_pill_text.add_theme_color_override("font_color", UiKit.INK if filled else tone)
	_pill_icon.texture = load("res://assets/icons/%s.svg" % icon)
	_pill_icon.modulate = UiKit.INK if filled else tone
	_pill.reset_size()
	_pill.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT, PRESET_MODE_MINSIZE)


# --- time -----------------------------------------------------------------------------------

func set_time(left: float) -> void:
	clock.show_time(left)
	_urgency(left)


func _urgency(left: float) -> void:
	var band := clock.config.tension(left)
	var secs := ceili(left)
	if session.locked:
		return
	if band != _band:
		_band = band
		_edge.visible = band >= 2
		if band < 3:
			_set_pill(["calm", "building", "last"][band], ["TIME RUNNING", "TIME RUNNING", "HURRY"][band], [UiKit.RED, UiKit.RED, UiKit.AMBER][band], band == 2)
	if secs != _second:
		_second = secs
		if band == 3 and secs > 0:
			_set_pill("time", "SUBMITTING IN %d" % secs, UiKit.RED, true)
	# The pulse fades in until ten seconds are left, the fast notes join after that.
	Sfx.set_tension(clampf(inverse_lerp(clock.config.builds_at(), 11.0, left), 0.0, 1.0), clampf(inverse_lerp(10.0, 5.0, left), 0.0, 1.0) * 0.9 + (0.1 if left <= 10.0 else 0.0))
	if band >= 2:
		var beat := 0.35 if Settings.reduced_effects else 0.18 + 0.40 * pow(1.0 - fposmod(secs - left, 1.0), 2.0)
		_edge_box.border_color = Color(UiKit.AMBER if band == 2 else UiKit.RED, beat * (0.6 if band == 2 else 1.0))


## Everything is locked: show that it went in, and how.
func show_submitted() -> void:
	inventory.visible = false
	_original = false
	_edge.visible = false
	Sfx.stop_music()
	Sfx.play("submit", -5.0)
	_armed_until = 0.0
	_name.release_focus()
	var by_hand := session.time_left > 0.0
	_set_pill("done", "SUBMITTED" if by_hand else "TIME IS UP", UiKit.GREEN, true, "done")
	_refresh()
	_show_submit()
	_say("Submitted with %.1f s left" % session.time_left if by_hand else "Time is up. Your photos were submitted for you")
	for i in _film.size(): # ticks land one after another
		if session.photos[i] == null or Settings.reduced_effects:
			continue
		_film[i].done = false
		create_tween().tween_callback(func() -> void: _film[i].done = true).set_delay(0.08 + i * 0.07)


func _process(_delta: float) -> void:
	if not visible or session == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if _run_ends > 0.0 and now > _run_ends:
		_run_ends = 0.0
		_settle()
	if _armed_until > 0.0 and now > _armed_until:
		_armed_until = 0.0
		_show_submit()
	_zoom_note.visible = stage.zoom > 1.0
	_zoom_note.text = "%d%%" % roundi(stage.zoom * 100.0)


# --- actions --------------------------------------------------------------------------------

func _adjust(id: String, v: float) -> void:
	_original = false
	session.adjust(id, v)


func _settle() -> void:
	session.seal()
	if workshop:
		Settings.presets[slot].look = session.current().look.duplicate()
		Settings.save()


func _choose(i: int) -> void:
	if i == session.selected or session.locked:
		return
	_original = false
	Sfx.play("select", -5.0, 0.94 + i * 0.03)
	session.select(i)


func _compare(original: bool) -> void:
	if _original != original and session.photos[session.selected] != null:
		_original = original
		Sfx.play("select", -9.0, 0.9 if original else 1.1)
		_refresh()


func _use_preset(i: int, to_all: bool) -> void:
	if workshop:
		_settle()
		_edit_slot(i)
		Sfx.play("select", -6.0)
		return
	if not session.can_edit():
		return
	_original = false
	var p := Settings.presets[i]
	session.apply_look(p.look, p.name, to_all)
	Sfx.play("preset", -7.0, 1.0 + i * 0.06)
	var n := session.every_photo().size()
	_say("%s on %s" % [p.name, "every photo" if n > 1 else "your photo"] if to_all else p.name)


func _save_preset(i: int) -> void:
	Settings.presets[i].look = session.current().look.duplicate()
	Settings.save()
	Sfx.play("select", -4.0)
	_say("Saved this look as %s" % Settings.presets[i].name)
	_refresh()


func _edit_slot(i: int) -> void:
	slot = i
	_name.text = Settings.presets[i].name
	var look: Dictionary = Settings.presets[i].look
	var fresh := EditSession.new(session.photos)
	fresh.linked = true
	fresh.selected = session.selected
	fresh.clipboard = session.clipboard # copying from one preset to another is the point here
	fresh.copied = session.copied
	for e in fresh.edits:
		e.set_look(look)
	session = fresh
	session.edited.connect(_on_edited)
	session.selection_changed.connect(_refresh)
	_refresh()


func _rename() -> void:
	if not workshop:
		return
	var typed := "" # only characters the game's font can draw
	for c in _name.text:
		if UiKit.font(600).has_char(c.unicode_at(0)):
			typed += c
	Settings.presets[slot].name = Presets.clean_name(typed, Settings.presets[slot].name)
	_name.text = Settings.presets[slot].name
	Settings.save()
	_show_presets()


func _do_paste(to_all := false) -> void:
	if not session.can_edit():
		return
	if not session.copied:
		_say("Nothing copied yet")
		return
	_original = false
	if session.paste(to_all):
		Sfx.play("preset", -9.0, 0.9)
		_settle()
		_say("Pasted on every photo" if to_all else "Pasted")
	else:
		_say("Already the same")


func _do_reset() -> void:
	_original = false
	if session.can_edit() and session.reset():
		Sfx.play("select", -5.0, 0.85)
		_settle()
		_say("Reset. %s brings it back" % Settings.key_label("edit_undo"))


func _travel(step: String, verb: String) -> void:
	if step == "":
		return
	_original = false
	_settle()
	Sfx.play("select", -7.0, 0.9 if verb == "Undid" else 1.1)
	_say("%s: %s" % [verb, step])


func _press_submit() -> void:
	if workshop:
		_rename()
		_settle()
		workshop_closed.emit()
		return
	if session.locked:
		return
	if session.not_opened() > 0 and _armed_until == 0.0:
		_armed_until = Time.get_ticks_msec() / 1000.0 + 2.5
		Sfx.play("focus_miss", -8.0)
		_show_submit()
		return
	submit_pressed.emit()


func _confirm() -> void:
	if session.photos[session.selected] == null and session.every_photo().is_empty():
		submit_pressed.emit()
	elif session.every_photo().all(func(i: int) -> bool: return session.confirmed[i]):
		submit_pressed.emit()
	elif session.confirm():
		_original = false
		Sfx.play("select", -5.0, 1.15)
	else:
		Sfx.play("objective", -9.0)
		_say("All photos done. %s again to submit" % Settings.key_label("edit_confirm"))


# --- keyboard -------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or session == null or not (event is InputEventKey) or not event.is_pressed():
		return
	var e := event as InputEventKey
	if _name.has_focus():
		if e.physical_keycode == KEY_ESCAPE:
			_name.release_focus()
			get_viewport().set_input_as_handled()
		return
	if not session.locked and _key(e):
		get_viewport().set_input_as_handled()


func _key(e: InputEventKey) -> bool:
	if inventory.visible:
		if Settings.pressed(e, "edit_back"):
			if workshop:
				inventory.visible = false
			else:
				pause_wanted.emit()
			return true
		return inventory.handle(e)
	var small := e.shift_pressed
	for d: Array in [["edit_less", -1], ["edit_more", 1]]:
		if Settings.pressed(e, d[0], true):
			panel.nudge(d[1], small)
			_run_ends = Time.get_ticks_msec() / 1000.0 + KEY_RUN
			return true
	for d: Array in [["edit_prev", -1], ["edit_next", 1]]:
		if Settings.pressed(e, d[0], true):
			panel.move_choice(d[1])
			return true
	if e.echo:
		return true
	for i in session.photos.size():
		if Settings.pressed(e, "edit_photo_%d" % (i + 1)):
			_choose(i)
			return true
	for i in 3:
		if Settings.pressed(e, "edit_preset_%d" % (i + 1), true):
			_use_preset(i, small)
			return true
	if Settings.pressed(e, "edit_undo"): _travel(session.undo(), "Undid")
	elif Settings.pressed(e, "edit_redo"): _travel(session.redo(), "Redid")
	elif Settings.pressed(e, "edit_copy"): _copy.pressed.emit()
	elif Settings.pressed(e, "edit_paste"): _do_paste()
	elif Settings.pressed(e, "edit_paste", true): _do_paste(true)
	elif Settings.pressed(e, "edit_reset"): _do_reset()
	elif Settings.pressed(e, "edit_compare"): _compare(not _original)
	elif Settings.pressed(e, "edit_tab_prev") and not workshop: panel.open_tab(panel.tab - 1)
	elif Settings.pressed(e, "edit_tab_next") and not workshop: panel.open_tab(panel.tab + 1)
	elif Settings.pressed(e, "edit_submit"): _press_submit()
	elif Settings.pressed(e, "edit_confirm") and not workshop: _confirm()
	elif Settings.pressed(e, "edit_inventory"): _open_inventory()
	elif Settings.pressed(e, "edit_back"):
		if workshop:
			_press_submit()
		else:
			_open_inventory()
	elif Settings.pressed(e, "zoom_in"): stage.zoom_by(1.25)
	elif Settings.pressed(e, "zoom_out"): stage.zoom_by(0.8)
	elif Settings.pressed(e, "pause") and not workshop: pause_wanted.emit()
	else: return false
	return true


func _open_inventory() -> void:
	session.seal()
	Sfx.play("select", -7.0)
	inventory.open(session, _titles, "Back" if workshop else "Pause")
