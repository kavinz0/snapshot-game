class_name Hud
extends Control
## In-round display. The centre of the screen stays empty; camera readouts appear only while the
## camera is raised.

const CLOSED := preload("res://assets/icons/camera_off.svg")
const SHIELD := preload("res://assets/icons/shield.svg")

var camera: HandheldCamera

var _uses: Label
var _count: Label
var _rows: Array[Dictionary] = []
var _headings: Array[Label] = []
var _timer: Label
var _timer_bar: ProgressBar
var _timer_panel: PanelContainer
var _camera_parts: Array[Control] = []
var _zoom: Label
var _grid: Label
var _focus: Label
var _distance: Label
var _flash: Label
var _dial: Control
var _shutter_ring: Control
var _hint: Label
var _thumb: TextureRect
var _thumb_frame: PanelContainer
var _toast: PanelContainer
var _toast_label: Label
var _toast_icon: TextureRect
var _toast_tween: Tween
var _objective_box: VBoxContainer
var _power_box: VBoxContainer
var _power_ups: PowerUps
var _power_rows: Array[Dictionary] = []
var _safe: PanelContainer
var _safe_text: Label
var _safe_icon: TextureRect
var _locked := false ## the shutter, during a disruption
var _compass: Control
var _needle := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_left()
	_build_timer()
	_build_camera_parts()
	_build_thumb()
	_build_toast()
	_build_extras()


func _pill(icon_id: String, caption: String) -> Array:
	var p := UiKit.panel(UiKit.box(UiKit.PANEL, 14, 14, 7))
	var r := UiKit.row(11)
	r.add_child(UiKit.icon(icon_id, 26))
	var c := UiKit.column(-3)
	var value := UiKit.label("", 22, 720)
	c.add_child(value)
	c.add_child(UiKit.label(caption, 11, 560, UiKit.MUTED))
	r.add_child(c)
	p.add_child(r)
	return [p, value]


func _build_left() -> void:
	var col := UiKit.column(8)
	var top := UiKit.row(8)
	var a := _pill("camera", "CAMERA USES")
	var b := _pill("photos", "OBJECTIVES")
	_uses = a[1]
	_count = b[1]
	top.add_child(a[0])
	top.add_child(b[0])
	col.add_child(top)
	var list := UiKit.panel(UiKit.box(UiKit.PANEL, 14, 12, 9))
	_objective_box = UiKit.column(3)
	list.add_child(_objective_box)
	list.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(list)
	_power_box = UiKit.column(4)
	_power_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(_power_box)
	add_child(col)
	UiKit.pin(col, Control.PRESET_TOP_LEFT)


func _build_timer() -> void:
	_timer_panel = UiKit.panel(UiKit.box(UiKit.PANEL, 14, 20, 6))
	var c := UiKit.column(2)
	_timer = UiKit.label("", 36, 760)
	_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer.custom_minimum_size.x = 150
	c.add_child(_timer)
	_timer_bar = ProgressBar.new()
	_timer_bar.show_percentage = false
	_timer_bar.custom_minimum_size = Vector2(150, 5)
	_timer_bar.max_value = MatchConfig.named().photo_seconds
	_timer_bar.step = 0.0
	_timer_bar.add_theme_stylebox_override("background", UiKit.box(Color(1, 1, 1, 0.16), 3, 0, 0, Color.TRANSPARENT, 0))
	_timer_bar.add_theme_stylebox_override("fill", UiKit.box(UiKit.BLUE, 3, 0, 0, Color.TRANSPARENT, 0))
	c.add_child(_timer_bar)
	var pad := Control.new()
	pad.custom_minimum_size.y = 3
	c.add_child(pad)
	_timer_panel.add_child(c)
	add_child(_timer_panel)
	UiKit.pin(_timer_panel, Control.PRESET_CENTER_TOP)


func _readout(icon_id: String, caption: String, box: Container) -> Label:
	var p := UiKit.panel(UiKit.box(UiKit.PANEL, 11, 13, 6))
	var r := UiKit.row(9)
	r.add_child(UiKit.icon(icon_id, 18))
	var name_label := UiKit.label(caption, 13, 540, UiKit.MUTED)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(name_label)
	var v := UiKit.label("", 16, 680)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.custom_minimum_size.x = 46
	r.add_child(v)
	p.add_child(r)
	p.custom_minimum_size.x = 158
	box.add_child(p)
	return v


