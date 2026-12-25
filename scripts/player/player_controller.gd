class_name PlayerController
extends CharacterBody3D
## The body of a player: walks, jogs, sprints, slides, jumps, climbs over low things. What it should
## do comes from `wants`, which the keyboard fills in, or a bot. How it speeds up is up to Gait.

signal vaulted
signal landed(speed: float)
signal stepped(surface: String, force: float) ## a foot meets the ground; 1 is a jogging step

class Wants:
	var stick := Vector2.ZERO ## x to the right, y backwards, at most 1 long
	var walk := false
	var sprint := false
	var crouch := false
	var jump := false

const CROUCH := 2.8
const AIMING := 3.6      ## with the camera raised
const WADE := 0.52       ## speed share in the lake
const AIR_ACCEL := 22.0
const JUMP := 7.0
const SLIDE_BOOST := 11.2
const SLIDE_MIN := 4.6
const SLIDE_DRAG := 7.5
const STEP_UP := 0.5
const VAULT_MIN := 0.45
const VAULT_MAX := 1.35
const CLIMB_OUT := 1.95     ## from the lake, so falling off the dock does not end a round
const STAND_EYE := 1.62
const LOW_EYE := 0.92
const RADIUS := 0.34
const HEIGHT := 1.75
const LOW_HEIGHT := 1.1
const LANDING := 0.16 ## seconds in which somebody catches themselves after a jump

var wants := Wants.new()
var steered := false ## somebody else fills in `wants`
var boost := 1.0 ## a Speed Burst
var park: ParkData ## what lies underfoot
var active := false       ## accepts input
var aiming := false       ## set by the handheld camera
var yaw := 0.0
var pitch := 0.0
var sliding := false
var crouching := false
var steps := 0.0          ## counts them; a foot lands at every whole number
var distance_run := 0.0
var eye_height := STAND_EYE ## above the feet; eye() eases it

var _shape: CapsuleShape3D
var _collider: CollisionShape3D
var _vault_from := Vector3.ZERO
var _vault_to := Vector3.ZERO
var _vault_t := -1.0
var _vault_speed := 0.0
var _air_speed := 0.0
var _air_time := 0.0
var _slide_lock := 0.0
var _landing := 0.0
var _jump_held := false
var _act := Gait.State.IDLE
var _act_left := 0.0


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2 | 8
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50)
	_shape = CapsuleShape3D.new()
	_shape.radius = RADIUS
	_shape.height = HEIGHT
	_collider = CollisionShape3D.new()
	_collider.shape = _shape
	_collider.position.y = HEIGHT * 0.5
	add_child(_collider)


func place(at: Vector3, facing: float) -> void:
	velocity = Vector3.ZERO
	yaw = facing
	pitch = 0.0
	steps = 0.0
	_act_left = 0.0
	_landing = 0.0
	distance_run = 0.0
	boost = 1.0
	sliding = false
	_vault_t = -1.0
	global_position = at + Vector3(0, 0.05, 0)
	reset_physics_interpolation()


func look(delta_pixels: Vector2, zoom: float) -> void:
	var s := 0.0023 * Settings.mouse_sensitivity / zoom
	yaw = wrapf(yaw - delta_pixels.x * s, -PI, PI)
	pitch = clampf(pitch - delta_pixels.y * s * (-1.0 if Settings.invert_y else 1.0), -1.45, 1.45)


## Smooth eye position for the camera, called every rendered frame.
func eye(delta: float) -> Vector3:
	eye_height = lerpf(eye_height, LOW_EYE if crouching or sliding else STAND_EYE, 1.0 - exp(-14.0 * delta))
	return get_global_transform_interpolated().origin + Vector3(0, eye_height, 0)


func ground_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func in_water() -> bool:
	return global_position.y < -0.30


