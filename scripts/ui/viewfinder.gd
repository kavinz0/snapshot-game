class_name Viewfinder
extends Control
## Everything drawn over the lens while the camera is up: frame brackets, grid, focus reticle,
## the detected subject and the shutter blades. Drawn in one pass, redrawn only while visible.

const CLOSED := preload("res://assets/icons/camera_off.svg")

var camera: HandheldCamera
var sighting := {}          ## best subject in frame, {} for none
var wanted := false         ## it would complete an open objective
var hint := ""
var jammed := 0.0           ## the share of a disruption that is still to come, 0 when the camera works
var charge := 1.0           ## 1 when this player can disrupt somebody
var ready_in := 0.0         ## seconds until then

var _shutter := 0.0         ## 1 closed
var _closing := false
var _box := Rect2()
var _box_alpha := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The photo area on screen. Mirrors Framing.FRAME_SHARE.
func frame() -> Rect2:
	var h := size.y * Framing.FRAME_SHARE
	var s := Vector2(h * Framing.ASPECT, h)
	return Rect2((size - s) * 0.5, s)


func close_shutter() -> void:
	_shutter = 1.0
	_closing = true
	queue_redraw()


func open_shutter() -> void:
	_closing = false


func _process(delta: float) -> void:
	if camera == null:
		return
	visible = camera.amount > 0.0 or _shutter > 0.0
	if not visible:
		return
	if not _closing:
		_shutter = move_toward(_shutter, 0.0, delta / 0.13)
	var show_box := camera.amount > 0.95 and not sighting.is_empty()
	_box_alpha = move_toward(_box_alpha, 1.0 if show_box else 0.0, delta / 0.10)
	if show_box:
		var f := frame()
		var seen: Rect2 = sighting.seen
		var goal := Rect2(f.position + Vector2(seen.position.x * 0.5 + 0.5, 0.5 - seen.end.y * 0.5) * f.size, seen.size * 0.5 * f.size)
		goal = goal.grow(6.0)
		if goal.size.x < 34.0: goal = goal.grow_individual((34.0 - goal.size.x) * 0.5, 0, (34.0 - goal.size.x) * 0.5, 0)
		if goal.size.y < 34.0: goal = goal.grow_individual(0, (34.0 - goal.size.y) * 0.5, 0, (34.0 - goal.size.y) * 0.5)
		var k := 1.0 if _box_alpha < 0.2 else 1.0 - exp(-22.0 * delta)
		_box = Rect2(_box.position.lerp(goal.position, k), _box.size.lerp(goal.size, k))
	queue_redraw()


func _draw() -> void:
	var a := camera.amount
	var f := frame().grow(lerpf(60.0, 0.0, a))
	# Dim outside the photo a little: what is bright is what you get.
	var shade := Color(0.02, 0.03, 0.05, 0.30 * a)
	draw_rect(Rect2(0, 0, size.x, f.position.y), shade)
	draw_rect(Rect2(0, f.end.y, size.x, size.y - f.end.y), shade)
	draw_rect(Rect2(0, f.position.y, f.position.x, f.size.y), shade)
	draw_rect(Rect2(f.end.x, f.position.y, size.x - f.end.x, f.size.y), shade)
	var white := Color(UiKit.TEXT, a)
	_corners(f, 58.0, 18.0, Color(UiKit.AMBER, a) if camera.targeting else white, 5.0 if camera.targeting else 3.0)
	if camera.grid and not camera.targeting:
		var g := Color(1, 1, 1, 0.20 * a)
		for i in [1, 2]:
			var x: float = f.position.x + f.size.x * i / 3.0
			var y: float = f.position.y + f.size.y * i / 3.0
			draw_line(Vector2(x, f.position.y), Vector2(x, f.end.y), g, 1.0)
			draw_line(Vector2(f.position.x, y), Vector2(f.end.x, y), g, 1.0)
	if jammed > 0.0:
		_recovery(f.get_center(), a)
	elif camera.targeting:
		_crosshair(f.get_center(), a)
	else:
		_reticle(f.get_center(), a)
	if _box_alpha > 0.0 and not sighting.is_empty() and jammed <= 0.0:
		_subject_box()
	if _shutter > 0.0:
		var h := size.y * 0.5 * ease(_shutter, 0.4)
		draw_rect(Rect2(0, 0, size.x, h), Color(0.02, 0.02, 0.03))
		draw_rect(Rect2(0, size.y - h, size.x, h), Color(0.02, 0.02, 0.03))


