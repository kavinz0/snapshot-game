class_name RemotePlayer
extends Node3D
## Another player in the park. Drawn a quarter of a second in the past, between two positions that
## are both known, so it moves smoothly however unevenly packets arrive.

enum { RAISED = 1, LOW = 2, AIR = 4, SLIDE = 8 }

const BEHIND := 0.25
const GUESS := 0.2 ## how long to carry on in a straight line when nothing arrives
const TOO_FAST := 40.0 ## nobody moves like that; they were put somewhere else
const TOO_CLOSE := 0.7 ## players can walk through each other; nobody wants to see one from inside
const NECK := 0.65 ## radians that a head turns before the body follows
const COLORS := [Color("e8574e"), Color("4a90e2"), Color("f2b33d"), Color("57b86b"), Color("a56fd6"), Color("ef8a3c"), Color("3fbfb4"), Color("e47bb0")]

var slot := 0
var title := ""
var safe_until := -1.0 ## match time; nobody can disrupt this player before
var jammed_until := -1.0 ## match time; their camera is locked until then
var shown_until := -1.0 ## seen through walls by whoever disrupted them

var _past: Array[Dictionary] = []
var _mat: ShaderMaterial
var _tag: Label3D
var park: ParkData ## what is underfoot; without it, steps are silent
var steps := 0.0 ## like PlayerController.steps
## How the shader draws the body: `way` the legs swing, `swing` how far in radians, `walk` 0 to 1,
## `hop` metres between two steps, `lean` to the side and forwards.
var body := {"way": Vector2(0, 1), "swing": 0.0, "walk": 0.0, "hop": 0.0, "lean": Vector2.ZERO, "raise": 0.0, "low": 0.0, "slide": 0.0, "air": 0.0, "breath": 0.0, "twist": 0.0, "pitch": 0.0}
var _going := Vector3.ZERO
var _pace := 0.0
var _landing := 0.0 ## 1 in the moment of touching the ground, then falling to 0
var _crouch := 0.0
var _clock := 0.0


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


## What others need to know to draw this player.
static func flags_of(p: PlayerController, raised: bool) -> int:
	return (RAISED if raised else 0) | (LOW if p.crouching or p.sliding else 0) | (0 if p.is_on_floor() else AIR) | (SLIDE if p.sliding else 0)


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


## Where this player was at a moment of the match. Between two known positions it follows the curve
## that also fits the ones before and after them, so that nobody turns a corner ten times a second.
func at(time: float) -> Dictionary:
	if _past.is_empty():
		return {}
	while _past.size() > 3 and _past[2].time <= time:
		_past.pop_front()
	var i := 1 if _past.size() > 2 and _past[1].time <= time else 0
	var a := _past[i]
	if _past.size() == i + 1 or time <= a.time:
		return {"at": a.at, "yaw": a.yaw, "pitch": a.pitch, "flags": a.flags, "speed": 0.0, "going": Vector3.ZERO}
	var b := _past[i + 1]
	var span: float = maxf(b.time - a.time, 0.001)
	var k: float = minf((time - a.time) / span, 1.0 + GUESS / span)
	var way: Vector3 = b.at - a.at
	var spot: Vector3 = a.at + way * k
	if k < 1.0 and way.length() < span * TOO_FAST:
		var from := _speed_at(i, way / span)
		var to := _speed_at(i + 1, way / span)
		spot = (a.at as Vector3).bezier_interpolate(a.at + from * span / 3.0, b.at - to * span / 3.0, b.at, k)
	var going := way / span * (1.0 if time - b.time < GUESS else 0.0)
	return {"at": spot, "yaw": lerp_angle(a.yaw, b.yaw, minf(k, 1.0)), "pitch": lerpf(a.pitch, b.pitch, minf(k, 1.0)), "flags": b.flags if k > 0.5 else a.flags, "speed": Vector2(going.x, going.z).length(), "going": going}


## How somebody was moving when they were at this known position: the average of the way there and
## the way on. `else_this` where one of them is missing, or somebody was put elsewhere.
func _speed_at(i: int, else_this: Vector3) -> Vector3:
	if i == 0 or i + 1 >= _past.size():
		return else_this
	var before := _past[i - 1]
	var after := _past[i + 1]
	var here := _past[i]
	var there: Vector3 = (here.at - before.at) / maxf(here.time - before.time, 0.001)
	var on: Vector3 = (after.at - here.at) / maxf(after.time - here.time, 0.001)
	return else_this if maxf(there.length(), on.length()) > TOO_FAST else (there + on) * 0.5


