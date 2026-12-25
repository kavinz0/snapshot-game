class_name BotController
extends Node3D
## One computer player: a body like everybody's, eyes, hands and a head. This file holds the parts
## together and walks; what to do is up to BotDecisionSystem.

signal photographed(photo: Photo)

const VIEWS := 1 ## places imagined in one tick
const NEAR := 0.45 ## metres that count as arrived
const STUCK := 0.35 ## seconds without getting closer

static var _last_thought := -1 ## the step in which one of the bots on this device last made up its mind

var slot := 0
var is_like: BotPersonality
var rng := RandomNumberGenerator.new()
var body := PlayerController.new()
var eyes: BotPerception
var camera: BotCameraController
var planner: BotObjectivePlanner
var photography: BotPhotographyBrain
var decisions: BotDecisionSystem
var round_state := PhotoRound.new()
var session: EditSession ## once photography is over
var editing: BotEditingBrain
var thinking := true
var jammed_until := -1.0 ## match time
var time_bonus_left := 0.0 ## seconds left when it sent its photos in

var _main: Main
var _nav: BotNavigation
var _way := PackedVector2Array()
var _next := 0
var _easy := false ## no hurry
var _hurry := true
var _think_in := 0.0
var _closest := INF
var _stale := 0.0
var _hop := 0.0
var _dodge := 0.0
var _side := 1.0
var _stops := 0


func _init(main: Main, place: int, like: BotPersonality, seed_value: int) -> void:
	_main = main
	slot = place
	is_like = like
	rng.seed = hash([seed_value, place])


func _ready() -> void:
	body.park = _main.park.data
	body.steered = true
	add_child(body)
	_nav = BotNavigation.new(_main.park.data)
	eyes = BotPerception.new(_main, is_like, rng)
	camera = BotCameraController.new(_main, body, is_like, rng)
	planner = BotObjectivePlanner.new(is_like, rng)
	photography = BotPhotographyBrain.new(_main, is_like, _nav, rng)
	decisions = BotDecisionSystem.new(self)
	_think_in = rng.randf_range(0.2, 0.9) # nobody starts on the same tick


func _exit_tree() -> void:
	photography.clear()


func now() -> float:
	return _main.director.now


func time_left() -> float:
	return _main.director.shared_left(MatchDirector.Phase.PHOTOGRAPHY)


func _is_on() -> bool:
	return _main.director.phase >= MatchDirector.Phase.PHOTOGRAPHY and time_left() > 0.0


func _physics_process(delta: float) -> void:
	body.active = _is_on()
	if not body.active:
		return
	camera.step(delta)
	body.eye(delta)
	_steer(delta)
	if photography.thinking:
		photography.step(VIEWS)
	_think_in -= delta
	if _think_in <= 0.0 and _last_thought != Engine.get_physics_frames(): # the others wait for the next step
		_last_thought = Engine.get_physics_frames()
		_think_in = is_like.think * rng.randf_range(0.85, 1.15)
		eyes.look(camera.pose().xform.origin, body.yaw, body.pitch, decisions.target)
		if thinking:
			decisions.tick()


# --- walking --------------------------------------------------------------------------------

func go(to: Vector2, easy := false) -> void:
	_way = _nav.path(Vector2(body.global_position.x, body.global_position.z), to)
	_next = 1
	_easy = easy
	_hurry = rng.randf() < is_like.sprints
	_closest = INF
	_stale = 0.0
	_stops = 0


func stop() -> void:
	_way.clear()


func walking() -> bool:
	return _next < _way.size()


func way_left() -> float:
	if not walking():
		return 0.0
	var sum := Vector2(body.global_position.x, body.global_position.z).distance_to(_way[_next])
	for i in range(_next + 1, _way.size()):
		sum += _way[i].distance_to(_way[i - 1])
	return sum


func crouch(on: bool) -> void:
	body.wants.crouch = on