func _build_camera_parts() -> void:
	var right := UiKit.column(6)
	_zoom = _readout("zoom", "ZOOM", right)
	_grid = _readout("grid", "GRID", right)
	_flash = _readout("flash", "FLASH", right)
	add_child(right)
	UiKit.pin(right, Control.PRESET_TOP_RIGHT)

	var focus_panel := UiKit.panel(UiKit.box(UiKit.PANEL, 14, 16, 12))
	var c := UiKit.column(8)
	var head := UiKit.row(26)
	var cap := UiKit.label("FOCUS", 13, 560, UiKit.MUTED)
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(cap)
	_focus = UiKit.label("AUTO", 15, 700, UiKit.GREEN)
	head.add_child(_focus)
	c.add_child(head)
	_dial = Control.new()
	_dial.custom_minimum_size = Vector2(196, 16)
	_dial.draw.connect(_draw_dial)
	c.add_child(_dial)
	_distance = UiKit.label("", 13, 520, UiKit.MUTED)
	c.add_child(_distance)
	focus_panel.add_child(c)
	add_child(focus_panel)
	UiKit.pin(focus_panel, Control.PRESET_BOTTOM_LEFT)

	var center := UiKit.column(8)
	center.alignment = BoxContainer.ALIGNMENT_END
	_shutter_ring = Control.new()
	_shutter_ring.custom_minimum_size = Vector2(66, 66)
	_shutter_ring.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_shutter_ring.draw.connect(_draw_shutter)
	center.add_child(_shutter_ring)
	var pill := UiKit.panel(UiKit.box(UiKit.PANEL, 16, 18, 6))
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hint = UiKit.label("", 14, 600)
	pill.add_child(_hint)
	center.add_child(pill)
	add_child(center)
	UiKit.pin(center, Control.PRESET_CENTER_BOTTOM, Vector2(24, 18))
	_camera_parts = [right, focus_panel, _shutter_ring]


func _build_thumb() -> void:
	_thumb_frame = UiKit.panel(UiKit.box(UiKit.INK, 10, 5, 5, Color(1, 1, 1, 0.22)))
	_thumb = TextureRect.new()
	_thumb.custom_minimum_size = Vector2(176, 99)
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb_frame.add_child(_thumb)
	_thumb_frame.visible = false
	add_child(_thumb_frame)
	UiKit.pin(_thumb_frame, Control.PRESET_BOTTOM_RIGHT)


func _build_toast() -> void:
	_toast = UiKit.panel(UiKit.box(Color(UiKit.INK, 0.88), 12, 16, 9))
	var r := UiKit.row(9)
	_toast_icon = UiKit.icon("check", 20, UiKit.GREEN)
	r.add_child(_toast_icon)
	_toast_label = UiKit.label("", 16, 620)
	r.add_child(_toast_label)
	_toast.add_child(r)
	_toast.modulate.a = 0.0
	add_child(_toast)
	UiKit.pin(_toast, Control.PRESET_CENTER_TOP, Vector2(0, 108))


func _build_extras() -> void:
	_safe = UiKit.panel(UiKit.box(UiKit.PANEL, 11, 12, 6))
	var r := UiKit.row(8)
	_safe_icon = UiKit.icon("shield", 18, UiKit.GREEN)
	r.add_child(_safe_icon)
	_safe_text = UiKit.label("", 14, 620)
	r.add_child(_safe_text)
	_safe.add_child(r)
	_safe.visible = false
	add_child(_safe)
	UiKit.pin(_safe, Control.PRESET_CENTER_TOP, Vector2(0, 158))
	_compass = Control.new()
	_compass.custom_minimum_size = Vector2(300, 54)
	_compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass.draw.connect(_draw_compass)
	add_child(_compass)
	UiKit.pin(_compass, Control.PRESET_CENTER_BOTTOM, Vector2(0, 128))


## Carried power-ups with their key, then the running ones with the time they have left.
func show_power_ups(p: PowerUps) -> void:
	_power_ups = p
	for c in _power_box.get_children():
		_power_box.remove_child(c)
		c.queue_free()
	_power_rows.clear()
	for i in p.carried.size():
		_power_row(p.carried[i], Settings.key_label("use_%d" % (i + 1)))
	for id: String in p.running:
		_power_row(id, "")


func _power_row(id: String, key: String) -> void:
	var kind: Dictionary = PowerUps.KINDS[id]
	var on := key == ""
	var p := UiKit.panel(UiKit.box(UiKit.PANEL, 11, 10, 5, Color(kind.color, 0.9) if on else UiKit.LINE))
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var r := UiKit.row(8)
	r.add_child(UiKit.icon(kind.icon, 20, kind.color))
	var l := UiKit.label(kind.title, 14, 600)
	r.add_child(l)
	var note := UiKit.label(key, 14, 700, UiKit.TEXT if on else UiKit.AMBER)
	r.add_child(note)
	p.add_child(r)
	_power_box.add_child(p)
	_power_rows.append({"id": id, "label": l, "note": note, "on": on})


