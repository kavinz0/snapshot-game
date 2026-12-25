class_name HandheldCamera
extends Node3D
## The player's eye and the camera in their hands: raising, zoom, focus, flash and the live view.

signal raised_changed(raised: bool)
signal focus_locked
signal lens_changed

enum Focus { AUTO, HUNTING, MANUAL }

const HIP_FOV := 72.0
const RAISE_TIME := 0.16
const HOLD_FOR_MANUAL := 0.18
const AF_TIME := 0.30

var raised := false
var amount := 0.0        ## 0 lowered, 1 raised
var zoom := 1.0
var zoom_goal := 1.0
var focus := 12.0
var focus_mode := Focus.AUTO
var flash := false
var grid := true
var targeting := false ## the separate mode that flashes a player instead of taking a photo
var focus_speed := 1.0 ## a Golden Lens
var powered := false ## a Focus Battery
var finder: SubjectFinder
var subjects: Array[PhotoSubject] = []

var player: PlayerController
var lens: Camera3D

var stowed := false ## hidden behind the title screen

var _model: MeshInstance3D
var _blur: MeshInstance3D
var _blur_mat: ShaderMaterial
var _focus_from := 12.0
var _focus_to := 12.0
var _focus_t := 1.0
var _held := -1.0
var _pace := 0.0 ## the speed of the feet, without its corners
var _breath := 0.0
var _kick := 0.0
var _land := 0.0
var _roll := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	lens = Camera3D.new()
	lens.fov = HIP_FOV
	lens.near = 0.04
	lens.far = 1100.0
	lens.cull_mask = 0xFFFFF & ~PhotoCapture.NOT_IN_VIEW
	add_child(lens)
	lens.current = true

	_model = MeshInstance3D.new()
	_model.mesh = load(EvergreenPark.DIR + "meshes/handheld.res")
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/creature.gdshader")
	m.set_shader_parameter("light_map", load(EvergreenPark.DIR + "light.res"))
	m.set_shader_parameter("indoor", 1.0)
	_model.material_override = m
	_model.layers = 2 # viewmodel layer, never photographed
	_model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lens.add_child(_model)

	_blur = MeshInstance3D.new()
	var quad := QuadMesh.new()
	_blur.mesh = quad
	_blur_mat = ShaderMaterial.new()
	_blur_mat.shader = load("res://shaders/lens.gdshader")
	_blur_mat.render_priority = 100
	_blur_mat.set_shader_parameter("frame_share", Framing.FRAME_SHARE)
	_blur_mat.set_shader_parameter("taps", 10)
	_blur.material_override = _blur_mat
	_blur.extra_cull_margin = 16000.0
	_blur.layers = 2
	_blur.visible = false
	lens.add_child(_blur)


func attach(p: PlayerController) -> void:
	player = p
	p.landed.connect(func(speed: float) -> void: _land = minf(speed * 0.012, 0.16) * (0.2 if Settings.reduced_effects else 1.0))


func reset() -> void:
	set_raised(false, true)
	amount = 0.0
	_reset_lens()
	flash = false
	_held = -1.0


func set_raised(value: bool, silent := false) -> void:
	if raised == value:
		return
	raised = value
	if not value:
		targeting = false
	if player:
		player.aiming = value
	if not silent:
		Sfx.play("raise" if value else "lower", -4.0)
	if value:
		autofocus()
	else:
		_held = -1.0
	raised_changed.emit(value)


func pose() -> Framing.Pose:
	var p := Framing.Pose.new()
	p.xform = Transform3D(Basis.from_euler(Vector3(player.pitch, player.yaw, 0)), global_position)
	p.zoom = zoom
	p.focus = focus
	p.flash = flash
	return p


func autofocus() -> void:
	var p := pose()
	var target := finder.distance_ahead(p)
	# Prefer a subject near the middle over the hedge behind it.
	for s in finder.look(p, subjects):
		if s.clear > 0.3 and Vector2(s.seen.get_center()).length() < 0.75:
			target = s.depth
			break
	_focus_from = focus
	_focus_to = clampf(target, 0.6, 200.0)
	_focus_t = 0.0
	focus_mode = Focus.HUNTING


func kick() -> void:
	_kick = 1.0 * (0.2 if Settings.reduced_effects else 1.0)


## Returns true when the event was a camera control.
func handle(event: InputEvent) -> bool:
	if event.is_action_pressed("camera_raise"):
		set_raised(not raised)
		return true
	if event.is_action_pressed("target") and not event.is_echo():
		set_raised(true)
		targeting = not targeting
		Sfx.play("toggle", -3.0, 1.25 if targeting else 0.85)
		lens_changed.emit()
		return true
	if not raised:
		return false
	if event.is_action_pressed("focus") and not event.is_echo():
		_held = 0.0
		return true
	if event.is_action_released("focus"):
		if _held >= 0.0 and _held < HOLD_FOR_MANUAL:
			autofocus()
		_held = -1.0
		return true
	var step := 0.0
	if event.is_action_pressed("zoom_in", true): step = 1.0
	elif event.is_action_pressed("zoom_out", true): step = -1.0
	if step != 0.0:
		if _held >= 0.0: # R + wheel turns the focus ring
			_held = maxf(_held, HOLD_FOR_MANUAL)
			_turn_focus(step * 0.12)
		else:
			var before := zoom_goal
			zoom_goal = clampf(zoom_goal * pow(1.16, step), Framing.ZOOM_MIN, Framing.ZOOM_MAX)
			if not is_equal_approx(before, zoom_goal):
				Sfx.play("zoom_tick", -8.0, 0.9 + zoom_goal * 0.06)
			lens_changed.emit()
		return true
	if event.is_action_pressed("flash"):
		flash = not flash
		Sfx.play("toggle", -5.0, 1.1 if flash else 0.9)
		lens_changed.emit()
		return true
	if event.is_action_pressed("grid"):
		grid = not grid
		Sfx.play("toggle", -8.0)
		lens_changed.emit()
		return true
	if event.is_action_pressed("lens_reset"):
		_reset_lens()
		autofocus()
		return true
	return false