func _steer(delta: float) -> void:
	var w := body.wants
	w.jump = _hop > 0.0
	_hop -= delta
	if not walking():
		w.stick = Vector2.ZERO
		w.sprint = false
		return
	var here := Vector2(body.global_position.x, body.global_position.z)
	var last := _next == _way.size() - 1
	var away := here.distance_to(_way[_next])
	if away < (NEAR if last else 1.1):
		_next += 1
		_closest = INF
		return
	var to := (_way[_next] - here).normalized()
	if away < _closest - 0.04:
		_closest = away
		_stale = 0.0
	else:
		_stale += delta
	if _stale > STUCK:
		_get_free()
	if _dodge > 0.0:
		_dodge -= delta
		to = to.rotated(_side * 1.1)
	if not camera.raised:
		camera.face(atan2(-to.x, -to.y), 0.0 if thinking else body.pitch)
	# The legs go where the way goes, wherever the head is looking.
	w.stick = to.rotated(body.yaw)
	var straight := w.stick.y < -0.8
	var left := way_left()
	w.walk = _easy or (left < 1.6 and not _hurry)
	w.sprint = straight and not _easy and _hurry and left > 6.0
	w.crouch = w.crouch and camera.raised


func _get_free() -> void:
	_stale = 0.0
	_closest = INF
	_stops += 1
	_hop = 0.12
	if _stops % 2 == 0:
		_dodge = 0.3 + 0.1 * _stops
		_side = -_side
	if _stops > 7: # somewhere else, then
		stop()


# --- photographing --------------------------------------------------------------------------

## Can the subject be photographed, as far as somebody can tell who is where this bot is? The signs
## in the park that say so are seen from as far as a player sees them.
func within_reach(id: String) -> bool:
	return _main.contest.is_free(id, _main.director.since_start()) or eyes.known[id].at.distance_to(body.global_position) > SubjectMarks.RING_RANGE


## What the viewfinder tells about one objective, the same words that a player reads there.
func viewfinder(index: int) -> Dictionary:
	var pose := camera.pose()
	var seen := _main.look_from(pose)
	var out := {"missing": "Not in the picture", "sharp": 1.0, "shows": false}
	for s in seen:
		if round_state.objectives[index].accepts(s.kind):
			var missing := round_state.objectives[index].judge(s, pose, _main.park.data, seen)
			if not out.shows or missing == "":
				out = {"missing": missing, "sharp": s.sharp, "shows": true}
			if missing == "":
				break
	return out


## Presses the shutter. The picture itself is developed later, see BotCrew. False when it did not open.
func shoot() -> bool:
	var time := _main.director.since_start()
	if time < jammed_until or body.state() == Gait.State.PHOTOGRAPHING:
		return false
	_main.wildlife.clock = time
	_main.wildlife.settle()
	var photo := Photo.new()
	photo.pose = camera.pose()
	photo.taken_at = time - _main.director.config.countdown
	photo.sightings = _main.look_from(photo.pose)
	var a := round_state.aim(photo, _main.park.data, func(id: String) -> bool: return _main.contest.is_free(id, time))
	if a.busy != "" or not round_state.use_camera():
		return false
	photo.claim = a.claim
	body.act(Gait.State.PHOTOGRAPHING, Main.SHUTTER_GAP)
	round_state.file(photo, _main.park.data)
	photographed.emit(photo)
	return true


## Goes on where another device had to stop. A new pair of eyes: it remembers nothing.
func take_over(before: Array[Photo], number: int, at: Vector2) -> void:
	for p in before:
		if p:
			round_state.file_again(p, _main.park.data)
			round_state.use_camera()
	round_state.skip_to(number)
	if at.is_finite():
		var top := Vector3(at.x, _main.park.data.height_at(at.x, at.y) + 4.0, at.y)
		var hit := _main.world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(top, top - Vector3(0, 6, 0), 3))
		body.place(hit.position if not hit.is_empty() else top - Vector3(0, 4, 0), body.yaw)
		camera.rest()


## A photo did not count after all.
func give_back(number: int) -> void:
	if round_state.undo(number, _main.park.data) and session and not session.locked:
		session = EditSession.carry_on(round_state.selection(), session)
		editing = BotEditingBrain.new(session, is_like, rng)


# --- editing --------------------------------------------------------------------------------

## The pictures are there, so it can begin.
func edit_photos() -> void:
	session = EditSession.new(round_state.selection())
	editing = BotEditingBrain.new(session, is_like, rng)


func finished() -> bool:
	return session != null and session.locked