func _reticle(c: Vector2, a: float) -> void:
	var hunting := camera.focus_mode == HandheldCamera.Focus.HUNTING
	var manual := camera.focus_mode == HandheldCamera.Focus.MANUAL
	var r := 38.0 + (sin(Time.get_ticks_msec() * 0.03) * 5.0 if hunting else 0.0)
	var col := UiKit.AMBER if manual else (UiKit.TEXT if hunting else UiKit.GREEN)
	draw_arc(c, r, 0, TAU, 48, Color(col, 0.75 * a), 2.0, true)
	draw_circle(c, 2.0, Color(UiKit.TEXT, 0.8 * a))
	if manual: # focus ring position, 0.6 m to 200 m
		var t := inverse_lerp(log(0.6), log(200.0), log(camera.focus))
		draw_arc(c, r + 8.0, -PI * 0.75, -PI * 0.75 + PI * 1.5, 40, Color(1, 1, 1, 0.25 * a), 3.0, true)
		draw_arc(c, r + 8.0, -PI * 0.75, -PI * 0.75 + PI * 1.5 * t, 40, Color(col, a), 3.0, true)


## While the camera is disrupted: how long until it works again.
func _recovery(c: Vector2, a: float) -> void:
	draw_circle(c, 40.0, Color(UiKit.INK, 0.82 * a), true, -1.0, true)
	draw_arc(c, 36.0, 0, TAU, 48, Color(1, 1, 1, 0.2 * a), 4.0, true)
	draw_arc(c, 36.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - jammed), 48, Color(UiKit.AMBER, a), 4.0, true)
	draw_texture_rect(CLOSED, Rect2(c - Vector2(15, 15), Vector2(30, 30)), false, Color(UiKit.TEXT, a))
	_caption(c, "CAMERA DISRUPTED", a)


func _caption(c: Vector2, text: String, a: float) -> void:
	var font := UiKit.font(700)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_style_box(UiKit.box(Color(UiKit.INK, 0.82 * a), 8, 0, 0, Color.TRANSPARENT, 0), Rect2(c.x - w * 0.5 - 12.0, c.y + 58.0, w + 24.0, 27.0))
	draw_string(font, c + Vector2(-w * 0.5, 77.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(UiKit.TEXT, a))


func _crosshair(c: Vector2, a: float) -> void:
	var ready := charge >= 1.0
	var col := Color(UiKit.AMBER if ready else UiKit.MUTED, (0.9 if ready else 0.45) * a)
	draw_arc(c, 46.0, 0, TAU, 48, col, 2.0, true)
	if not ready: # recovering after the last one
		draw_circle(c, 40.0, Color(UiKit.INK, 0.45 * a), true, -1.0, true)
		_caption(c, "READY IN %d S" % ceili(ready_in), a)
		draw_arc(c, 46.0, -PI * 0.5, -PI * 0.5 + TAU * charge, 48, Color(UiKit.AMBER, a), 4.0, true)
	for i in 4:
		var d := Vector2.RIGHT.rotated(i * PI * 0.5)
		draw_line(c + d * 32.0, c + d * 58.0, col, 2.0, true)


func _subject_box() -> void:
	var ok: bool = wanted and hint == ""
	var col := (UiKit.AMBER if camera.targeting else UiKit.GREEN) if ok else UiKit.TEXT
	_corners(_box, minf(16.0, _box.size.x * 0.3), 5.0, Color(col, _box_alpha), 2.0)
	var text: String = sighting.label if camera.targeting else sighting.label.capitalize()
	if ok: text += "  ready"
	elif hint != "": text += ": " + hint.to_lower()
	var font := UiKit.font(600)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var f := frame()
	var at := Vector2(clampf(_box.get_center().x - w * 0.5, f.position.x + 14.0, f.end.x - w - 14.0), _box.position.y - 12.0)
	if at.y < f.position.y + 26.0:
		at.y = minf(_box.end.y + 26.0, f.end.y - 14.0)
	draw_style_box(UiKit.box(Color(UiKit.INK, 0.72 * _box_alpha), 7, 0, 0, Color.TRANSPARENT, 0), Rect2(at + Vector2(-9, -16), Vector2(w + 18, 23)))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(col, _box_alpha))


func _corners(r: Rect2, arm: float, bend: float, col: Color, width: float) -> void:
	for i in 4:
		var c := Vector2(r.position.x if i % 3 == 0 else r.end.x, r.position.y if i < 2 else r.end.y)
		var sx := 1.0 if i % 3 == 0 else -1.0
		var sy := 1.0 if i < 2 else -1.0
		var pts := PackedVector2Array([c + Vector2(sx * arm, 0)])
		for j in 7:
			var t := j / 6.0 * PI * 0.5
			pts.append(c + Vector2(sx * bend * (1.0 - sin(t)), sy * bend * (1.0 - cos(t))))
		pts.append(c + Vector2(0, sy * arm))
		draw_polyline(pts, col, width, true)
