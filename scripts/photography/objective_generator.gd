class_name ObjectiveGenerator
extends RefCounted
## Picks five objectives that are varied and that a player can actually finish in time.
## Same seed, same park, same config: same five for everyone.

const COUNT := 5
const GOOD_DISTANCE := 11.0 ## nobody has to touch a subject, only get this close

const CATALOG := [
	{"kind": "duck", "title": "Photograph a duck", "icon": "duck", "level": 2, "family": "animal"},
	{"kind": "duck", "title": "Close-up of a duck", "icon": "duck", "level": 3, "family": "animal", "rule": Objective.Rule.CLOSE_UP},
	{"kind": "deer", "title": "Photograph a deer", "icon": "deer", "level": 3, "family": "animal"},
	{"kind": "butterfly", "title": "Photograph a butterfly", "icon": "butterfly", "level": 3, "family": "animal"},
	{"kind": "bridge", "title": "Photograph the stone bridge", "icon": "bridge", "level": 1, "family": "landmark"},
	{"kind": "bridge", "title": "The bridge and its reflection", "icon": "reflection", "level": 2, "family": "landmark", "rule": Objective.Rule.REFLECTION},
	{"kind": "gazebo", "title": "Photograph the gazebo", "icon": "gazebo", "level": 1, "family": "landmark"},
	{"kind": "gazebo", "title": "The gazebo and its reflection", "icon": "reflection", "level": 2, "family": "landmark", "rule": Objective.Rule.REFLECTION},
	{"kind": "dock", "title": "Photograph the dock", "icon": "dock", "level": 1, "family": "landmark"},
	{"kind": "fountain", "title": "Photograph the fountain", "icon": "fountain", "level": 2, "family": "landmark"},
	{"kind": "lookout", "title": "Photograph the lookout tower", "icon": "tower", "level": 2, "family": "landmark"},
	{"kind": "playground", "title": "Photograph the playground", "icon": "swing", "level": 1, "family": "landmark"},
	{"kind": "stones", "title": "Photograph the standing stones", "icon": "stones", "level": 2, "family": "landmark"},
	{"kind": "bench", "title": "Photograph a park bench", "icon": "bench", "level": 1, "family": "detail"},
	{"kind": "lily", "title": "Photograph water lilies", "icon": "lily", "level": 1, "family": "detail"},
	{"kind": "flower_pink", "title": "Photograph pink flowers", "icon": "flower", "level": 1, "family": "detail"},
	{"kind": "flower_violet", "title": "Photograph violet flowers", "icon": "flower", "level": 1, "family": "detail"},
	{"kind": "flower_white", "title": "Photograph white flowers", "icon": "flower", "level": 2, "family": "detail"},
	{"kind": "flower_gold", "title": "Photograph golden flowers", "icon": "flower", "level": 2, "family": "detail"},
]


static func generate(seed_value: int, spawn: Vector3, subjects: Array[PhotoSubject], config := MatchConfig.named()) -> Array[Objective]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var places := {}
	for s in subjects:
		if not places.has(s.kind):
			places[s.kind] = []
		places[s.kind].append(s)
	var pool: Array = CATALOG.filter(func(c: Dictionary) -> bool: return places.has(c.kind))
	var best: Array = []
	var best_penalty := INF
	for attempt in 60:
		var pick := _draw(rng, pool, config.living_subjects)
		var penalty := _penalty(pick, spawn, places, config)
		if penalty < best_penalty:
			best_penalty = penalty
			best = pick
		if penalty <= 0.0:
			break
	var out: Array[Objective] = []
	for c: Dictionary in best:
		var o := Objective.new()
		o.kind = c.kind
		o.title = c.title
		o.icon = c.icon
		o.difficulty = c.level
		o.rule = c.get("rule", Objective.Rule.SHOW)
		o.min_size = config.min_size
		o.zone = places[c.kind][0].zone
		out.append(o)
	return out


## Some living things, then landmarks and one detail, never the same subject twice.
static func _draw(rng: RandomNumberGenerator, pool: Array, living: int) -> Array:
	var pick: Array = []
	var used := {}
	for i in COUNT:
		var family := "animal" if i < living else ("detail" if i == COUNT - 1 else "landmark")
		var choices := pool.filter(func(c: Dictionary) -> bool: return c.family == family and not used.has(c.kind))
		if choices.is_empty():
			choices = pool.filter(func(c: Dictionary) -> bool: return not used.has(c.kind))
		var c: Dictionary = choices[rng.randi() % choices.size()]
		used[c.kind] = true
		pick.append(c)
	return pick


static func _penalty(pick: Array, spawn: Vector3, places: Dictionary, config: MatchConfig) -> float:
	var route := shortest_route(pick, spawn, places)
	var zones := {}
	var level := 0
	for c: Dictionary in pick:
		zones[places[c.kind][0].zone] = true
		level += c.level
	var off := absf(level - config.complexity)
	return maxf(route - config.route_limit(), 0.0) + maxf(minf(config.route_min, config.route_limit() * 0.7) - route, 0.0) + (30.0 if zones.size() < 2 else 0.0) + off * (3.0 if off > 1.0 else 0.0)


## Length of the best order to visit all five, going to the nearest example of each kind.
static func shortest_route(pick: Array, spawn: Vector3, places: Dictionary) -> float:
	var kinds: Array = pick.map(func(c: Variant) -> String: return c.kind)
	return _route(spawn, kinds, places)


static func _route(from: Vector3, kinds: Array, places: Dictionary) -> float:
	if kinds.is_empty():
		return 0.0
	var best := INF
	for i in kinds.size():
		var rest := kinds.duplicate()
		rest.remove_at(i)
		var near: PhotoSubject
		var d := INF
		for s: PhotoSubject in places[kinds[i]]:
			var e := Vector2(s.position.x - from.x, s.position.z - from.z).length() - s.half.length() * 0.6
			if e < d:
				d = e
				near = s
		var walk := maxf(d - GOOD_DISTANCE, 0.0)
		var stop := from.move_toward(Vector3(near.position.x, from.y, near.position.z), walk)
		best = minf(best, walk + _route(stop, rest, places))
	return best
