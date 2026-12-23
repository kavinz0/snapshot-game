class_name EditStage
extends Control
## The large preview. Wheel zooms at the pointer and dragging pans; with the crop tool open the
## whole photo shows, and the frame can be dragged by its corners or moved.

signal crop_dragged(rect: Rect2)
signal crop_released

const ZOOM_MOST := 4.0
const GRAB := 24.0 ## how close to a corner counts as touching it
const BUTTONS := 54.0 ## height the buttons above the photo need

var zoom := 1.0
var locked := false

var _photo: Photo
var _edit: PhotoEdit
var _original := false
var _framing := false
var _plain := PhotoEdit.new()
var _pan := Vector2.ZERO
var _front := PhotoView.new()
var _back := PhotoView.new()
var _tool := Control.new()
var _empty: VBoxContainer
var _fade: Tween
var _hold := -2 ## what is being dragged: corner 0-3, 4 the whole frame, 5 panning, -2 nothing
var _from := Vector2.ZERO
var _start := Rect2()


func _init() -> void:
	clip_contents = true
	for v: PhotoView in [_back, _front]:
		v.cover = false
		v.corner = 14.0
		add_child(v)
	_back.visible = false
	_tool.mouse_filter = MOUSE_FILTER_IGNORE
	_tool.set_anchors_preset(PRESET_FULL_RECT)
	_tool.draw.connect(_draw_tool)
	add_child(_tool)
	_empty = UiKit.column(8)
	_empty.alignment = BoxContainer.ALIGNMENT_CENTER
	_empty.set_anchors_preset(PRESET_FULL_RECT)
	var cross := UiKit.icon("missed", 40, UiKit.MUTED)
	cross.size_flags_horizontal = SIZE_SHRINK_CENTER
	_empty.add_child(cross)
	for line: Array in [["No photo for this objective", 19, 620, UiKit.TEXT], ["Nothing to edit here. Pick another photo below.", 15, 460, UiKit.MUTED]]:
		var l := UiKit.label(line[0], line[1], line[2], line[3])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_empty.add_child(l)
	add_child(_empty)
	resized.connect(func() -> void: _place())


func show_photo(photo: Photo, edit: PhotoEdit, original: bool, framing: bool) -> void:
	var other := photo != _photo or original != _original or framing != _framing
	if other and _front.texture and _front.visible:
		_cross_fade()
	if photo != _photo:
		zoom = 1.0
		_pan = Vector2.ZERO
	_photo = photo
	_edit = edit
	_original = original
	_framing = framing
	if framing:
		zoom = 1.0
		_pan = Vector2.ZERO
	mouse_default_cursor_shape = CURSOR_ARROW
	_front.visible = photo != null
	_empty.visible = photo == null
	_front.framing = framing
	_front.show_photo(photo, _plain if original else edit)
	_place()


func _cross_fade() -> void:
	_back.texture = _front.texture
	_back.edit = _front.edit.copy() if _front.edit else null
	_back.framing = _front.framing
	_back.position = _front.position
	_back.visible_box = _front.visible_box
	_back.size = _front.size
	_back.refresh()
	_back.visible = true
	_back.modulate.a = 1.0
	_front.modulate.a = 0.0
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(_front, "modulate:a", 1.0, 0.13).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_fade.tween_property(_back, "modulate:a", 0.0, 0.08)
	_fade.tween_callback(func() -> void: _back.visible = false)


func _shape() -> float:
	return PhotoEdit.SOURCE_ASPECT if _original or _framing or _edit == null else _edit.shape()


func photo_rect() -> Rect2:
	# The crop tool leaves room for its corner handles and for the buttons above the photo.
	var area := Rect2(14, BUTTONS, size.x - 28, size.y - BUTTONS - 14) if _framing else Rect2(Vector2.ZERO, size)
	var s := Vector2(minf(area.size.x, area.size.y * _shape()), minf(area.size.y, area.size.x / _shape())) * zoom
	var r := Rect2(area.get_center() - s * 0.5 + _pan, s)
	# With too little spare height for the buttons to sit above the photo, it moves up under them;
	# otherwise they would hang over its edge.
	if not _framing and area.size.y - s.y / zoom < BUTTONS * 2.0:
		r.position.y -= maxf(area.size.y - s.y, 0.0) * 0.5
	return r


func _place() -> void:
	if size.x < 2.0 or _edit == null:
		return
	var s := photo_rect().size
	var room := ((s - size) * 0.5).max(Vector2.ZERO)
	_pan = _pan.clamp(-room, room)
	var r := photo_rect()
	_front.position = r.position
	_front.visible_box = Rect2(Vector2.ZERO, size).intersection(r)
	_front.visible_box.position -= r.position
	_front.size = r.size
	_front.refresh()
	_tool.queue_redraw()


func zoom_by(factor: float, at := size * 0.5) -> void:
	if _framing or _photo == null:
		return
	var was := zoom
	zoom = clampf(zoom * factor, 1.0, ZOOM_MOST)
	if zoom < 1.04:
		zoom = 1.0
	var from_center := at - size * 0.5
	_pan = from_center - (from_center - _pan) * (zoom / was)
	_place()


