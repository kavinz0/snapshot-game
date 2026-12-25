class_name BotObjectivePlanner
extends RefCounted
## Which objective next, and which subject for it. Every way is measured in seconds: walking there,
## looking for something whose place is only a rumour, and how tricky the photo is.

const PACE := 6.0 ## metres a second, with corners
const LOOKING := 7.0 ## seconds to find something that is only a rumour
const TRICKY := {Objective.Rule.SHOW: 0.0, Objective.Rule.CLOSE_UP: 1.0, Objective.Rule.PAIR: 5.0, Objective.Rule.REFLECTION: 2.0, Objective.Rule.BACKLIGHT: 2.5, Objective.Rule.SILHOUETTE: 5.0, Objective.Rule.LOW_ANGLE: 2.0, Objective.Rule.FROM_ABOVE: 2.0, Objective.Rule.FOREGROUND: 4.0}

var given_up := {} ## objective index -> the time from which it is worth another try

var _like: BotPersonality
var _rng: RandomNumberGenerator


func _init(like: BotPersonality, rng: RandomNumberGenerator) -> void:
	_like = like
	_rng = rng


## {index, id} of the next objective and subject, or {} when there is nothing left to do.
## `free` says whether a subject is within reach as far as the bot can tell.
func choose(objectives: Array[Objective], known: Dictionary, from: Vector3, now: float, free: Callable) -> Dictionary:
	var open: Array[int] = []
	for i in objectives.size():
		if not objectives[i].done() and given_up.get(i, -INF) <= now:
			open.append(i)
	if open.is_empty():
		return {}
	var suits := {} # objective index -> its subjects, sorted out once and not at every step of every order
	for i in open:
		suits[i] = _suitable(objectives[i], known, free)
	if _like.route == "whole" and open.size() > 1:
		return _shortest_round(open, objectives, suits, from)
	var best := {}
	for i in open:
		var c := _best_subject(objectives[i], suits[i], from)
		if c.is_empty():
			continue
		c.index = i
		if _like.route == "near": # judges by eye, and not always well
			c.cost *= _rng.randf_range(0.4, 2.5)
		if best.is_empty() or c.cost < best.cost:
			best = c
	return best


## The known subjects that this objective accepts and that are within reach: [{id, at, extra, moves}].
func _suitable(o: Objective, known: Dictionary, free: Callable) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in known:
		var k: Dictionary = known[id]
		if o.accepts(k.subject.kind) and (not o.contested or free.call(id)):
			out.append({"id": id, "at": k.at, "extra": (0.0 if k.sure else LOOKING) + k.tried * LOOKING, "moves": k.subject.moves})
	return out


func _best_subject(o: Objective, suitable: Array[Dictionary], from: Vector3) -> Dictionary:
	var one := {}
	var least := INF
	for k in suitable:
		var cost: float = Vector2(k.at.x - from.x, k.at.z - from.z).length() / PACE * (1.0 + _like.likes.far) + k.extra
		if cost < least:
			least = cost
			one = k
	if one.is_empty():
		return {}
	var best := {"id": one.id, "cost": least + TRICKY[o.rule], "at": one.at}
	best.cost -= _like.likes.animal if one.moves else 0.0
	best.cost -= _like.likes.ruled if o.rule != Objective.Rule.SHOW else 0.0
	best.cost -= _like.likes.shared if o.shared else 0.0
	return best


## Tries every order of the open objectives, at most 120.
func _shortest_round(open: Array[int], objectives: Array[Objective], suits: Dictionary, from: Vector3) -> Dictionary:
	var best := {"cost": INF}
	_go_on(open, objectives, suits, from, 0.0, 1.0, {}, best)
	return best.first if best.has("first") else {}


func _go_on(open: Array[int], objectives: Array[Objective], suits: Dictionary, at: Vector3, cost: float, weight: float, first: Dictionary, best: Dictionary) -> void:
	if cost >= best.cost + 60.0: # likes can lower it again, but not by more
		return
	if open.is_empty():
		if cost < best.cost and not first.is_empty():
			best.cost = cost
			best.first = first
		return
	for i in open:
		var c := _best_subject(objectives[i], suits[i], at)
		var rest := open.duplicate()
		rest.erase(i)
		if c.is_empty():
			_go_on(rest, objectives, suits, at, cost + 40.0, weight, first, best)
			continue
		c.index = i
		# What is done early is certain, so a liking counts most for the first steps.
		_go_on(rest, objectives, suits, c.at, cost + c.cost * weight, weight * 0.97, first if not first.is_empty() else c, best)
