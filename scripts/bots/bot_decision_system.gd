class_name BotDecisionSystem
extends RefCounted
## What a bot does next: choose an objective, find the subject, walk to a good spot, frame it, press
## the shutter, look at the result. One decision at a time, with the pauses a person needs.

enum Doing { CHOOSING, SEARCHING, PLANNING, WALKING, FRAMING, LOOKING_AT_IT, STROLLING }

const TOO_STALE := 5.0 ## seconds after which the place of an animal is only a memory
const DRIFT := 3.0 ## metres that a subject may move before the plan is made anew
const TRIES := 4 ## views of one objective before something else gets a chance
const PAUSE := 20.0 ## seconds until it is worth another try
const LAST_CALL := 7.0 ## seconds before the end when a wrong photo is better than none

var doing := Doing.CHOOSING
var index := -1
var target := "" ## subject id
var hint := "" ## what the viewfinder says

var _bot: BotController
var _since := 0.0 ## when this began
var _ready_at := 0.0 ## when it has made up its mind, or when it presses the shutter
var _planned_for := Vector3.ZERO
var _failed: Array[Vector2] = []
var _tries := 0
var _turned := 0.0
var _rash := false


func _init(bot: BotController) -> void:
	_bot = bot


func _now() -> float:
	return _bot.now()


func _become(what: Doing) -> void:
	doing = what
	_since = _now()
	if what == Doing.CHOOSING:
		_ready_at = _now() + _bot.rng.randf_range(_bot.is_like.hesitate[0], _bot.is_like.hesitate[1])


func tick() -> void:
	var k: Dictionary = _bot.eyes.known.get(target, {})
	match doing:
		Doing.CHOOSING: _choose()
		Doing.SEARCHING: _search(k)
		Doing.PLANNING: _plan(k)
		Doing.WALKING: _walk(k)
		Doing.FRAMING: _frame(k)
		Doing.LOOKING_AT_IT:
			if _now() - _since > _bot.is_like.reaction[1]:
				_become(Doing.CHOOSING)
		Doing.STROLLING: _stroll()


func _objective() -> Objective:
	return _bot.round_state.objectives[index]


func _choose() -> void:
	_bot.camera.raise(false)
	_bot.crouch(false)
	_bot.stop()
	if _now() < _ready_at:
		if _bot.rng.randf() < 0.3: # looks around meanwhile, and may see something
			_bot.camera.face(_bot.body.yaw + _bot.rng.randf_range(-1.2, 1.2), 0.0)
		return
	if _bot.round_state.uses_left <= 0:
		_become(Doing.STROLLING)
		return
	var next := _bot.planner.choose(_bot.round_state.objectives, _bot.eyes.known, _bot.body.global_position, _now(), _bot.within_reach)
	if next.is_empty():
		_become(Doing.STROLLING)
		return
	if next.index != index:
		_tries = 0
		_failed.clear()
	index = next.index
	target = next.id
	_go_after()


func _go_after() -> void:
	var k: Dictionary = _bot.eyes.known[target]
	var far := Vector2(k.at.x - _bot.body.global_position.x, k.at.z - _bot.body.global_position.z).length()
	if not k.sure or (k.subject.moves and not _bot.eyes.sees(target) and far > 16.0):
		_bot.go(Vector2(k.at.x, k.at.z))
		_turned = 0.0
		_become(Doing.SEARCHING)
	else:
		_planned_for = k.at
		if far > 9.0 and not _bot.walking():
			_bot.go(Vector2(k.at.x, k.at.z)) # it thinks on the way
		_bot.photography.begin(_objective(), target, _bot.eyes.known, _bot.body.global_position, _failed)
		_become(Doing.PLANNING)


## On the way to where it should be. Anything of the right kind will do.
func _search(k: Dictionary) -> void:
	if not _bot.within_reach(target) and _objective().contested:
		_become(Doing.CHOOSING)
		return
	var here := _bot.body.global_position
	var best := ""
	for id: String in _bot.eyes.known:
		var other: Dictionary = _bot.eyes.known[id]
		if _objective().accepts(other.subject.kind) and _bot.eyes.sees(id) and (not _objective().contested or _bot.within_reach(id)):
			if best == "" or other.at.distance_to(here) < _bot.eyes.known[best].at.distance_to(here):
				best = id
	if best != "" and (_bot.eyes.known[best].at.distance_to(here) < 26.0 or best == target):
		target = best
		if _bot.eyes.known[best].at.distance_to(here) < 26.0:
			_go_after()
			return
	if _bot.walking() and Vector2(k.at.x - here.x, k.at.z - here.z).length() > 5.0:
		return
	_bot.stop() # not here either: turn round once, then look somewhere else
	_turned += _bot.is_like.think
	_bot.camera.face(_bot.body.yaw + 1.1, 0.0)
	if _turned > 2.4:
		k.tried += 1
		k.sure = false
		_become(Doing.CHOOSING)


