class_name SubjectMarks
extends Control
## Shows which subjects are out of reach: a thin ring with slightly greyed ground around them, and
## for whoever is near a small dial that counts the seconds. A green check when they are free again.
## Rings lie in the park on the layer that photographs leave out; dials are drawn over the picture.

const RADIUS := 2.5
const RING_RANGE := 60.0 ## metres
const DIAL_RANGE := 25.0
const GROW := 0.45 ## seconds
const CLOSED := preload("res://assets/icons/camera_off.svg")
const OPEN := preload("res://assets/icons/check.svg")
const FREE_FOR := 1.3 ## seconds in which the sign that it is free again stays

var _main: Main
var _park: Node3D
var _marks := {} ## subject id -> {subject, ring, born, freed, sight, clear}
var _next_sight := 0.0


func _init(main: Main, park: Node3D) -> void:
	_main = main
	_park = park


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


## Subject id -> ring, for tests.
func rings() -> Dictionary:
	var out := {}
	for id: String in _marks:
		if _marks[id].ring.visible:
			out[id] = _marks[id].ring
	return out


## Subject id -> what its dial says, for tests.
func dials() -> Dictionary:
	var out := {}
	for id: String in _marks:
		if _near(_marks[id]):
			out[id] = "check" if _marks[id].freed >= 0.0 else str(_seconds(id))
	return out


func is_near(id: String) -> bool:
	return _marks.has(id) and _near(_marks[id])


func clear() -> void:
	for m: Dictionary in _marks.values():
		m.ring.queue_free()
	_marks.clear()
	queue_redraw()


func _seconds(id: String) -> int:
	return ceili(_main.contest.left(id, _main.director.since_start()))


func _far(m: Dictionary) -> float:
	return m.subject.global_position.distance_to(_main.player.global_position)


func _near(m: Dictionary) -> bool:
	return _far(m) < DIAL_RANGE


func _process(delta: float) -> void:
	if _main.director.phase != MatchDirector.Phase.PHOTOGRAPHY:
		if not _marks.is_empty():
			clear()
		return
	var time := _main.director.since_start()
	for id in _main.contest.busy(time):
		if not _marks.has(id) or _marks[id].freed >= 0.0:
			_add(id, time)
	if _marks.is_empty():
		return
	var look := time >= _next_sight
	if look:
		_next_sight = time + 0.2
	var eye := _main.camera.global_position
	for id: String in _marks.keys():
		var m: Dictionary = _marks[id]
		if m.freed < 0.0 and _main.contest.is_free(id, time):
			m.freed = time
			_main.subject_free(id)
		if m.freed >= 0.0 and time - m.freed > FREE_FOR:
			m.ring.queue_free()
			_marks.erase(id)
			continue
		if look: # behind a tree there is nothing to point at
			m.clear = _near(m) and _main.clear_line(eye, m.subject.global_position + Vector3(0, m.subject.half.y, 0))
		m.sight = move_toward(m.sight, 1.0 if m.clear else 0.0, delta / 0.15)
		_place_ring(m, id, time)
	queue_redraw()


func _add(id: String, time: float) -> void:
	if _marks.has(id): # taken again while the last sign is still there
		_marks[id].ring.queue_free()
	var s := _main.subject(id)
	if s == null:
		return
	_marks[id] = {"subject": s, "ring": make_ring(), "born": time, "freed": -1.0, "sight": 0.0, "clear": false}
	_park.add_child(_marks[id].ring)
	_next_sight = 0.0


static func make_ring() -> MeshInstance3D:
	var r := MeshInstance3D.new()
	var square := PlaneMesh.new()
	square.size = Vector2.ONE * RADIUS * 2.8 # room to widen when it is free again
	r.mesh = square
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ring.gdshader")
	mat.render_priority = 1 # after the water it may lie on
	r.material_override = mat
	r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.layers = PhotoCapture.EXTRAS_LAYER
	return r


func _place_ring(m: Dictionary, id: String, time: float) -> void:
	var ring: MeshInstance3D = m.ring
	ring.visible = _far(m) < RING_RANGE
	if not ring.visible:
		return
	var at: Vector3 = m.subject.global_position
	var data := _main.park.data
	var ground := data.height_at(at.x, at.z)
	var up := Vector3.UP
	if ground > ParkData.WATER_Y: # lies on the slope that the animal stands on
		up = Vector3(data.height_at(at.x - RADIUS, at.z) - data.height_at(at.x + RADIUS, at.z), RADIUS * 2.0, data.height_at(at.x, at.z - RADIUS) - data.height_at(at.x, at.z + RADIUS)).normalized()
	var side := up.cross(Vector3.BACK).normalized()
	ring.global_transform = Transform3D(Basis(side, up, side.cross(up)), Vector3(at.x, maxf(ground, ParkData.WATER_Y) + 0.07, at.z))
	var calm := Settings.reduced_effects
	var grown := 1.0 if calm else ease(clampf((time - m.born) / GROW, 0.0, 1.0), 0.35)
	var strong := 1.0
	var tint := Color.WHITE
	var left := _main.contest.left(id, time)
	var coming := 1.0 - clampf(left / _main.contest.config.recover_seconds, 0.0, 1.0) # the last moments before it is free
	tint = tint.lerp(UiKit.ICE, coming)
	if m.freed >= 0.0:
		var t := clampf((time - m.freed) / FREE_FOR, 0.0, 1.0)
		tint = UiKit.GREEN
		strong = 1.0 - t
		grown = 1.0 if calm else 1.0 + 0.36 * ease(t, 0.4)
	var mat: ShaderMaterial = ring.material_override
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("grown", grown / 1.4)
	mat.set_shader_parameter("ground", 1.0 - coming)
	mat.set_shader_parameter("line", strong)


func _draw() -> void:
	var lens := _main.camera.lens
	for id: String in _marks:
		var m: Dictionary = _marks[id]
		if m.sight <= 0.0:
			continue
		var top: Vector3 = m.subject.global_position + Vector3(0, m.subject.half.y + 0.35, 0)
		if lens.is_position_behind(top):
			continue
		var at := lens.unproject_position(top) + Vector2(0, -34)
		if Rect2(Vector2.ZERO, size).has_point(at):
			_dial(at, m, id)


func _dial(c: Vector2, m: Dictionary, id: String) -> void:
	var a: float = m.sight
	var free: bool = m.freed >= 0.0
	if free:
		a *= 1.0 - clampf((_main.director.since_start() - m.freed - FREE_FOR + 0.3) / 0.3, 0.0, 1.0)
	draw_circle(c, 25.0, Color(UiKit.INK, 0.80 * a), true, -1.0, true)
	var color := UiKit.GREEN if free else UiKit.ICE
	draw_arc(c, 23.0, 0, TAU, 40, Color(1, 1, 1, 0.20 * a), 3.0, true)
	var share := 1.0 if free else _main.contest.left(id, _main.director.since_start()) / _main.contest.config.exhaust_seconds
	draw_arc(c, 23.0, -PI * 0.5, -PI * 0.5 + TAU * minf(share, 1.0), 40, Color(color, a), 3.0, true)
	if free:
		draw_texture_rect(OPEN, Rect2(c - Vector2(13, 13), Vector2(26, 26)), false, Color(color, a))
		return
	draw_texture_rect(CLOSED, Rect2(c + Vector2(-9, -18), Vector2(18, 18)), false, Color(UiKit.TEXT, a))
	var font := UiKit.font(700)
	var text := str(_seconds(id))
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_string(font, c + Vector2(-w * 0.5, 15), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(UiKit.TEXT, a))
