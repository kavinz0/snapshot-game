class_name BotPerception
extends RefCounted
## The eyes and the memory of a bot. It knows the place of something only after it has seen it there:
## within its field of view, large enough and not behind anything. Before that it has the same vague
## idea as a player who has been to the park: ducks live on that side of the lake. An animal that it
## no longer sees stays, for the bot, where it was.

const ASIDE := 0.88 ## radians to each side of where it looks, the player's view
const UP := 0.62
const FARTHEST := 90.0
const SMALLEST := 0.0085 ## radians
const RAYS := 3 ## a look; the rest waits for the next one
const FRESH := 0.7 ## seconds for which something seen counts as still in view

var known := {} ## subject id -> {subject, at, sure, seen, moving, tried}

var _main: Main
var _sight := 1.0
var _turn := 0


func _init(main: Main, like: BotPersonality, rng: RandomNumberGenerator) -> void:
	_main = main
	_sight = like.sight
	for s in main._all:
		var sure: bool = not s.moves and rng.randf() < (like.knows if s.half.length() < 3.0 else like.knows * 1.6)
		var home: Vector3 = (s as Critter).home if s is Critter else s.global_position
		var off := Vector3.ZERO if sure else Vector3(rng.randf_range(0.35, 1.0) * like.rumour, 0, 0).rotated(Vector3.UP, rng.randf() * TAU)
		known[s.id] = {"subject": s, "at": home + off, "sure": sure, "seen": -INF, "moving": Vector3.ZERO, "tried": 0}


func forget(id: String) -> void:
	known[id].sure = false
	known[id].seen = -INF


## In view at this moment, or a blink ago.
func sees(id: String) -> bool:
	return _main.director.now - known[id].seen < FRESH


## Looks around once: at what it is after, and at a few other things in turn.
func look(eye: Vector3, yaw: float, pitch: float, after := "") -> void:
	var rays := RAYS
	if after != "":
		_check(known[after], eye, yaw, pitch)
	var ids := known.keys()
	for i in ids.size():
		_turn = (_turn + 1) % ids.size()
		var k: Dictionary = known[ids[_turn]]
		if k.sure and not k.subject.moves:
			continue # a bridge stays where it is
		if ids[_turn] != after and _in_view(known[ids[_turn]].subject, eye, yaw, pitch):
			_check(known[ids[_turn]], eye, yaw, pitch)
			rays -= 1
			if rays <= 0:
				return


func _in_view(s: PhotoSubject, eye: Vector3, yaw: float, pitch: float) -> bool:
	var to := s.global_position - eye
	var away := to.length()
	if away > FARTHEST or s.half[s.half.max_axis_index()] / maxf(away, 0.1) < SMALLEST / _sight:
		return false
	return absf(wrapf(atan2(-to.x, -to.z) - yaw, -PI, PI)) < ASIDE and absf(asin(to.y / maxf(away, 0.1)) - pitch) < UP


func _check(k: Dictionary, eye: Vector3, yaw: float, pitch: float) -> void:
	var s: PhotoSubject = k.subject
	if not _in_view(s, eye, yaw, pitch):
		return
	var q := PhysicsRayQueryParameters3D.create(eye, s.global_position, SubjectFinder.OCCLUDERS)
	var hit := _main.get_viewport().find_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and hit.position.distance_to(s.global_position) > s.size_radius() + 0.4:
		return
	var now := _main.director.now
	var since: float = now - k.seen
	k.moving = ((s.global_position - k.at) / since).limit_length(3.0) if s.moves and since > 0.05 and since < 1.5 else Vector3.ZERO
	k.at = s.global_position
	k.sure = true
	k.seen = now
	k.tried = 0
