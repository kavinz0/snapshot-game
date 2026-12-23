class_name ContactSheet
extends Control
## End-of-round review: the five submitted photos as they were edited, and how the round went.

signal again(same: bool)
signal quit_to_title

var _photos: Array[Photo] = []
var _objectives: Array[Objective] = []
var _selected := 0
var _big := EditStage.new()
var _pair := BeforeAfter.new()
var _cards: Array[PhotoCard] = []
var _title: Label
var _notes: Label
var _summary: Label
var _strip: HBoxContainer
var _list: VBoxContainer
var _first_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = UiKit.INK
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 28)
	for side in ["top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 20)
	add_child(m)
	var page := UiKit.column(14)
	m.add_child(page)

	var head := UiKit.row(14)
	head.add_child(UiKit.label("Your five photos", 26, 720))
	var spring := Control.new()
	spring.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spring)
	_summary = UiKit.label("", 16, 560, UiKit.MUTED)
	head.add_child(_summary)
	page.add_child(head)

	var body := UiKit.row(18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	_big.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_big.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_big.locked = true
	body.add_child(_big)
	_big.add_child(_pair)
	_pair.position = Vector2(14, 12)
	_pair.changed.connect(_compare)

	var side_panel := UiKit.panel(UiKit.box(UiKit.PANEL_SOLID, 14, 18, 16))
	side_panel.custom_minimum_size.x = 330
	var fit := func() -> void: # leave exactly the room a full-height photo needs
		side_panel.custom_minimum_size.x = clampf(size.x - 56.0 - 18.0 - (size.y - 40.0 - 32.0 - 116.0 - 28.0) * PhotoEdit.SOURCE_ASPECT, 330.0, 680.0)
	resized.connect(fit)
	fit.call()
	body.add_child(side_panel)
	var side_col := UiKit.column(12)
	side_panel.add_child(side_col)
	_title = UiKit.label("", 19, 680)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side_col.add_child(_title)
	_notes = UiKit.label("", 15, 460, UiKit.MUTED)
	_notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side_col.add_child(_notes)
	var line := ColorRect.new()
	line.color = UiKit.LINE
	line.custom_minimum_size.y = 1
	side_col.add_child(line)
	_list = UiKit.column(2)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_col.add_child(_list)
	_first_button = UiKit.button("New round", true)
	_first_button.pressed.connect(func() -> void: again.emit(false))
	side_col.add_child(_first_button)
	var others := UiKit.row(10)
	side_col.add_child(others)
	var retry := UiKit.button("Same round", false, 15)
	retry.tooltip_text = "Play again with the same five objectives"
	retry.pressed.connect(func() -> void: again.emit(true))
	var home := UiKit.button("Back to title", false, 15)
	home.pressed.connect(func() -> void: quit_to_title.emit())
	for b: Button in [retry, home]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		others.add_child(b)

	_strip = UiKit.row(8)
	page.add_child(_strip)
	for i in RoundRules.OBJECTIVES:
		var c := PhotoCard.new(116)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.badge = str(i + 1)
		c.pressed.connect(func() -> void:
			select(i)
			Sfx.play("select", -5.0))
		_strip.add_child(c)
		_cards.append(c)


func open(r: PhotoRound, edits: EditSession) -> void:
	_photos = r.selection()
	_objectives = r.objectives
	var sent := "Submitted with %.1f s left" % edits.time_left if edits and edits.time_left > 0.0 else "Submitted at zero"
	_summary.text = "%d of %d objectives   ·   %d of %d camera uses   ·   %s" % [r.completed(), r.objectives.size(), RoundRules.CAMERA_USES - r.uses_left, RoundRules.CAMERA_USES, sent]
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	for i in _photos.size():
		_cards[i].show_photo(_photos[i], _edit(i))
		var line := UiKit.row(10)
		var done := _objectives[i].done()
		line.add_child(UiKit.icon("photos" if done else _objectives[i].icon, 20, UiKit.GREEN if done else UiKit.MUTED))
		var l := UiKit.label(_objectives[i].title, 14, 520, UiKit.TEXT if done else UiKit.MUTED)
		l.custom_minimum_size.y = 26
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(l)
		_list.add_child(line)
	var first := 0
	for i in _photos.size():
		if _photos[i] != null:
			first = i
			break
	select(first)
	_first_button.grab_focus.call_deferred()


func _edit(i: int) -> PhotoEdit:
	return _photos[i].edit if _photos[i] else PhotoEdit.new()


func select(i: int) -> void:
	_selected = clampi(i, 0, _photos.size() - 1)
	for j in _cards.size():
		_cards[j].chosen = j == _selected
	_pair.visible = _photos[_selected] != null
	_compare(false)
	_title.text = _objectives[_selected].title
	_notes.text = _describe(_photos[_selected], _objectives[_selected])


func _compare(original: bool) -> void:
	_pair.original = original
	_big.show_photo(_photos[_selected], _edit(_selected), original, false)


## Plain facts from the capture. Scores arrive with the scoring stage, so none are shown here.
func _describe(p: Photo, o: Objective) -> String:
	if p == null:
		return "Missed. This objective earns nothing."
	var out := PackedStringArray()
	out.append("Objective completed." if o.photo == p else "Objective missed. Spare photo.")
	if not p.sightings.is_empty():
		var s: Dictionary = p.sightings[0]
		for q in p.sightings:
			if o.accepts(q.kind):
				s = q
				break
		out.append("Main subject: %s, %s, %s." % [s.label.to_lower(), "in focus" if s.sharp > 0.7 else ("slightly soft" if s.sharp > 0.35 else "out of focus"), "large in the frame" if s.span > 0.45 else ("medium in the frame" if s.span > 0.18 else "small in the frame")])
	out.append("Taken at %.1f s with %.1f× zoom%s." % [p.taken_at, p.pose.zoom, " and flash" if p.pose.flash else ""])
	out.append(_describe_edit(p.edit))
	return "\n".join(out)


func _describe_edit(e: PhotoEdit) -> String:
	if e.untouched():
		return "Not edited."
	for p in Settings.presets:
		if not p.look.is_empty() and e.same_look(p.look):
			return "Edited with %s%s." % [p.name, " and cropped" if e.has_crop() else ""]
	var ids := e.look.keys() # the three strongest changes; all ten would not fit
	ids.sort_custom(func(a: String, b: String) -> bool: return absf(e.look[a]) / PhotoEdit.ADJUSTMENTS[a].span > absf(e.look[b]) / PhotoEdit.ADJUSTMENTS[b].span)
	var parts := PackedStringArray(["cropped"] if e.has_crop() else [])
	for id: String in ids.slice(0, 3):
		parts.append("%s %s" % [PhotoEdit.ADJUSTMENTS[id].label.to_lower(), PhotoEdit.show_value(id, e.look[id])])
	return "Edited: %s%s." % [", ".join(parts), " and %d more" % (ids.size() - 3) if ids.size() > 3 else ""]


func _input(event: InputEvent) -> void: # before the focused button, or Space would press it
	if not is_visible_in_tree() or not (event is InputEventKey) or not event.is_pressed() or event.is_echo():
		return
	var key := (event as InputEventKey).physical_keycode
	if key >= KEY_1 and key <= KEY_5:
		select(key - KEY_1)
		Sfx.play("select", -5.0)
		get_viewport().set_input_as_handled()
	elif Settings.pressed(event, "edit_compare") and _photos[_selected]:
		_compare(not _pair.original)
		get_viewport().set_input_as_handled()
