extends Node
## Headless unit tests: tools/gd.sh 60 --headless res://tests/run_tests.tscn

var _failed := 0
var _checks := 0


func _ready() -> void:
	for m in get_method_list():
		if (m.name as String).begins_with("test_"):
			var before := _failed
			call(m.name)
			print("%s %s" % ["ok  " if _failed == before else "FAIL", m.name])
	print("[tests] %d checks, %d failed" % [_checks, _failed])
	_stand_in.free()
	get_tree().quit(1 if _failed > 0 else 0)


func check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("  FAILED: ", what)


func near(a: float, b: float, what: String, tolerance := 0.001) -> void:
	check(absf(a - b) <= tolerance, "%s: %f is not %f" % [what, a, b])


func _pose(at := Vector3.ZERO, zoom := 1.0, focus := 10.0) -> Framing.Pose:
	var p := Framing.Pose.new()
	p.xform = Transform3D(Basis.IDENTITY, at)
	p.zoom = zoom
	p.focus = focus
	return p


func _subject(kind: String, at: Vector3, zone := "A", half := Vector3.ONE) -> PhotoSubject:
	var s := PhotoSubject.new()
	s.kind = kind
	s.id = kind
	s.zone = zone
	s.half = half
	s.position = at
	return s


var _stand_in := PhotoSubject.new()


func _sighting(kind: String, issue := "", span := 0.3, depth := 5.0) -> Dictionary:
	return {"kind": kind, "issue": issue, "span": span, "subject": _stand_in, "depth": depth}


func _open(kind: String, rule := Objective.Rule.SHOW) -> Objective:
	var o := Objective.new()
	o.kind = kind
	o.rule = rule
	o.title = kind
	return o


func _shot(kinds: Array) -> Photo:
	var p := Photo.new()
	p.pose = _pose()
	for k in kinds:
		p.sightings.append(_sighting(k))
	return p


var no_water := func(_x: float, _z: float) -> bool: return false
var all_water := func(_x: float, _z: float) -> bool: return true


func test_projection_centre_and_edges() -> void:
	var p := Framing.project(_pose(), Vector3(0, 0, -10))
	near(p.x, 0.0, "centre x")
	near(p.z, 10.0, "depth")
	var edge := 10.0 * tan(deg_to_rad(Framing.photo_fov(1.0)) * 0.5)
	near(Framing.project(_pose(), Vector3(0, edge, -10)).y, 1.0, "top edge")
	near(Framing.project(_pose(), Vector3(edge * Framing.ASPECT, 0, -10)).x, 1.0, "right edge")


func test_behind_camera_is_not_measured() -> void:
	check(not Framing.measure(_pose(), Transform3D(Basis.IDENTITY, Vector3(0, 0, 10)), Vector3.ONE).ok, "subject behind the camera")


func test_zoom_scales_size() -> void:
	var box := Transform3D(Basis.IDENTITY, Vector3(0, 0, -40))
	var a := Framing.measure(_pose(), box, Vector3.ONE * 0.5)
	var b := Framing.measure(_pose(Vector3.ZERO, 3.0), box, Vector3.ONE * 0.5)
	near(b.span / a.span, 3.0, "3x zoom triples size", 0.01)


func test_partly_out_of_frame() -> void:
	var edge := 10.0 * tan(deg_to_rad(Framing.photo_fov(1.0)) * 0.5) * Framing.ASPECT
	var m := Framing.measure(_pose(), Transform3D(Basis.IDENTITY, Vector3(edge, 0, -10)), Vector3(1, 1, 0.01))
	near(m.inside, 0.5, "half outside", 0.02)


func test_focus_falls_off() -> void:
	near(Framing.sharpness(10.0, 10.0, 3.0), 1.0, "in focus")
	check(Framing.sharpness(3.0, 60.0, 3.0) < 0.1, "near subject, far focus is soft")
	check(Framing.sharpness(12.0, 10.0, 1.0) > Framing.sharpness(12.0, 10.0, 6.0), "long lens is less forgiving")


func test_reflection_needs_water_and_frame() -> void:
	var pose := _pose(Vector3(0, 2, 0))
	pose.xform.basis = Basis(Vector3.RIGHT, -0.15)
	check(Framing.reflection_visible(pose, Vector3(0, 2, -30), all_water), "reflection visible over water")
	check(not Framing.reflection_visible(pose, Vector3(0, 2, -30), no_water), "no reflection on land")
	pose.xform.basis = Basis(Vector3.RIGHT, 0.6)
	check(not Framing.reflection_visible(pose, Vector3(0, 2, -30), all_water), "camera tilted away")


func test_round_files_photos() -> void:
	var r := PhotoRound.new()
	r.objectives = [_open("duck"), _open("bridge")] as Array[Objective]
	check(r.file(_shot(["bench"]), no_water).objective == -1, "wrong subject completes nothing")
	check(r.completed() == 0, "nothing completed yet")
	check(r.file(_shot(["bridge", "duck"]), no_water).objective == 1, "most prominent subject first")
	check(r.file(_shot(["bridge", "duck"]), no_water).objective == 0, "open objective beats a finished one")
	var again := _shot(["duck"])
	check(r.file(again, no_water).retake, "retake recognised")
	check(r.objectives[0].photo == again, "retake replaces the photo")
	check(r.completed() == 2, "two completed")


