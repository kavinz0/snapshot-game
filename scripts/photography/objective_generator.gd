class_name ObjectiveGenerator
extends RefCounted
## Picks five objectives that are varied and that a player can actually finish in time.
## Same seed, same park, same config: same result on every device.
## Alone: generate(). With others: sets(), two shared objectives and three individual ones.

const COUNT := 5
const GOOD_DISTANCE := 11.0 ## nobody has to touch a subject, only get this close

const FILE := "res://data/objectives.json"
const PLACES := 8 ## players in a match, each with a set of their own
const TRIES := 96 ## how many possible sets are walked through in thought to find eight equal ones
const SAME_ONE := 3 ## how many players may get the same individual objective; with 2, some would have to walk 50 m more
const VARIETY := 4 ## a difficulty needs this many objectives of each family, or near and far ones cannot be balanced

static var _catalog: Array = []


static func catalog() -> Array:
	if _catalog.is_empty():
		_catalog = (load(FILE) as JSON).data.objectives
	return _catalog


static func generate(seed_value: int, spawn: Vector3, subjects: Array[PhotoSubject], config := MatchConfig.named()) -> Array[Objective]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var places := _places(subjects)
	var pool: Array = catalog().filter(func(c: Dictionary) -> bool: return places.has(c.kind))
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
		out.append(_objective(c, places, config))
	return out


static func _places(subjects: Array[PhotoSubject]) -> Dictionary:
	var out := {}
	for s in subjects:
		out.get_or_add(s.kind, []).append(s)
	return out


static func _objective(c: Dictionary, places: Dictionary, config: MatchConfig) -> Objective:
	var o := Objective.new()
	o.id = c.id
	o.kind = c.kind
	o.title = c.title
	o.icon = c.icon
	o.difficulty = int(c.level)
	o.rule = Objective.RULES[c.get("rule", "show")]
	o.min_size = config.min_size
	o.zone = places[c.kind][0].zone
	return o


## What each of the eight places in a match has to photograph. `shared` are the ids the server drew
## for everybody; the others differ from player to player but are equally hard, about equally far
## apart, and never ask for the shared subjects again. Every device works out the same eight lists.
static func sets(seed_value: int, spawn: Vector3, subjects: Array[PhotoSubject], config: MatchConfig, shared: Array[String]) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("sets%d" % seed_value)
	var places := _places(subjects)
	var first: Array = shared.map(func(id: String) -> Dictionary: return catalog().filter(func(c: Dictionary) -> bool: return c.id == id)[0])
	var taken := {}
	var level := 0
	for c: Dictionary in first:
		taken[c.kind] = true
		level += int(c.level)
	var pool: Array = catalog().filter(func(c: Dictionary) -> bool: return places.has(c.kind) and not taken.has(c.kind))
	var picks := _same_level(pool, _families(first, config), config.complexity - level)
	_shuffle(picks, rng)
	var chosen := _equal_routes(picks, first, spawn, places, config)
	_shuffle(chosen, rng) # the first place must not always get the shortest way
	var out := []
	for pick: Array in chosen:
		var list: Array[Objective] = []
		for c: Dictionary in first:
			var o := _objective(c, places, config)
			o.shared = true
			o.contested = config.exhaustible.has(c.family)
			list.append(o)
		for c: Dictionary in pick:
			list.append(_objective(c, places, config))
		out.append(list)
	return out


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var k: Variant = list[i]
		list[i] = list[j]
		list[j] = k


## The families that are still missing for a player when the shared ones are known.
static func _families(first: Array, config: MatchConfig) -> Array[String]:
	var living := config.living_subjects - first.filter(func(c: Dictionary) -> bool: return c.family == "animal").size()
	var out: Array[String] = []
	for i in COUNT - first.size():
		out.append("animal" if i < living else ("detail" if i == COUNT - first.size() - 1 else "landmark"))
	return out


