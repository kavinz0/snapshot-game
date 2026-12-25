class_name BotCameraController
extends RefCounted
## The hands and the neck of a bot: turning, raising the camera, zooming and focusing, as fast as a
## player can and with the same lens. Its pose is all that a photo knows.

const WHEEL := 0.075 ## seconds for one click of the zoom wheel

var raised := false
var amount := 0.0
var zoom := 1.0
var focus := 12.0

var _main: Main
var _body: PlayerController
var _like: BotPersonality
var _goal := Vector2.ZERO ## yaw, pitch
var _drift := Vector2.ZERO ## radians a second: it follows what moves
var _off := Vector2.ZERO ## how far beside its goal the bot is aiming without noticing
var _zoom_goal := 1.0
var _wheel := 0.0
var _focus_from := 12.0
var _focus_to := 12.0
var _focus_t := 1.0
var _time := 0.0
var _seed := 0.0
var _speed := Vector2.ZERO


func _init(main: Main, body: PlayerController, like: BotPersonality, rng: RandomNumberGenerator) -> void:
	_main = main
	_body = body
	_like = like
	_seed = rng.randf() * 100.0


func rest() -> void:
	raise(false)
	amount = 0.0
	zoom = 1.0
	_zoom_goal = 1.0
	_goal = Vector2(_body.yaw, _body.pitch)
	_off = Vector2.ZERO
	_speed = Vector2.ZERO


func raise(on: bool) -> void:
	raised = on
	_body.aiming = on
	if not on:
		_zoom_goal = 1.0


func face(yaw: float, pitch: float, drift := Vector2.ZERO) -> void:
	_goal = Vector2(yaw, clampf(pitch, -1.45, 1.45))
	_drift = drift


## A new error to aim with, as a share of the picture's height. Seen through the lens, not in degrees.
func misjudge(rng: RandomNumberGenerator, share: float) -> void:
	_off = Vector2(rng.randfn(0.0, 0.9), rng.randfn(0.0, 0.5)) * share * deg_to_rad(Framing.photo_fov(_zoom_goal))


func set_zoom(to: float) -> void:
	_zoom_goal = clampf(to, Framing.ZOOM_MIN, Framing.ZOOM_MAX)


func hunting() -> bool:
	return _focus_t < 1.0


func autofocus() -> void:
	var p := pose()
	var target := _main._finder.distance_ahead(p)
	for s in _main.look_from(p):
		if s.clear > 0.3 and Vector2(s.seen.get_center()).length() < 0.75:
			target = s.depth
			break
	_focus_from = focus
	_focus_to = clampf(target, 0.6, 200.0)
	_focus_t = 0.0


## Close enough to what it aims at? A twelfth of the picture is.
func steady() -> bool:
	var off := Vector2(wrapf(_goal.x + _off.x - _body.yaw, -PI, PI), _goal.y + _off.y - _body.pitch)
	return amount >= 1.0 and absf(zoom / _zoom_goal - 1.0) < 0.06 and off.length() < deg_to_rad(Framing.photo_fov(zoom)) / 12.0


func pose() -> Framing.Pose:
	var p := Framing.Pose.new()
	p.xform = Transform3D(Basis.from_euler(Vector3(_body.pitch, _body.yaw, 0)), _body.global_position + Vector3(0, _body.eye_height, 0))
	p.zoom = zoom
	p.focus = focus
	return p


func step(delta: float) -> void:
	_time += delta
	amount = move_toward(amount, 1.0 if raised else 0.0, delta / HandheldCamera.RAISE_TIME)
	# Hands are never quite still, least of all with a long lens.
	var hand := Vector2(sin(_time * 1.9 + _seed) + sin(_time * 4.3 + _seed * 2.0) * 0.4, sin(_time * 2.3 + _seed * 3.0) + sin(_time * 5.1) * 0.3) * deg_to_rad(_like.shake) * amount / sqrt(zoom)
	_goal += _drift * delta
	var to := _goal + _off + hand
	var way := Vector2(wrapf(to.x - _body.yaw, -PI, PI), to.y - _body.pitch)
	var most := deg_to_rad(_like.turn) / lerpf(1.0, zoom, amount)
	var wanted := (way * 9.0 + _drift).limit_length(most)
	_speed = _speed.move_toward(wanted, most * 9.0 * delta) # a head starts and stops turning gently
	if _speed.length() * delta > way.length() and way.length() < 0.2:
		_speed = way / delta
	_body.yaw = wrapf(_body.yaw + _speed.x * delta, -PI, PI)
	_body.pitch = clampf(_body.pitch + _speed.y * delta, -1.45, 1.45)
	_wheel -= delta
	if _wheel <= 0.0 and not is_equal_approx(zoom, _zoom_goal):
		_wheel = WHEEL
		zoom = minf(zoom * 1.16, _zoom_goal) if zoom < _zoom_goal else maxf(zoom / 1.16, _zoom_goal)
	if _focus_t < 1.0:
		_focus_t = minf(_focus_t + delta / HandheldCamera.AF_TIME, 1.0)
		focus = exp(lerpf(log(_focus_from), log(_focus_to), 1.0 - pow(1.0 - _focus_t, 3.0)))