## Every frame from Main: seconds until a disrupted camera works again, and how long nobody can
## disrupt it after that.
func show_status(jammed: float, safe: float) -> void:
	if _locked != (jammed > 0.0):
		_locked = jammed > 0.0
		_shutter_ring.queue_redraw()
	_safe.visible = jammed > 0.0 or safe > 0.0
	if not _safe.visible:
		return
	_safe_icon.texture = CLOSED if jammed > 0.0 else SHIELD
	_safe_icon.modulate = UiKit.AMBER if jammed > 0.0 else UiKit.GREEN
	_safe_text.text = "Camera back in %d s" % ceili(jammed) if jammed > 0.0 else "Safe for %d s" % ceili(safe)


func status_text() -> String:
	return _safe_text.text if _safe.visible else ""


func _draw_compass() -> void:
	if _needle.is_empty():
		return
	var c := Vector2(_compass.size.x * 0.5, 14.0)
	var a: float = _needle.angle
	var col: Color = PowerUps.KINDS.subject_compass.color
	_compass.draw_circle(c, 14.0, Color(UiKit.INK, 0.75), true, -1.0, true)
	var up := Vector2.UP.rotated(a)
	var side := up.orthogonal()
	_compass.draw_colored_polygon(PackedVector2Array([c + up * 11.0, c - up * 7.0 + side * 7.0, c - up * 3.0, c - up * 7.0 - side * 7.0]), col)
	var text := "%s   %d m" % [_needle.title, roundi(_needle.distance)]
	var font := UiKit.font(620)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	_compass.draw_style_box(UiKit.box(UiKit.PANEL, 8, 0, 0, Color.TRANSPARENT, 0), Rect2(c.x - w * 0.5 - 10.0, 32.0, w + 20.0, 22.0))
	_compass.draw_string(font, Vector2(c.x - w * 0.5, 48.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.TEXT)


func show_objectives(list: Array[Objective]) -> void:
	for c in _objective_box.get_children():
		c.queue_free()
	_rows.clear()
	_headings.clear()
	var with_others := list.any(func(o: Objective) -> bool: return o.shared)
	for i_list in list.size():
		var o := list[i_list]
		if with_others and (i_list == 0 or o.shared != list[i_list - 1].shared):
			_add_heading(o.shared)
		var r := UiKit.row(10)
		var i := UiKit.icon(o.icon, 21)
		r.add_child(i)
		var l := UiKit.label(o.title, 15, 520)
		l.custom_minimum_size.y = 25
		r.add_child(l)
		_objective_box.add_child(r)
		_rows.append({"icon": i, "label": l, "row": r, "base": o.icon, "done": false})


## Shared objectives have two people beside them, individual ones a single person, also when the
## list is folded.
func _add_heading(shared: bool) -> void:
	if not shared:
		var gap := Control.new()
		gap.custom_minimum_size.y = 5
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_objective_box.add_child(gap)
	var r := UiKit.row(8)
	var color := UiKit.ICE if shared else UiKit.MUTED
	r.add_child(UiKit.icon("people" if shared else "person", 16, color))
	var l := UiKit.label("Shared by everyone" if shared else "Only yours", 13, 620, color)
	r.add_child(l)
	_objective_box.add_child(r)
	_headings.append(l)


func headings() -> Array:
	return _headings.map(func(l: Label) -> String: return l.text)


func update_round(r: PhotoRound) -> void:
	_uses.text = str(r.uses_left)
	_uses.add_theme_color_override("font_color", UiKit.AMBER if r.uses_left <= 2 else UiKit.TEXT)
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		var o := r.objectives[i]
		var done := o.done() and not o.photo.waiting
		if row.done and not done: # somebody else got that subject first
			row.done = false
			row.icon.texture = load("res://assets/icons/%s.svg" % row.base)
			row.icon.modulate = UiKit.TEXT
			row.label.add_theme_color_override("font_color", UiKit.TEXT)
		if done and not row.done:
			row.done = true
			row.icon.texture = load("res://assets/icons/photos.svg")
			row.icon.modulate = UiKit.GREEN
			row.label.add_theme_color_override("font_color", UiKit.MUTED)
			row.row.pivot_offset = Vector2(0, 12)
			var t := create_tween()
			row.row.scale = Vector2(1.08, 1.08)
			t.tween_property(row.row, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_count.text = "%d / %d" % [done_count(), r.objectives.size()]
	_shutter_ring.queue_redraw()


func done_count() -> int:
	return _rows.filter(func(r: Dictionary) -> bool: return r.done).size()


## `total` is the full length of the phase, for the bar.
func set_time(left: float, total: float) -> void:
	_timer_bar.max_value = total
	var s := ceili(left)
	_timer.text = MatchConfig.clock_text(left)
	_timer_bar.value = left
	var urgent := s <= 5
	var close := s <= 10
	var col := UiKit.RED if urgent else (UiKit.AMBER if close else UiKit.TEXT)
	_timer.add_theme_color_override("font_color", col)
	# Urgency is also size and rhythm, never colour alone.
	var beat := left - floorf(left)
	var told := s + 1 in MatchConfig.notices(total) # the second after "30 seconds left"
	var k := (0.10 if urgent or told else 0.05) * beat * beat if close or told else 0.0
	_timer_panel.pivot_offset = Vector2(_timer_panel.size.x * 0.5, 0)
	_timer_panel.scale = Vector2.ONE * (1.0 + k + (0.12 if urgent else 0.0))


func set_photo(tex: Texture2D) -> void:
	_thumb.texture = tex
	_thumb_frame.visible = true
	_thumb_frame.pivot_offset = _thumb_frame.size
	_thumb_frame.scale = Vector2(1.35, 1.35)
	var t := create_tween()
	t.tween_property(_thumb_frame, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)


func clear_photo() -> void:
	_thumb_frame.visible = false


func toast(text: String, good: bool) -> void:
	_toast_label.text = text
	_toast_icon.texture = load("res://assets/icons/%s.svg" % ("check" if good else "focus"))
	_toast_icon.modulate = UiKit.GREEN if good else UiKit.AMBER
	if _toast_tween:
		_toast_tween.kill()
	_toast.reset_size()
	_toast.position.x = (size.x - _toast.size.x) * 0.5
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.5)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.25)