# --- crop tool ------------------------------------------------------------------------------

func _frame_px() -> Rect2:
	var r := photo_rect()
	var f := _edit.frame()
	return Rect2(r.position + f.position * r.size, f.size * r.size)


func _corners(f: Rect2) -> Array[Vector2]:
	return [f.position, Vector2(f.end.x, f.position.y), f.end, Vector2(f.position.x, f.end.y)]


func _what_is_at(p: Vector2) -> int:
	if locked or _photo == null:
		return -2
	if not _framing:
		return 5 if zoom > 1.0 else -2
	var f := _frame_px()
	var corners := _corners(f)
	for i in 4:
		if corners[i].distance_to(p) < GRAB:
			return i
	return 4 if f.has_point(p) else -2


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMagnifyGesture:
		zoom_by((event as InputEventMagnifyGesture).factor, event.position)
	elif event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				if b.double_click and not _framing:
					zoom_by(2.5 if zoom == 1.0 else 0.01, b.position)
					return
				_hold = _what_is_at(b.position)
				_from = b.position
				_start = _frame_px() if _framing and _edit else Rect2(_pan, Vector2.ZERO)
			elif _hold != -2:
				if _hold <= 4:
					crop_released.emit()
				_hold = -2
			_tool.queue_redraw()
		elif b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var turn := (b.factor if b.factor > 0.0 else 1.0) * (1.0 if b.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
			zoom_by(pow(1.16, turn), b.position)
			accept_event()
	elif event is InputEventMouseMotion:
		var p: Vector2 = event.position
		if _hold == -2:
			var over := _what_is_at(p)
			mouse_default_cursor_shape = [CURSOR_FDIAGSIZE, CURSOR_BDIAGSIZE, CURSOR_FDIAGSIZE, CURSOR_BDIAGSIZE, CURSOR_MOVE, CURSOR_DRAG][over] if over >= 0 else CURSOR_ARROW
		elif _hold == 5:
			_pan = _start.position + p - _from
			_place()
		else:
			_drag_crop(p)


func _drag_crop(p: Vector2) -> void:
	var photo := photo_rect()
	var out: Rect2
	if _hold == 4:
		out = Rect2(_start.position + p - _from, _start.size)
	else:
		var fixed := _corners(_start)[(_hold + 2) % 4]
		var moving := _corners(_start)[_hold] + p - _from
		var side := Vector2(1.0 if _hold in [1, 2] else -1.0, 1.0 if _hold in [2, 3] else -1.0)
		var room := Vector2(photo.end.x - fixed.x if side.x > 0.0 else fixed.x - photo.position.x, photo.end.y - fixed.y if side.y > 0.0 else fixed.y - photo.position.y)
		var least := PhotoEdit.largest(_edit.aspect) * PhotoEdit.MIN_CROP * photo.size
		var s := ((moving - fixed) * side).clamp(least, room.max(least))
		if _edit.aspect > 0.0:
			var w := minf(maxf(s.x, s.y * _edit.aspect), minf(room.x, room.y * _edit.aspect))
			s = Vector2(w, w / _edit.aspect)
		out = Rect2(fixed + Vector2(minf(side.x, 0.0), minf(side.y, 0.0)) * s, s)
	crop_dragged.emit(Rect2((out.position - photo.position) / photo.size, out.size / photo.size))


func _draw_tool() -> void:
	if not _framing or _photo == null or _edit == null:
		return
	var f := _frame_px()
	var shade := Color(0.03, 0.04, 0.05, 0.66)
	var r := Rect2(Vector2.ZERO, size)
	_tool.draw_rect(Rect2(r.position, Vector2(r.size.x, f.position.y)), shade)
	_tool.draw_rect(Rect2(0, f.end.y, r.size.x, r.size.y - f.end.y), shade)
	_tool.draw_rect(Rect2(0, f.position.y, f.position.x, f.size.y), shade)
	_tool.draw_rect(Rect2(f.end.x, f.position.y, r.size.x - f.end.x, f.size.y), shade)
	for k: int in [1, 2]:
		var x := f.position.x + f.size.x * k / 3.0
		var y := f.position.y + f.size.y * k / 3.0
		var thin := Color(1, 1, 1, 0.45 if _hold != -2 else 0.22)
		_tool.draw_line(Vector2(x, f.position.y), Vector2(x, f.end.y), thin, 1.0)
		_tool.draw_line(Vector2(f.position.x, y), Vector2(f.end.x, y), thin, 1.0)
	_tool.draw_rect(f, Color(1, 1, 1, 0.85), false, 1.5)
	var c := _corners(f)
	for i in 4:
		var inward := (f.get_center() - c[i]).sign()
		var color := UiKit.BLUE if _hold == i else Color.WHITE
		_tool.draw_line(c[i] - Vector2(inward.x * 2.0, 0), c[i] + Vector2(inward.x * 22.0, 0), color, 4.0)
		_tool.draw_line(c[i] - Vector2(0, inward.y * 2.0), c[i] + Vector2(0, inward.y * 22.0), color, 4.0)