func _plan(k: Dictionary) -> void:
	if _bot.photography.thinking:
		return
	var p := _bot.photography.plan
	if p == null:
		_give_up()
		return
	_bot.go(p.at)
	_become(Doing.WALKING)


func _walk(k: Dictionary) -> void:
	if _objective().contested and not _bot.within_reach(target):
		_become(Doing.CHOOSING)
		return
	if k.subject.moves and _bot.eyes.sees(target) and k.at.distance_to(_planned_for) > DRIFT:
		_go_after()
		return
	if _bot.walking() and _now() - _since < 45.0:
		if _bot.way_left() < 3.5 and _bot.eyes.sees(target):
			_bot.camera.raise(true) # already looking through it on the last steps
			_aim(k)
		return
	_bot.stop()
	_bot.crouch(_bot.photography.plan.low)
	_bot.camera.raise(true)
	_ready_at = INF
	_rash = _bot.rng.randf() < _bot.is_like.mistakes
	_aim(k)
	_bot.camera.misjudge(_bot.rng, _bot.is_like.aim_error)
	_become(Doing.FRAMING)


func _aim(k: Dictionary) -> void:
	var since := minf(_now() - k.seen, 1.0) if k.subject.moves else 0.0
	var v := _bot.photography.aim_at(_bot.camera.pose().xform.origin, target, _bot.eyes.known, since)
	_bot.camera.face(v.yaw, v.pitch, v.drift)
	_bot.camera.set_zoom(v.zoom)


func _frame(k: Dictionary) -> void:
	_aim(k)
	hint = ""
	if _objective().contested and not _bot.within_reach(target):
		_become(Doing.CHOOSING)
		return
	var waited := _now() - _since
	if not _bot.camera.steady():
		if waited > _bot.is_like.patience and _bot.photography.plan.fill > 0.3 and _objective().rule != Objective.Rule.CLOSE_UP:
			_bot.photography.plan.fill *= 0.93 # too restless for such a tight frame
		if waited > _bot.is_like.patience * 2.0 + 1.5:
			_try_elsewhere()
		return
	var view := _bot.viewfinder(index)
	if view.sharp < _bot.is_like.sharp and not _bot.camera.hunting() and not _rash:
		_bot.camera.autofocus()
		_ready_at = INF
		return
	hint = view.missing
	var good: bool = view.missing == "" and not _bot.camera.hunting()
	if good or _rash or (_bot.time_left() < LAST_CALL and view.shows and _bot.round_state.uses_left > 1):
		if _ready_at == INF:
			_ready_at = _now() + _bot.rng.randf_range(_bot.is_like.reaction[0], _bot.is_like.reaction[1])
		elif _now() >= _ready_at and _bot.shoot():
			_tries += 1
			if not _objective().done() and _tries >= TRIES:
				_give_up()
			else:
				if not _objective().done():
					_failed.append(_bot.photography.plan.at)
				_become(Doing.LOOKING_AT_IT)
		return
	_ready_at = INF
	if waited > _bot.is_like.patience + 1.0:
		_try_elsewhere()
	else:
		_correct(k)


## Does what the viewfinder says, as long as it is a small thing: zoom, or a step or two.
func _correct(k: Dictionary) -> void:
	var p := _bot.photography.plan
	if hint.begins_with("Fit more"):
		p.fill = maxf(p.fill * 0.85, 0.12)
	elif hint.contains("loser") or hint.begins_with("Too small"):
		if _bot.camera.zoom < Framing.ZOOM_MAX * 0.95 and not hint.begins_with("Get "):
			p.fill = minf(p.fill * 1.15, 0.85)
		elif not _bot.walking():
			var here := Vector2(_bot.body.global_position.x, _bot.body.global_position.z)
			_bot.go(here.move_toward(Vector2(k.at.x, k.at.z), 1.6), true)


func _try_elsewhere() -> void:
	_tries += 1
	_failed.append(_bot.photography.plan.at)
	_bot.camera.raise(false)
	_bot.crouch(false)
	if _tries >= TRIES:
		_give_up()
	else:
		_go_after()


func _give_up() -> void:
	_bot.planner.given_up[index] = _now() + PAUSE
	_bot.eyes.known[target].tried += 1
	_tries = 0
	_failed.clear()
	_become(Doing.CHOOSING)


## Nothing left to photograph: a quiet walk, until something is worth another try.
func _stroll() -> void:
	if _bot.round_state.uses_left > 0 and _now() - _since > 3.0 and not _bot.planner.choose(_bot.round_state.objectives, _bot.eyes.known, _bot.body.global_position, _now(), _bot.within_reach).is_empty():
		_become(Doing.CHOOSING)
	elif not _bot.walking() and _bot.rng.randf() < 0.08:
		var here := Vector2(_bot.body.global_position.x, _bot.body.global_position.z)
		_bot.go(here + Vector2(_bot.rng.randf_range(5.0, 14.0), 0).rotated(_bot.rng.randf() * TAU), true)
