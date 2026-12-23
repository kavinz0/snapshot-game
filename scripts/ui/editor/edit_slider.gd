class_name EditSlider
extends Control
## One row of the editor: icon, name, track, number. While dragging, the knob is the pointer: no
## easing, and it keeps the spot where it was grabbed. Jumps made by presets, undo or keys glide.
## Wheel = fine steps. Double-click = back to zero.

signal moved(value: float)
signal released ## the drag, click or wheel turn ended
signal picked ## the player touched this row

const KNOB := 8.0
const TRACK_FROM := 0.395 ## leaves "Temperature" clear of a knob at the far left

var caption := ""
var icon: Texture2D
var lowest := -100.0
var highest := 100.0
var step := 5.0
var fine := 1.0
var show_value := func(v: float) -> String: return "%+d" % roundi(v)
var enabled := true: set = _set_enabled
var chosen := false: set = _set_chosen

var value := 0.0
var _shown := 0.0
var _glow := 0.0
var _hover := false
var _drag := false
var _grab := 0.0
var _wheel := 0.0
var _last_notch := 0


static func for_adjustment(id: String) -> EditSlider:
	var a: Dictionary = PhotoEdit.ADJUSTMENTS[id]
	var s := EditSlider.new()
	s.caption = a.label
	s.icon = load("res://assets/icons/%s.svg" % id)
	s.lowest = a.min
	s.highest = a.max
	s.step = a.step
	s.fine = a.fine
	s.show_value = func(v: float) -> String: return PhotoEdit.show_value(id, v)
	return s


func _init() -> void:
	custom_minimum_size.y = 34
	size_flags_vertical = SIZE_EXPAND_FILL
	size_flags_horizontal = SIZE_EXPAND_FILL


func _ready() -> void:
	mouse_entered.connect(func() -> void: _wake(true))
	mouse_exited.connect(func() -> void: _wake(false))
	set_process(false)


func _wake(over: bool) -> void:
	_hover = over
	set_process(true)


func _set_enabled(on: bool) -> void:
	enabled = on
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if on else CURSOR_ARROW
	if not on:
		_drag = false
	queue_redraw()


func _set_chosen(on: bool) -> void:
	chosen = on
	queue_redraw()


## Follows a change made elsewhere. The knob glides there unless the player is holding it.
func follow(v: float) -> void:
	if v == value:
		return
	value = v
	if _drag or Settings.reduced_effects:
		_shown = v
	set_process(true)
	queue_redraw()


func nudge(direction: int, small: bool) -> void:
	if enabled:
		_send(value + direction * (fine if small else step))


func _track() -> Vector2: # left and right ends
	return Vector2(size.x * TRACK_FROM, size.x - 58.0)


func _x(v: float) -> float:
	var t := _track()
	return lerpf(t.x, t.y, inverse_lerp(lowest, highest, v))


func _send(v: float) -> void:
	v = clampf(snappedf(v, fine), lowest, highest)
	if v == value:
		return
	var notch := roundi((v - lowest) / (highest - lowest) * 10.0)
	if notch != _last_notch or v == 0.0:
		Sfx.play("zoom_tick", -9.0 if v == 0.0 else -17.0, 0.9 + notch * 0.02)
		_last_notch = notch
	value = v
	set_process(true)
	queue_redraw()
	moved.emit(v)


func _gui_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				picked.emit()
				var t := _track()
				if b.double_click:
					_send(0.0)
					released.emit()
				elif b.position.x > t.x - 14.0 and b.position.x < t.y + 14.0:
					_drag = true
					_grab = _x(value) - b.position.x if absf(_x(value) - b.position.x) < KNOB * 2.2 else 0.0
					_follow_pointer(b.position.x)
			elif _drag:
				_drag = false
				released.emit()
			_wake(_hover)
			accept_event()
		elif b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			# Trackpads send many small turns; add them up to whole fine steps.
			_wheel += (b.factor if b.factor > 0.0 else 1.0) * (1.0 if b.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
			if absf(_wheel) >= 1.0:
				picked.emit()
				_send(value + int(_wheel) * fine)
				_wheel -= int(_wheel)
			accept_event()
	elif event is InputEventMouseMotion and _drag:
		_follow_pointer((event as InputEventMouseMotion).position.x)
		accept_event()


func _follow_pointer(x: float) -> void:
	var t := _track()
	var v := lerpf(lowest, highest, clampf(inverse_lerp(t.x, t.y, x + _grab), 0.0, 1.0))
	if lowest < 0.0 and absf(v) < (highest - lowest) * 0.014:
		v = 0.0 # a small catch at zero, so "untouched" is easy to find again
	_send(v)
	_shown = value


func _process(delta: float) -> void:
	var ease_out := 1.0 - exp(-delta * 20.0)
	if _drag:
		_shown = value
	else:
		_shown = lerpf(_shown, value, ease_out)
	var glow := 1.0 if _drag else (0.55 if _hover and enabled else 0.0)
	_glow = lerpf(_glow, glow, 1.0 - exp(-delta * 26.0))
	if absf(_shown - value) < (highest - lowest) * 0.0008 and absf(_glow - glow) < 0.01:
		_shown = value
		_glow = glow
		set_process(_drag)
	queue_redraw()


func _draw() -> void:
	var mid := size.y * 0.5
	var fade := 1.0 if enabled else 0.38
	if chosen and enabled:
		draw_style_box(UiKit.flat(Color(1, 1, 1, 0.055), 8), Rect2(4, 1, size.x - 8, size.y - 2))
	draw_texture_rect(icon, Rect2(14, mid - 10, 20, 20), false, Color(UiKit.ICON, fade))
	var font := UiKit.font(540)
	draw_string(font, Vector2(46, mid + 5.5), caption, HORIZONTAL_ALIGNMENT_LEFT, size.x * TRACK_FROM - 52, 15, Color(UiKit.TEXT, fade))
	var t := _track()
	var x := _x(_shown)
	draw_style_box(UiKit.flat(Color("2c2e3a"), 3), Rect2(t.x, mid - 3, t.y - t.x, 6))
	draw_style_box(UiKit.flat(Color("50525f").lerp(UiKit.BLUE, clampf(_glow + (0.55 if chosen else 0.0), 0.0, 1.0) if enabled else 0.0), 3), Rect2(t.x, mid - 3, maxf(x - t.x, 6.0), 6))
	if lowest < 0.0:
		draw_rect(Rect2(_x(0.0) - 0.75, mid + 6.5, 1.5, 4), Color(1, 1, 1, 0.22 * fade))
	if enabled:
		draw_circle(Vector2(x, mid + 1.0), KNOB + _glow * 1.5, Color(0, 0, 0, 0.35), true, -1.0, true)
	draw_circle(Vector2(x, mid), KNOB - 0.5 + _glow * 1.5, Color.WHITE if enabled else Color("6a6d77"), true, -1.0, true)
	draw_string(font, Vector2(size.x - 58, mid + 5.5), show_value.call(value), HORIZONTAL_ALIGNMENT_RIGHT, 48, 15, Color(UiKit.TEXT if value != 0.0 else UiKit.MUTED, fade))