func draw_at(time: float, delta: float) -> void:
	var p := at(time - BEHIND)
	visible = not p.is_empty()
	if not visible:
		return
	animate(p, delta)
	var eye := get_viewport().get_camera_3d().global_position
	visible = Vector2(eye.x - position.x, eye.z - position.z).length() > TOO_CLOSE
	for name_of: String in body:
		_mat.set_shader_parameter(name_of, body[name_of])
	_mat.set_shader_parameter("stride", fposmod(steps * 0.5, 1.0))
	_tag.position.y = 2.05 - body.low * 0.46
	var safe := time < safe_until
	var shown := time < shown_until
	_tag.text = title + ("\ndisrupted" if time < jammed_until else "\nsafe" if safe else "")
	_tag.no_depth_test = shown
	_tag.visibility_range_end = 0.0 if shown else 45.0
	# Up close the name keeps its size on the screen instead of filling it.
	var far := global_position.distance_to(eye)
	_tag.pixel_size = 0.0055 * (maxf(far / 14.0, 1.0) if shown and far > 14.0 else clampf(far / 6.0, 0.15, 1.0))


## Puts the body into the posture of somebody who is and moves like `p`, one moment later.
func animate(p: Dictionary, delta: float) -> void:
	position = p.at
	_clock += delta
	var quick := 1.0 - exp(-delta * 14.0)
	var soft := 1.0 - exp(-delta * 7.0)
	var flying: bool = p.flags & AIR != 0
	var sliding: bool = p.flags & SLIDE != 0
	var speed: float = 0.0 if flying or sliding else p.speed
	_pace = lerpf(_pace, speed, 1.0 if absf(speed - _pace) < 0.01 else quick)

	# The head turns first. The body follows when it has to, when it walks, or behind a camera.
	var turned := wrapf(p.yaw - rotation.y, -PI, PI)
	if _pace > 0.6 or p.flags & RAISED:
		turned = lerpf(turned, 0.0, quick)
	elif absf(turned) > NECK - 0.05:
		turned = lerpf(turned, signf(turned) * (NECK - 0.15), quick)
	rotation.y = p.yaw - turned
	body.twist = turned
	body.pitch = p.pitch

	var push: Vector3 = (p.going - _going) / maxf(delta, 0.001)
	_going = p.going
	var home := Basis(Vector3.UP, -rotation.y)
	var way := home * (p.going as Vector3)
	if p.speed > 0.3 and not flying:
		body.way = Vector2(way.x, -way.z).normalized()
	push = home * push.limit_length(14.0)
	body.lean = (body.lean as Vector2).lerp(Vector2(push.x, -push.z) * 0.012 + Vector2(0, 0.13 * clampf(_pace / 7.0, 0.0, 1.0)) * body.way.y, soft)
	body.swing = Gait.swing(_pace)
	body.walk = clampf(_pace / 7.0, 0.0, 1.0)
	body.hop = 0.07 * clampf((_pace - 3.6) / 3.0, 0.0, 1.0)

	if body.air > 0.5 and not flying:
		_landing = 1.0
	body.air = lerpf(body.air, 1.0 if flying else 0.0, quick if flying else 1.0)
	_landing = move_toward(_landing, 0.0, delta / 0.3)
	body.raise = lerpf(body.raise, 1.0 if p.flags & RAISED else 0.0, quick)
	body.slide = lerpf(body.slide, 1.0 if sliding else 0.0, quick)
	_crouch = lerpf(_crouch, 1.0 if p.flags & LOW else 0.0, quick)
	body.low = maxf(_crouch, sin(_landing * PI) * 0.5)
	body.breath = sin(_clock * 1.7 + slot) * (1.0 - body.walk)

	var was := floorf(steps)
	steps += speed * delta / Gait.step_length(maxf(speed, 0.5))
	if floorf(steps) > was or _landing == 1.0:
		_hear_step(1.6 if _landing == 1.0 else clampf(_pace / Gait.JOG, 0.35, 1.5) * (0.6 if _crouch > 0.5 else 1.0))


func _hear_step(force: float) -> void:
	if park and visible:
		Sfx.step(Surface.at(park, position), force, position.distance_to(get_viewport().get_camera_3d().global_position))


## The middle of the body, for aiming at.
func chest() -> Vector3:
	return global_position + Vector3(0, 1.15 - body.low * 0.46, 0)