## Every combination of one difficulty: the one closest to `wanted` that offers enough variety for
## all places.
static func _same_level(pool: Array, families: Array[String], wanted: int) -> Array:
	var by := {}
	_combine(pool, families, [], 0, by)
	var levels := by.keys()
	levels.sort_custom(func(a: int, b: int) -> bool: return absi(a - wanted) < absi(b - wanted) or (absi(a - wanted) == absi(b - wanted) and a < b))
	for l: int in levels:
		var enough := true
		for i in families.size():
			var ids := {}
			for pick: Array in by[l]:
				ids[pick[i].id] = true
			enough = enough and ids.size() >= VARIETY
		if enough:
			return by[l]
	return by[levels[0]]


static func _combine(pool: Array, families: Array[String], pick: Array, from: int, by: Dictionary) -> void:
	var i := pick.size()
	if i == families.size():
		by.get_or_add(pick.reduce(func(sum: int, c: Dictionary) -> int: return sum + int(c.level), 0), []).append(pick)
		return
	for n in range(from if i > 0 and families[i] == families[i - 1] else 0, pool.size()):
		var c: Dictionary = pool[n]
		if c.family == families[i] and not pick.any(func(o: Dictionary) -> bool: return o.kind == c.kind):
			_combine(pool, families, pick + [c], n + 1, by)


## Eight of the combinations whose ways through the park are closest in length. Usually the first
## 96 are enough; a hard pair of shared objectives makes it look at more.
static func _equal_routes(picks: Array, first: Array, spawn: Vector3, places: Dictionary, config: MatchConfig) -> Array:
	var ways := []
	for i in picks.size():
		var route := shortest_route(first + picks[i], spawn, places)
		if route <= config.route_limit():
			ways.append([route, picks[i]])
		if (i + 1) % TRIES == 0 or i == picks.size() - 1:
			var best := _closest_eight(ways, SAME_ONE)
			if not best.is_empty():
				return best
	var any := _closest_eight(ways, PLACES)
	if not any.is_empty():
		return any
	return range(PLACES).map(func(i: int) -> Array: return picks[i % picks.size()])


static func _closest_eight(ways: Array, same: int) -> Array:
	ways.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var best := []
	var best_gap := INF
	for from in ways.size():
		var users := {}
		var some := []
		for i in range(from, ways.size()):
			var gap: float = ways[i][0] - ways[from][0]
			if gap >= best_gap:
				break
			var pick: Array = ways[i][1]
			if pick.any(func(c: Dictionary) -> bool: return users.get(c.id, 0) >= same):
				continue
			for c: Dictionary in pick:
				users[c.id] = users.get(c.id, 0) + 1
			some.append(pick)
			if some.size() == PLACES:
				best_gap = gap
				best = some
				break
	return best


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
		level += int(c.level)
	var off := absf(level - config.complexity)
	return maxf(route - config.route_limit(), 0.0) + maxf(minf(config.route_min, config.route_limit() * 0.7) - route, 0.0) + (30.0 if zones.size() < 2 else 0.0) + off * (3.0 if off > 1.0 else 0.0)


## Length of the best order to visit all five, going to the nearest example of each kind.
static func shortest_route(pick: Array, spawn: Vector3, places: Dictionary) -> float:
	var kinds: Array = pick.map(func(c: Variant) -> String: return c.kind)
	return _route(spawn, kinds, places)


## `limit`: a way that gets longer than this is given up early.
static func _route(from: Vector3, kinds: Array, places: Dictionary, limit := INF) -> float:
	if kinds.is_empty():
		return 0.0
	var best := limit
	for i in kinds.size():
		var near: PhotoSubject
		var d := INF
		for s: PhotoSubject in places[kinds[i]]:
			var e := Vector2(s.position.x - from.x, s.position.z - from.z).length() - s.half.length() * 0.6
			if e < d:
				d = e
				near = s
		var walk := maxf(d - GOOD_DISTANCE, 0.0)
		if walk >= best:
			continue
		var rest := kinds.duplicate()
		rest.remove_at(i)
		var stop := from.move_toward(Vector3(near.position.x, from.y, near.position.z), walk)
		best = minf(best, walk + _route(stop, rest, places, best - walk))
	return best
