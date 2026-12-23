class_name ContactSheet
extends Control
## End-of-round review: one large photo, the five objectives and a filmstrip.

signal again(same: bool)
signal quit_to_title

var _photos: Array[Photo] = []
var _objectives: Array[Objective] = []
var _selected := 0
var _big: TextureRect
var _empty: Label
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
	var frame := UiKit.panel(UiKit.box(Color("0b0d0f"), 14, 0, 0))
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.clip_contents = true
	body.add_child(frame)
	_big = TextureRect.new()
	_big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.add_child(_big)
	_empty = UiKit.label("No photo for this objective", 18, 560, UiKit.MUTED)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	frame.add_child(_empty)

	var side_panel := UiKit.panel(UiKit.box(UiKit.PANEL_SOLID, 14, 18, 16))
	side_panel.custom_minimum_size.x = 330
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
	var retry := UiKit.button("Same objectives again")
	retry.pressed.connect(func() -> void: again.emit(true))
	side_col.add_child(retry)
	var home := UiKit.button("Back to title")
	home.pressed.connect(func() -> void: quit_to_title.emit())
	side_col.add_child(home)

	_strip = UiKit.row(12)
	page.add_child(_strip)


func open(r: PhotoRound) -> void:
	_photos = r.selection()
	_objectives = r.objectives
	_summary.text = "%d of %d objectives   ·   %d of %d camera uses" % [r.completed(), r.objectives.size(), RoundRules.CAMERA_USES - r.uses_left, RoundRules.CAMERA_USES]
	for box: Container in [_strip, _list]:
		for c in box.get_children():
			c.queue_free()
	for i in _photos.size():
		_strip.add_child(_card(i))
		var line := UiKit.row(10)
		var done := _objectives[i].done()
		line.add_child(UiKit.icon("photos" if done else _objectives[i].icon, 20, UiKit.GREEN if done else UiKit.MUTED))
		var l := UiKit.label(_objectives[i].title, 14, 520, UiKit.TEXT if done else UiKit.MUTED)
		l.custom_minimum_size.y = 26
		line.add_child(l)
		_list.add_child(line)
	var first := 0
	for i in _photos.size():
		if _photos[i] != null:
			first = i
			break
	select(first)
	_first_button.grab_focus.call_deferred()


func _card(i: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 108)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	b.pressed.connect(func() -> void:
		select(i)
		Sfx.play("toggle", -8.0))
	if _photos[i]:
		var t := TextureRect.new()
		t.texture = _photos[i].texture
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(t)
	else:
		var l := UiKit.label("Missed", 15, 560, UiKit.MUTED)
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(l)
	return b


func select(i: int) -> void:
	_selected = clampi(i, 0, _photos.size() - 1)
	var cards := _strip.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion())
	for j in cards.size():
		var on: bool = j == _selected
		for state in ["normal", "hover", "pressed", "focus"]:
			var lit: bool = on or state == "hover" or state == "focus"
			cards[j].add_theme_stylebox_override(state, UiKit.box(UiKit.PANEL_SOLID, 10, 4, 4, UiKit.BLUE if on else Color(1, 1, 1, 0.35 if lit else 0.12), 3 if on else 2))
	var p := _photos[_selected]
	_big.texture = p.texture if p else null
	_empty.visible = p == null
	_title.text = _objectives[_selected].title
	_notes.text = _describe(p, _objectives[_selected])


## Plain facts from the capture. Scores arrive with the scoring stage, so none are shown here.
func _describe(p: Photo, o: Objective) -> String:
	if p == null:
		return "Missed. This objective earns nothing."
	var out := PackedStringArray()
	out.append("Objective completed." if o.photo == p else "Objective missed. This spare photo fills the slot.")
	if not p.sightings.is_empty():
		var s: Dictionary = p.sightings[0]
		for q in p.sightings:
			if o.accepts(q.kind):
				s = q
				break
		out.append("Main subject: %s, %s, %s." % [s.label.to_lower(), "in focus" if s.sharp > 0.7 else ("slightly soft" if s.sharp > 0.35 else "out of focus"), "large in the frame" if s.span > 0.45 else ("medium in the frame" if s.span > 0.18 else "small in the frame")])
	out.append("Taken at %.1f s with %.1f× zoom%s." % [p.taken_at, p.pose.zoom, " and flash" if p.pose.flash else ""])
	return "\n".join(out)


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed():
		return
	var key := (event as InputEventKey).physical_keycode
	if key >= KEY_1 and key <= KEY_5:
		select(key - KEY_1)
		Sfx.play("toggle", -8.0)
		accept_event()