func _process(_delta: float) -> void:
	if camera == null or not visible:
		return
	var a := camera.amount
	# While framing, the list folds to icons so it never sits over the picture.
	for row in _rows:
		row.label.visible = not camera.raised
	for l in _headings:
		l.visible = not camera.raised
	for p in _camera_parts:
		p.modulate.a = a
		p.visible = a > 0.01
	_hint.get_parent().visible = not (_locked and camera.raised)
	_hint.text = ("LEFT CLICK TO DISRUPT A PLAYER, COSTS ONE CAMERA USE" if camera.targeting else "LEFT CLICK TO TAKE PHOTO") if camera.raised else "RIGHT CLICK TO RAISE CAMERA"
	for r in _power_rows:
		r.label.visible = not camera.raised
		if r.on and _power_ups.running.has(r.id):
			r.note.text = "%d s" % ceili(_power_ups.running[r.id] - _power_ups._main.director.now)
	var needle := _power_ups.compass() if _power_ups else {}
	if not needle.is_empty() or not _needle.is_empty():
		_needle = needle
		_compass.queue_redraw()
	if a <= 0.01:
		return
	_zoom.text = "%.1f×" % camera.zoom
	_grid.text = "ON" if camera.grid else "OFF"
	_flash.text = "ON" if camera.flash else "OFF"
	_flash.add_theme_color_override("font_color", UiKit.AMBER if camera.flash else UiKit.TEXT)
	match camera.focus_mode:
		HandheldCamera.Focus.AUTO: _set_focus("AUTO", UiKit.GREEN)
		HandheldCamera.Focus.HUNTING: _set_focus("FOCUSING", UiKit.TEXT)
		HandheldCamera.Focus.MANUAL: _set_focus("MANUAL", UiKit.AMBER)
	_distance.text = "Focused at far distance" if camera.focus > 90.0 else "Focused at %.1f m" % camera.focus
	_dial.queue_redraw()


func _set_focus(text: String, col: Color) -> void:
	_focus.text = text
	_focus.add_theme_color_override("font_color", col)


func _draw_dial() -> void:
	var w := _dial.size.x
	var y := 8.0
	var t := inverse_lerp(log(0.6), log(200.0), log(camera.focus)) * w
	_dial.draw_line(Vector2(0, y), Vector2(w, y), Color(1, 1, 1, 0.22), 6.0, true)
	_dial.draw_line(Vector2(0, y), Vector2(t, y), UiKit.TEXT, 6.0, true)
	_dial.draw_circle(Vector2(t, y), 7.0, UiKit.TEXT, true, -1.0, true)


func _draw_shutter() -> void:
	var c := _shutter_ring.size * 0.5
	_shutter_ring.draw_circle(c, 32.0, Color(UiKit.INK, 0.8), true, -1.0, true)
	_shutter_ring.draw_arc(c, 28.5, 0, TAU, 48, UiKit.TEXT, 2.5, true)
	_shutter_ring.draw_circle(c, 23.5, UiKit.TEXT if _uses.text != "0" and not _locked else UiKit.MUTED.darkened(0.4), true, -1.0, true)