## While R is held the mouse turns the focus ring instead of the head.
func takes_mouse(relative: Vector2) -> bool:
	if raised and _held >= HOLD_FOR_MANUAL:
		_turn_focus(-relative.y * 0.006)
		return true
	return false


func _turn_focus(amount_log: float) -> void:
	focus_mode = Focus.MANUAL
	_focus_t = 1.0
	focus = clampf(focus * exp(amount_log), 0.6, 200.0)
	lens_changed.emit()


func _reset_lens() -> void:
	zoom_goal = 1.0
	focus_mode = Focus.AUTO
	lens_changed.emit()


func _process(delta: float) -> void:
	if player == null:
		return
	if _held >= 0.0:
		_held += delta
		if _held >= HOLD_FOR_MANUAL:
			focus_mode = Focus.MANUAL
			_focus_t = 1.0
	amount = move_toward(amount, 1.0 if raised else 0.0, delta / RAISE_TIME)
	zoom = lerpf(zoom, zoom_goal, 1.0 - exp((-40.0 if powered else -16.0) * delta))
	if absf(zoom - zoom_goal) < 0.002:
		zoom = zoom_goal
	if _focus_t < 1.0:
		_focus_t = minf(_focus_t + delta * focus_speed / AF_TIME, 1.0)
		# Hunt slightly past the target and settle, like a real lens.
		var k := 1.0 - pow(1.0 - _focus_t, 3.0) + sin(_focus_t * PI) * 0.12
		focus = exp(lerpf(log(_focus_from), log(_focus_to), k))
		if _focus_t >= 1.0:
			focus = _focus_to
			focus_mode = Focus.AUTO
			Sfx.play("focus_lock", -9.0)
			focus_locked.emit()

	var ease_in := amount * amount * (3.0 - 2.0 * amount)
	# The viewfinder shows what the photo will show, so nobody can spoil it by standing in the way.
	# Only the mode that flashes players shows them.
	lens.set_cull_mask_value(3, not raised or targeting)
	global_position = player.eye(delta)
	_animate_body(delta, ease_in)
	var wider := 0.0 if Settings.reduced_effects else clampf(_pace - Gait.JOG, 0.0, 6.0) * 1.1 * Settings.camera_motion
	var hip := tan(deg_to_rad(HIP_FOV + wider) * 0.5)
	var through := tan(deg_to_rad(Framing.view_fov(zoom)) * 0.5)
	lens.fov = rad_to_deg(2.0 * atan(lerpf(hip, through, ease_in)))

	_blur.visible = amount > 0.95 and not targeting and Graphics.current().live_blur
	if _blur.visible:
		_blur_mat.set_shader_parameter("focus", focus)
		_blur_mat.set_shader_parameter("zoom", zoom)


## The view goes with the body: lowest in the moment a foot lands, a little to the side of that foot,
## more the faster somebody runs. Standing still it only breathes. None of it moves the photo.
func _animate_body(delta: float, ease_in: float) -> void:
	_pace = lerpf(_pace, player.ground_speed() if player.is_on_floor() and not player.sliding else 0.0, 1.0 - exp(-11.0 * delta))
	_breath += delta
	_land = lerpf(_land, 0.0, 1.0 - exp(-9.0 * delta))
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-16.0 * delta))
	var much := Settings.camera_motion
	var steady := 1.0 - ease_in * 0.85
	var foot := cos(PI * player.steps)
	var lift := absf(sin(PI * player.steps)) - 0.65
	var still := maxf(1.0 - _pace / 1.5, 0.0) * (0.0 if Settings.reduced_effects else 1.0)
	var breath := Vector2(sin(_breath * 0.55) * 0.0035, sin(_breath * 1.7) * 0.0030) * still
	var move := Vector3(foot * 0.0028 * _pace + breath.x, lift * 0.0052 * _pace + breath.y, 0) * much * steady
	move.y -= _land * maxf(much, 0.4)
	var side := (Basis(Vector3.UP, -player.yaw) * player.velocity).x
	var roll_goal := (0.05 if player.sliding else 0.0) - side * 0.0022 + foot * 0.0006 * _pace
	_roll = lerpf(_roll, roll_goal * steady * much * (0.3 if Settings.reduced_effects else 1.0), 1.0 - exp(-10.0 * delta))
	rotation = Vector3(player.pitch, player.yaw, 0)
	lens.position = move
	lens.rotation = Vector3(0, 0, _roll)

	# The body swings up to the eye and hides once the viewfinder takes over.
	_model.visible = ease_in < 0.92 and not stowed
	var rest := Vector3(0.115, -0.150, -0.330)
	var at_eye := Vector3(0.0, -0.035, -0.17)
	var lowered := smoothstep(6.0, 8.5, _pace) * steady # arms swing in a sprint, so the camera hangs lower
	var hand := Vector3(-foot * 0.0014 * _pace + breath.x, lift * 0.0016 * _pace - 0.05 * lowered + breath.y * 1.4, 0)
	_model.position = rest.lerp(at_eye, ease_in) + hand
	_model.rotation = Vector3(lerpf(-0.30, 0.0, ease_in) - 0.12 * lowered, lerpf(0.42, 0.0, ease_in), lerpf(-0.10, 0.0, ease_in) + foot * 0.006 * _pace * steady)
