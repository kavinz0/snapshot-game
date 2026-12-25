class_name BotNavigation
extends RefCounted
## Ways through the park for bots. The map is the one a player learns by walking around: where trees,
## walls and water are. Positions are (x, z).

const WADING := 2.2 ## the lake is slow, and nobody likes wet feet
const OFF_PATH := 1.15 ## people follow paths when they lead the right way

static var _of: ParkData
static var _shared: AStarGrid2D

var _data: ParkData
var _grid: AStarGrid2D


func _init(data: ParkData) -> void:
	_data = data
	if _of != data:
		_shared = _build(data)
		_of = data
	_grid = _shared


static func _build(data: ParkData) -> AStarGrid2D:
	var n := int(ParkData.SIZE)
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, n, n)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.update()
	var paths := [Surface.ALL.find("gravel"), Surface.ALL.find("stone"), Surface.ALL.find("dirt")]
	for z in n: # whole runs at once, one call per square metre would take ten times as long
		var from := 0
		for x in range(1, n + 1):
			var kind := _kind(data, z * n + from, paths)
			if x < n and _kind(data, z * n + x, paths) == kind:
				continue
			var run := Rect2i(from, z, x - from, 1)
			if kind == 0:
				g.fill_solid_region(run)
			elif kind > 1:
				g.fill_weight_scale_region(run, OFF_PATH if kind == 3 else WADING)
			from = x
	return g


## 0 shut, 1 a path, 2 water, 3 anything else.
static func _kind(data: ParkData, i: int, paths: Array) -> int:
	if data.ways[i] != 1:
		return data.ways[i]
	return 1 if data.ground[i] in paths else 3


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i((p + Vector2.ONE * ParkData.SIZE * 0.5).floor())


static func _middle(c: Vector2i) -> Vector2:
	return Vector2(c) + Vector2.ONE * (0.5 - ParkData.SIZE * 0.5)


func can_stand(p: Vector2) -> bool:
	var c := _cell(p)
	return _grid.region.has_point(c) and not _grid.is_point_solid(c)


func wet(p: Vector2) -> bool:
	var c := _cell(p)
	return _grid.region.has_point(c) and _data.ways[c.y * int(ParkData.SIZE) + c.x] == 2


## The nearest place to `p` where somebody can stand.
func nearest(p: Vector2) -> Vector2:
	p = p.limit_length(_data.play_radius - 1.5)
	if can_stand(p):
		return p
	for r in range(1, 14):
		var best := Vector2.INF
		for i in r * 8:
			var q := _middle(_cell(p + Vector2(r, 0).rotated(TAU * i / (r * 8.0))))
			if can_stand(q) and q.distance_squared_to(p) < best.distance_squared_to(p):
				best = q
		if best.is_finite():
			return best
	return p


## The way as few straight pieces as possible, from here to there or as near as one can get.
func path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var goal := nearest(to)
	var cells := _grid.get_id_path(_cell(nearest(from)), _cell(goal), true)
	var out := PackedVector2Array([from])
	var i := 0
	while i < cells.size() - 1:
		var next := i + 1
		for k in range(mini(i + 24, cells.size() - 1), i + 1, -2):
			if straight(out[-1], _middle(cells[k])):
				next = k
				break
		i = next
		out.append(_middle(cells[i]))
	if out.size() > 1 and _cell(goal) == _cell(out[-1]):
		out[-1] = goal
	return out


## Can somebody walk straight from one place to another without hitting anything, or getting wetter?
func straight(a: Vector2, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b) / 0.5)
	var side := (b - a).normalized().orthogonal() * 0.35
	var dry := not wet(a)
	# Reads the map directly: this runs hundreds of times for one way.
	var ways := _data.ways
	var wide := int(ParkData.SIZE)
	var at := a + Vector2.ONE * ParkData.SIZE * 0.5
	var step := (b - a) / maxi(n, 1)
	for i in range(1, n + 1):
		var p := at + step * i
		var left := p + side
		var right := p - side
		if ways[int(left.y) * wide + int(left.x)] == 0 or ways[int(right.y) * wide + int(right.x)] == 0:
			return false
		if dry and i < n and ways[int(p.y) * wide + int(p.x)] == 2:
			return false
	return true


static func length(way: PackedVector2Array) -> float:
	var sum := 0.0
	for i in range(1, way.size()):
		sum += way[i].distance_to(way[i - 1])
	return sum
