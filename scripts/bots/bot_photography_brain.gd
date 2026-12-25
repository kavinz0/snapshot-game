class_name BotPhotographyBrain
extends RefCounted
## Where to stand for a photo and how to frame it. The bot imagines the view from a few places
## around the spot where it believes the subject to be, and compares them. The imagined subject is a
## stand-in at that spot, never the real one, so a duck that has swum on is missed as it would be by
## a person. How many places a bot thinks of, and what it notices about them, depends on its tier.

class Plan:
	var at := Vector2.ZERO
	var low := false
	var aside := Vector2.ZERO ## where the subject goes in the frame, -1 to 1; zero is the middle
	var fill := 0.5
	var cost := INF
	var works := false ## as far as it can tell in advance

const RINGS := 6
const EDGE := 0.9 ## of the greatest distance that counts

var plan: Plan
var thinking := false

var _main: Main
var _like: BotPersonality
var _rng: RandomNumberGenerator
var _nav: BotNavigation
var _ghosts: Array[PhotoSubject] = []
var _objective: Objective
var _around := Vector3.ZERO
var _from := Vector3.ZERO
var _spots: Array[Vector2] = []
var _others: Array[PhotoSubject] = []
var _left := 0


func _init(main: Main, like: BotPersonality, nav: BotNavigation, rng: RandomNumberGenerator) -> void:
	_main = main
	_like = like
	_nav = nav
	_rng = rng
	for i in 2:
		var g := PhotoSubject.new()
		main.world.add_child(g)
		g.remove_from_group("photo_subjects")
		_ghosts.append(g)


func clear() -> void:
	for g in _ghosts:
		g.queue_free()
	_ghosts.clear()


## Starts thinking about a photo of what `known` says. `avoid` are places that did not work.
func begin(o: Objective, id: String, known: Dictionary, from: Vector3, avoid: Array[Vector2]) -> void:
	_objective = o
	_from = from
	plan = null
	thinking = true
	_imagine(_ghosts[0], known[id])
	_around = known[id].at
	_others.clear()
	if o.rule == Objective.Rule.PAIR:
		var mate := _mate(id, known)
		if mate != "":
			_imagine(_ghosts[1], known[mate])
			_others.append(_ghosts[1])
	elif o.rule == Objective.Rule.FOREGROUND:
		for k: Dictionary in known.values():
			if k.sure and not k.subject.moves and k.subject.kind != o.kind and k.at.distance_to(_around) < 14.0:
				_others.append(k.subject)
	var s := _ghosts[0]
	var near := maxf(s.half.length() * 0.9 + 0.7, 1.3)
	var far := maxf(s.photo_range() * {Objective.Rule.REFLECTION: Objective.REFLECTION_RANGE, Objective.Rule.PAIR: 1.5}.get(o.rule, 1.0) * EDGE, near + 1.0)
	_spots.clear()
	var turned := _rng.randf() * TAU
	for r in RINGS:
		var away := near * pow(far / near, r / (RINGS - 1.0))
		for i in 14:
			var p := Vector2(_around.x, _around.z) + Vector2(away, 0).rotated(turned + TAU * (i + 0.5 * (r % 2)) / 14.0)
			if _nav.can_stand(p) and not avoid.any(func(a: Vector2) -> bool: return a.distance_to(p) < 2.5):
				_spots.append(p)
	for i in range(_spots.size() - 1, 0, -1):
		var k := _rng.randi_range(0, i)
		var swap := _spots[i]
		_spots[i] = _spots[k]
		_spots[k] = swap
	_left = _like.spots


func _imagine(g: PhotoSubject, k: Dictionary) -> void:
	var s: PhotoSubject = k.subject
	g.id = s.id
	g.kind = s.kind
	g.half = s.half
	g.moves = s.moves
	g.global_transform = Transform3D(Basis.IDENTITY if s.moves else s.global_basis, k.at)


func _mate(id: String, known: Dictionary) -> String:
	var best := ""
	var near := 9.0
	for other: String in known:
		var k: Dictionary = known[other]
		if other != id and k.sure and k.subject.kind == known[id].subject.kind and k.at.distance_to(known[id].at) < near:
			near = k.at.distance_to(known[id].at)
			best = other
	return best


## Imagines a few more places. False when there is nothing left to think about.
func step(views: int) -> bool:
	while thinking and views > 0:
		if _spots.is_empty() or _left <= 0:
			thinking = false
			break
		var spot: Vector2 = _spots.pop_back()
		if not _worth_a_look(spot):
			continue
		_left -= 1
		views -= 1
		_consider(spot)
	return thinking


## What anybody knows without going there: for a photo against the light one has to stand opposite
## the sun, and to look down on something one has to be close.
func _worth_a_look(p: Vector2) -> bool:
	if _like.tier == "casual" and _rng.randf() < 0.35:
		return true # did not think of that
	var to := _around - Vector3(p.x, _main.park.data.height_at(p.x, p.y) + PlayerController.STAND_EYE, p.y)
	var sun := _main.park.data.sun_dir
	match _objective.rule:
		Objective.Rule.BACKLIGHT, Objective.Rule.SILHOUETTE:
			return absf(Vector2(to.x, to.z).angle_to(Vector2(sun.x, sun.z))) < deg_to_rad(Objective.SUN_SIDE - 4.0)
		Objective.Rule.FROM_ABOVE:
			return atan2(to.y, Vector2(to.x, to.z).length()) < -deg_to_rad(Objective.LOOK_DOWN + 2.0)
		Objective.Rule.LOW_ANGLE:
			return atan2(to.y + PlayerController.STAND_EYE - PlayerController.LOW_EYE, Vector2(to.x, to.z).length()) > deg_to_rad(Objective.LOOK_UP + 1.0)
	return true