## What the body is doing. The hands come first: a photo taken in a jump is still a photo.
func state() -> Gait.State:
	if _act_left > 0.0:
		return _act
	if _vault_t >= 0.0:
		return Gait.State.JUMP
	if _air_time > 0.05:
		return Gait.State.JUMP if velocity.y > 0.0 else Gait.State.FALL
	if aiming:
		return Gait.State.CAMERA_RAISED
	if crouching or sliding:
		return Gait.State.CROUCH
	return Gait.State.LAND if _landing > 0.0 else Gait.pace(ground_speed())


## The hands are busy for a while: PHOTOGRAPHING or INTERACTING. Never keeps the legs from moving.
func act(what: Gait.State, seconds: float) -> void:
	_act = what
	_act_left = seconds


func _read_keys() -> void:
	wants.stick = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	wants.walk = Input.is_action_pressed("walk")
	wants.sprint = Input.is_action_pressed("sprint")
	wants.crouch = Input.is_action_pressed("crouch")
	wants.jump = Input.is_action_pressed("jump")


func _physics_process(delta: float) -> void:
	_act_left = maxf(_act_left - delta, 0.0)
	_landing = maxf(_landing - delta, 0.0)
	if not steered:
		_read_keys()
	var jumps := active and wants.jump and not _jump_held
	_jump_held = wants.jump
	if _vault_t >= 0.0:
		_advance_vault(delta)
		return
	var stick := wants.stick if active else Vector2.ZERO
	var wish := Basis(Vector3.UP, yaw) * Vector3(stick.x, 0, stick.y)
	var grounded := is_on_floor()
	var sprint := active and wants.sprint and stick.y < -0.1 and not aiming
	var low := active and wants.crouch
	_slide_lock = maxf(_slide_lock - delta, 0.0)

	if low and not sliding and grounded and sprint and ground_speed() > Gait.JOG and _slide_lock <= 0.0:
		sliding = true
		var dir := Vector3(velocity.x, 0, velocity.z).normalized()
		velocity.x = dir.x * SLIDE_BOOST
		velocity.z = dir.z * SLIDE_BOOST
	if sliding and (not low or ground_speed() < SLIDE_MIN or (not grounded and velocity.y < -3.0)):
		sliding = false
		_slide_lock = 0.35
	crouching = (low and not sliding) or (crouching and not _can_stand())
	_set_height(LOW_HEIGHT if crouching or sliding else HEIGHT)

	var flat := Vector3(velocity.x, 0, velocity.z)
	if sliding:
		# Slopes push the slide; steering bends it a little without adding speed.
		var slope := get_floor_normal()
		flat += Vector3(slope.x, 0, slope.z) * 26.0 * delta
		var speed := maxf(flat.length() - SLIDE_DRAG * delta, 0.0)
		flat = (flat.normalized() + wish * 1.6 * delta).normalized() * speed
	else:
		var top := Gait.WALK if wants.walk and not sprint else Gait.JOG
		if aiming: top = minf(top, AIMING)
		if crouching: top = CROUCH
		elif sprint: top = Gait.SPRINT
		if in_water(): top *= WADE
		if not aiming and not crouching: top *= boost
		if grounded:
			flat = Gait.change(flat, wish * top, delta)
		else:
			flat = flat.move_toward(wish * top, (2.0 if stick == Vector2.ZERO else AIR_ACCEL) * delta)
	velocity.x = flat.x
	velocity.z = flat.z

	if grounded:
		if jumps and _can_stand():
			if not _try_vault():
				velocity.y = JUMP * (0.75 if in_water() else 1.0)
				sliding = false
	else:
		velocity.y -= 22.0 * delta
		_air_speed = -velocity.y
		if active and wants.jump and velocity.y < 2.0:
			_try_vault()

	var before := global_position
	_step_up(delta)
	move_and_slide()
	_air_time = 0.0 if is_on_floor() else _air_time + delta
	if not grounded and is_on_floor() and _air_speed > 3.0:
		_landing = LANDING
		landed.emit(_air_speed)
		steps = ceilf(steps) # both feet
		stepped.emit(_surface(), 1.0 + _air_speed * 0.12)
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	distance_run += moved
	if is_on_floor() and not sliding:
		var was := floorf(steps)
		steps += moved / Gait.step_length(ground_speed())
		if floorf(steps) > was:
			stepped.emit(_surface(), clampf(ground_speed() / Gait.JOG, 0.35, 1.5) * (0.6 if crouching else 1.0))


