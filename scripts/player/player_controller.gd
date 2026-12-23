class_name PlayerController
extends CharacterBody3D
## First-person movement: quick to start and stop, slides keep momentum, low obstacles vault.

signal vaulted
signal landed(speed: float)

const WALK := 5.4
const SPRINT := 8.8
const CROUCH := 2.8
const AIMING := 3.6      ## with the camera raised
const WADE := 0.52       ## speed share in the lake
const ACCEL := 70.0
const BRAKE := 58.0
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

var boost := 1.0 ## a Speed Burst
var active := false       ## accepts input
var aiming := false       ## set by the handheld camera
var yaw := 0.0
var pitch := 0.0
var sliding := false
var crouching := false
var stride := 0.0         ## metres walked, drives bob and footfalls
var distance_run := 0.0

var _eye := STAND_EYE
var _shape: CapsuleShape3D
var _collider: CollisionShape3D
var _vault_from := Vector3.ZERO
var _vault_to := Vector3.ZERO
var _vault_t := -1.0
var _vault_speed := 0.0
var _air_speed := 0.0
var _slide_lock := 0.0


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
	stride = 0.0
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
	_eye = lerpf(_eye, LOW_EYE if crouching or sliding else STAND_EYE, 1.0 - exp(-14.0 * delta))
	return get_global_transform_interpolated().origin + Vector3(0, _eye, 0)


func ground_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func in_water() -> bool:
	return global_position.y < -0.30


func _physics_process(delta: float) -> void:
	if _vault_t >= 0.0:
		_advance_vault(delta)
		return
	var stick := Vector2.ZERO
	if active:
		stick = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish := Basis(Vector3.UP, yaw) * Vector3(stick.x, 0, stick.y)
	var grounded := is_on_floor()
	var sprint := active and Input.is_action_pressed("sprint") and stick.y < -0.1 and not aiming
	var low := active and Input.is_action_pressed("crouch")
	_slide_lock = maxf(_slide_lock - delta, 0.0)

	if low and not sliding and grounded and sprint and ground_speed() > WALK and _slide_lock <= 0.0:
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
		var top := WALK
		if aiming: top = AIMING
		if crouching: top = CROUCH
		elif sprint: top = SPRINT
		if in_water(): top *= WADE
		if not aiming and not crouching: top *= boost
		var goal := wish * top
		var rate := (ACCEL if stick != Vector2.ZERO else BRAKE) if grounded else AIR_ACCEL
		if not grounded and stick == Vector2.ZERO:
			rate = 2.0
		flat = flat.move_toward(goal, rate * delta)
	velocity.x = flat.x
	velocity.z = flat.z

	if grounded:
		if active and Input.is_action_just_pressed("jump") and _can_stand():
			if not _try_vault():
				velocity.y = JUMP * (0.75 if in_water() else 1.0)
				sliding = false
	else:
		velocity.y -= 22.0 * delta
		_air_speed = -velocity.y
		if active and Input.is_action_pressed("jump") and velocity.y < 2.0:
			_try_vault()

	var before := global_position
	_step_up(delta)
	move_and_slide()
	if not grounded and is_on_floor() and _air_speed > 3.0:
		landed.emit(_air_speed)
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	distance_run += moved
	if is_on_floor() and not sliding:
		stride += moved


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
	var stick_forward := Input.is_action_pressed("move_forward")
	if not stick_forward or aiming:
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
	_vault_speed = maxf(ground_speed(), WALK)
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