func _consider(spot: Vector2) -> void:
	var o := _objective
	var data := _main.park.data
	var ground := data.height_at(spot.x, spot.y)
	var hit := _main.world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(spot.x, ground + 5.0, spot.y), Vector3(spot.x, ground - 1.0, spot.y), 3))
	var feet: float = hit.position.y if not hit.is_empty() else ground
	if feet - ground > 4.0:
		return
	var p := Plan.new()
	p.at = spot
	p.low = o.rule in [Objective.Rule.LOW_ANGLE, Objective.Rule.SILHOUETTE] or (_like.thirds > 0.0 and _ghosts[0].moves and o.rule != Objective.Rule.FROM_ABOVE and _rng.randf() < 0.4)
	p.fill = maxf(_rng.randf_range(_like.fill[0], _like.fill[1]), Objective.CLOSE_UP_SPAN + 0.06 if o.rule == Objective.Rule.CLOSE_UP else o.min_size + 0.04)
	if o.rule not in [Objective.Rule.PAIR, Objective.Rule.REFLECTION] and p.fill < 0.62 and _rng.randf() < _like.thirds:
		p.aside = Vector2([-1, 1][_rng.randi() % 2] / 3.0, [0.0, 0.0, -1.0 / 3.0][_rng.randi() % 3])
	var eye := Vector3(spot.x, feet + (PlayerController.LOW_EYE if p.low else PlayerController.STAND_EYE), spot.y)
	var view := framing(eye, _ghosts[0], p)
	var pose := Framing.Pose.new()
	pose.xform = Transform3D(Basis.from_euler(Vector3(view.pitch, view.yaw, 0)), eye)
	pose.zoom = view.zoom
	pose.focus = eye.distance_to(_ghosts[0].global_position)
	var all: Array[PhotoSubject] = [_ghosts[0]]
	all.append_array(_others)
	var seen := _main._finder.look(pose, all)
	var s := {}
	for x in seen:
		if x.subject == _ghosts[0]:
			s = x
	p.cost = Vector2(_from.x, _from.z).distance_to(spot) / BotObjectivePlanner.PACE + (4.0 if _nav.wet(spot) else 0.0)
	if s.is_empty():
		return
	p.works = o.judge(s, pose, data, seen) == ""
	p.cost += 0.0 if p.works else 30.0
	p.cost += (1.0 - s.clear) * 6.0 + absf(s.span - p.fill) * 6.0
	if _like.light > 0.0 and o.rule not in [Objective.Rule.BACKLIGHT, Objective.Rule.SILHOUETTE]:
		p.cost += _like.light * 3.5 * (1.0 - Framing.beside_sun(pose, _ghosts[0].global_position, data) / 180.0)
	if plan == null or p.cost < plan.cost:
		plan = p


## Where to point the camera, and how far to zoom, to frame something that stands at a place the
## bot sees. {yaw, pitch, zoom}
func framing(eye: Vector3, s: PhotoSubject, p: Plan) -> Dictionary:
	var at := s.global_position
	var top := at.y + s.half.y
	if _objective.rule == Objective.Rule.PAIR and not _others.is_empty():
		at = (at + _others[0].global_position) * 0.5
	elif _objective.rule == Objective.Rule.REFLECTION:
		at.y = 0.0
	var to := at - eye
	var pose := Framing.Pose.new()
	var yaw := atan2(-to.x, -to.z)
	var pitch := atan2(to.y, Vector2(to.x, to.z).length())
	pose.xform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0)), eye)
	var m := Framing.measure(pose, s.global_transform, s.half)
	var size := 1.0
	if m.ok:
		size = maxf(m.rect.size.x, m.rect.size.y) * 0.5
		if _objective.rule == Objective.Rule.PAIR and not _others.is_empty():
			var other := Framing.measure(pose, _others[0].global_transform, _others[0].half)
			if other.ok:
				var both: Rect2 = m.rect.merge(other.rect)
				size = maxf(maxf(absf(both.position.x), absf(both.end.x)), maxf(absf(both.position.y), absf(both.end.y))) * 1.15 * p.fill
		elif _objective.rule == Objective.Rule.REFLECTION:
			size = maxf(size, maxf(Framing.project(pose, Vector3(at.x, top, at.z)).y, absf(Framing.project(pose, Vector3(at.x, -s.global_position.y, at.z)).y)) * 1.12 * p.fill)
	var zoom := clampf(p.fill / maxf(size, 0.001), Framing.ZOOM_MIN, Framing.ZOOM_MAX)
	var t := tan(deg_to_rad(Framing.photo_fov(zoom)) * 0.5)
	return {"yaw": yaw + atan(p.aside.x * t * Framing.ASPECT), "pitch": pitch - atan(p.aside.y * t), "zoom": zoom}


## The same for what is really in front of the camera, as the bot last saw it, with how fast the
## view has to turn to stay on it: {yaw, pitch, zoom, drift}
func aim_at(eye: Vector3, id: String, known: Dictionary, since: float) -> Dictionary:
	var k: Dictionary = known[id]
	_imagine(_ghosts[0], k)
	if not _others.is_empty() and _objective.rule == Objective.Rule.PAIR:
		var mate := _mate(id, known)
		if mate != "":
			_imagine(_ghosts[1], known[mate])
	var drift := Vector2.ZERO
	if k.moving.length() > 0.05:
		var now := framing(eye, _ghosts[0], plan)
		_ghosts[0].global_position += k.moving * 0.2
		var soon := framing(eye, _ghosts[0], plan)
		_ghosts[0].global_position += k.moving * (since - 0.2)
		drift = Vector2(wrapf(soon.yaw - now.yaw, -PI, PI), soon.pitch - now.pitch) / 0.2
	var out := framing(eye, _ghosts[0], plan)
	out.drift = drift
	return out