func _surface() -> String:
	return Surface.at(park, global_position) if park else "grass"


func _set_height(h: float) -> void:
	if is_equal_approx(_shape.height, h):
		return
	_shape.height = h
	_collider.position.y = h * 0.5


func _can_stand() -> bool:
	if _shape.height >= HEIGHT - 0.01:
		return true
	return not test_move(global_transform, Vector3(0, HEIGHT - _shape.height, 0))


## Kerbs, dock edges and the gazebo steps: lift over anything lower than STEP_UP.
func _step_up(delta: float) -> void:
	if not is_on_floor() or ground_speed() < 0.4:
		return
	var motion := Vector3(velocity.x, 0, velocity.z) * delta
	var probe := motion + motion.normalized() * 0.08
	if not test_move(global_transform, probe):
		return
	var up := global_transform.translated(Vector3(0, STEP_UP, 0))
	if test_move(global_transform, Vector3(0, STEP_UP, 0)) or test_move(up, probe):
		return
	var hit := KinematicCollision3D.new()
	if test_move(up.translated(probe), Vector3(0, -STEP_UP, 0), hit) and hit.get_normal().y > 0.75:
		global_position.y += STEP_UP - hit.get_travel().length() + 0.01


func _try_vault() -> bool:
	if wants.stick.y > -0.1 or aiming:
		return false
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var feet := global_position
	var space := get_world_3d().direct_space_state
	var reach := CLIMB_OUT if in_water() else VAULT_MAX
	var wall := {}
	for h: float in [VAULT_MIN, 0.95, 1.45]: # a dock has nothing at knee height, only its deck
		if wall.is_empty() and h < reach:
			wall = space.intersect_ray(PhysicsRayQueryParameters3D.create(feet + Vector3(0, h, 0), feet + Vector3(0, h, 0) + fwd * 1.15, 2))
	if wall.is_empty():
		return false
	var over: Vector3 = wall.position + fwd * 0.32
	var top := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(over.x, feet.y + reach + 0.25, over.z), Vector3(over.x, feet.y + VAULT_MIN - 0.1, over.z), 3))
	if top.is_empty() or top.normal.y < 0.6:
		return false
	var landing: Vector3 = top.position
	var room := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = RADIUS * 0.8
	capsule.height = LOW_HEIGHT
	room.shape = capsule
	room.collision_mask = 3
	room.transform = Transform3D(Basis.IDENTITY, landing + Vector3(0, LOW_HEIGHT * 0.5 + 0.08, 0))
	if not space.intersect_shape(room, 1).is_empty():
		return false
	_vault_from = feet
	_vault_to = landing + Vector3(0, 0.03, 0)
	_vault_t = 0.0
	_vault_speed = maxf(ground_speed(), Gait.JOG)
	sliding = false
	vaulted.emit()
	return true


func _advance_vault(delta: float) -> void:
	_vault_t = minf(_vault_t + delta / 0.24, 1.0)
	var rise := 1.0 - pow(1.0 - minf(_vault_t * 1.5, 1.0), 3.0)
	var along := smoothstep(0.15, 1.0, _vault_t)
	global_position = Vector3(lerpf(_vault_from.x, _vault_to.x, along), lerpf(_vault_from.y, _vault_to.y, rise), lerpf(_vault_from.z, _vault_to.z, along))
	if _vault_t >= 1.0:
		_vault_t = -1.0
		var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
		velocity = fwd * _vault_speed * 0.95 + Vector3(0, 1.2, 0)