func test_missed_objective_never_counts() -> void:
	var r := PhotoRound.new()
	r.objectives = [_open("duck"), _open("bridge"), _open("deer")] as Array[Objective]
	r.file(_shot(["duck"]), no_water)
	r.file(_shot([]), no_water)
	var s := r.selection()
	check(s.size() == 3, "one slot per objective")
	check(s[0].objective == 0, "completed slot keeps its objective")
	check(s[1] != null and s[1].objective == -1, "spare shot fills a slot without the objective")
	check(s[2] == null, "empty slot stays empty")


func test_close_up_and_issue() -> void:
	var o := _open("duck", Objective.Rule.CLOSE_UP)
	check(o.judge(_sighting("duck", "", 0.2), _pose(), no_water) != "", "too small for a close-up")
	check(o.judge(_sighting("duck", "", 0.6), _pose(), no_water) == "", "fills the frame")
	check(o.judge(_sighting("duck", "blocked", 0.6), _pose(), no_water) == "blocked", "issue is passed on")


func test_photo_range_forces_movement() -> void:
	var o := _open("duck")
	var reach := _stand_in.photo_range()
	check(o.judge(_sighting("duck", "", 0.9, reach + 3.0), _pose(), no_water) == "Get 3 m closer", "zoom alone is not enough")
	check(o.judge(_sighting("duck", "", 0.9, reach - 0.1), _pose(), no_water) == "", "close enough counts")
	var duck := PhotoSubject.new()
	duck.half = Vector3(0.2, 0.2, 0.3)
	var tower := PhotoSubject.new()
	tower.half = Vector3(3.0, 5.2, 3.0)
	check(duck.photo_range() < 10.0 and tower.photo_range() > 20.0, "big things can be taken from further away")
	duck.free()
	tower.free()


func test_camera_uses_run_out() -> void:
	var r := PhotoRound.new()
	var n := 0
	while r.use_camera():
		n += 1
	check(n == 10, "exactly ten uses")
	check(not r.use_camera(), "no eleventh")


func test_phase_times() -> void:
	var d := MatchDirector.new()
	d.start_round()
	for i in 190:
		d._process(1.0 / 60.0)
	check(d.phase == MatchDirector.Phase.PHOTOGRAPHY, "photography after three seconds")
	var fast := d.left()
	d._process(29.0) # one enormous frame must not stretch the round
	near(d.left(), fast - 29.0, "clock follows time, not frames", 0.01)
	d._process(1.0)
	check(d.phase == MatchDirector.Phase.REVIEW, "round ends")
	d.free()


func test_objectives_are_fair() -> void:
	var data: ParkData = load("res://assets/parks/evergreen/park.res")
	var subjects: Array[PhotoSubject] = []
	for s in data.subjects:
		subjects.append(_subject(s.kind, s.xform.origin, s.zone, s.half))
	for a in [["duck", Vector3(4, 0, 14), "Lakeside"], ["deer", Vector3(-56, 3, -40), "Old Forest"], ["butterfly", Vector3(55, 1, -3), "Flower Gardens"]]:
		subjects.append(_subject(a[0], a[1], a[2]))
	var places := {}
	for s in subjects:
		if not places.has(s.kind): places[s.kind] = []
		places[s.kind].append(s)
	var seen := {}
	var longest := 0.0
	var total := 0.0
	const ROUNDS := 150
	for i in ROUNDS:
		var picks := ObjectiveGenerator.generate(i, data.spawn, subjects)
		check(picks.size() == 5, "five objectives")
		var kinds := {}
		var zones := {}
		for o in picks:
			kinds[o.kind] = true
			zones[o.zone] = true
			seen[o.title] = seen.get(o.title, 0) + 1
		check(kinds.size() == 5, "no repeated subject, seed %d" % i)
		check(zones.size() >= 2, "spread over zones, seed %d" % i)
		var route := ObjectiveGenerator.shortest_route(picks, data.spawn, places)
		longest = maxf(longest, route)
		total += route
		check(route <= ObjectiveGenerator.MAX_ROUTE + 0.01, "seed %d needs a %.0f m route" % [i, route])
	var a := ObjectiveGenerator.generate(99, data.spawn, subjects).map(func(o: Objective) -> String: return o.title)
	var b := ObjectiveGenerator.generate(99, data.spawn, subjects).map(func(o: Objective) -> String: return o.title)
	check(a == b, "same seed gives the same objectives")
	print("  routes: average %.0f m, longest %.0f m, %d different objectives used" % [total / ROUNDS, longest, seen.size()])
	for s in subjects:
		s.free()


func test_wildlife_is_deterministic_and_in_place() -> void:
	var data: ParkData = load("res://assets/parks/evergreen/park.res")
	var a := Wildlife.new()
	var b := Wildlife.new()
	var park := EvergreenPark.new()
	park.data = data
	a.populate(park)
	b.populate(park)
	var dry := 0
	for i in a.critters.size():
		for t: float in [0.0, 7.3, 21.9, 48.0]:
			var pa := a.critters[i].pose_at(t)
			check(pa.at.is_equal_approx(b.critters[i].pose_at(t).at), "critter %d at %.1f" % [i, t])
			if a.critters[i].species == Critter.Species.DUCK and not data.is_water(pa.at.x, pa.at.z):
				dry += 1
	check(dry == 0, "ducks stay in the lake (%d samples on land)" % dry)
	a.free()
	b.free()
	park.free()
