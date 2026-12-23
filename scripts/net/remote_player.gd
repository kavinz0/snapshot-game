class_name RemotePlayer
extends Node3D
## Another player in the park. Drawn a quarter of a second in the past, between two positions that
## are both known, so it moves smoothly however unevenly packets arrive.

enum { RAISED = 1, LOW = 2, AIR = 4 }

const BEHIND := 0.25
const GUESS := 0.2 ## how long to carry on in a straight line when nothing arrives
const TOO_CLOSE := 0.7 ## players can walk through each other; nobody wants to see one from inside
const COLORS := [Color("e8574e"), Color("4a90e2"), Color("f2b33d"), Color("57b86b"), Color("a56fd6"), Color("ef8a3c"), Color("3fbfb4"), Color("e47bb0")]

var slot := 0
var title := ""
var safe_until := -1.0 ## match time; nobody can disrupt this player before
var jammed_until := -1.0 ## match time; their camera is locked until then
var shown_until := -1.0 ## seen through walls by whoever disrupted them

var _past: Array[Dictionary] = []
var _mat: ShaderMaterial
var _tag: Label3D
var _stride := 0.0
var _walk := 0.0
var _raise := 0.0
var _low := 0.0


func _init(number: int, player_name: String, light_map: Texture2D) -> void:
	slot = number
	title = player_name
	_mat = cloth(slot, light_map)
	var m := MeshInstance3D.new()
	m.mesh = load(EvergreenPark.DIR + "meshes/photographer.res")
	m.material_override = _mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.extra_cull_margin = 0.6
	m.layers = PhotoCapture.EXTRAS_LAYER
	add_child(m)
	_tag = Label3D.new()
	_tag.text = player_name
	_tag.font = UiKit.font(680)
	_tag.font_size = 40
	_tag.outline_size = 12
	_tag.outline_modulate = Color(0.05, 0.06, 0.08, 0.7)
	_tag.modulate = COLORS[slot % COLORS.size()].lightened(0.45)
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.pixel_size = 0.0055
	_tag.layers = PhotoCapture.EXTRAS_LAYER
	_tag.visibility_range_end = 45.0
	add_child(_tag)
	visible = false


static func cloth(number: int, light_map: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/player.gdshader")
	m.set_shader_parameter("light_map", light_map)
	m.set_shader_parameter("tint", COLORS[number % COLORS.size()])
	return m


func heard(m: Dictionary) -> void:
	if not _past.is_empty() and m.time <= _past[-1].time:
		return # late or repeated
	_past.append(m)
	if _past.size() > 24:
		_past.pop_front()


func forget() -> void:
	_past.clear()
	visible = false


## Where this player was at a moment of the match.
func at(time: float) -> Dictionary:
	if _past.is_empty():
		return {}
	while _past.size() > 2 and _past[1].time <= time:
		_past.pop_front()
	var a := _past[0]
	if _past.size() == 1 or time <= a.time:
		return {"at": a.at, "yaw": a.yaw, "pitch": a.pitch, "flags": a.flags, "speed": 0.0}
	var b := _past[1]
	var span: float = maxf(b.time - a.time, 0.001)
	var k: float = minf((time - a.time) / span, 1.0 + GUESS / span)
	var speed := Vector2(b.at.x - a.at.x, b.at.z - a.at.z).length() / span
	return {"at": (a.at as Vector3).lerp(b.at, k), "yaw": lerp_angle(a.yaw, b.yaw, minf(k, 1.0)), "pitch": lerpf(a.pitch, b.pitch, minf(k, 1.0)), "flags": b.flags if k > 0.5 else a.flags, "speed": speed if (time - b.time) < GUESS else 0.0}


func draw_at(time: float, delta: float) -> void:
	var p := at(time - BEHIND)
	visible = not p.is_empty()
	if not visible:
		return
	var ease_by := 1.0 - exp(-delta * 12.0)
	position = p.at
	var eye := get_viewport().get_camera_3d().global_position
	visible = Vector2(eye.x - position.x, eye.z - position.z).length() > TOO_CLOSE
	rotation.y = p.yaw
	_walk = lerpf(_walk, 0.0 if p.flags & AIR else clampf(p.speed / 7.0, 0.0, 1.0), ease_by)
	_raise = lerpf(_raise, 1.0 if p.flags & RAISED else 0.0, ease_by)
	_low = lerpf(_low, 1.0 if p.flags & LOW else 0.0, ease_by)
	_stride = fposmod(_stride + p.speed * delta / 2.6, 1.0)
	for v: Array in [["stride", _stride], ["walk", _walk], ["raise", _raise], ["low", _low], ["pitch", p.pitch]]:
		_mat.set_shader_parameter(v[0], v[1])
	_tag.position.y = 2.05 - _low * 0.46
	var safe := time < safe_until
	var shown := time < shown_until
	_tag.text = title + ("\ndisrupted" if time < jammed_until else "\nsafe" if safe else "")
	_tag.no_depth_test = shown
	_tag.visibility_range_end = 0.0 if shown else 45.0
	# Up close the name keeps its size on the screen instead of filling it.
	var far := global_position.distance_to(eye)
	_tag.pixel_size = 0.0055 * (maxf(far / 14.0, 1.0) if shown and far > 14.0 else clampf(far / 6.0, 0.15, 1.0))


## The middle of the body, for aiming at.
func chest() -> Vector3:
	return global_position + Vector3(0, 1.15 - _low * 0.46, 0)
