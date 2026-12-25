extends Node
## Headless unit tests: tools/gd.sh 60 --headless res://tests/run_tests.tscn
## Only some of them, by a part of the name: ... res://tests/run_tests.tscn -- only=flowers

var _failed := 0
var _checks := 0


func _ready() -> void:
	Settings.use_scratch()
	var only := ""
	for a in OS.get_cmdline_user_args():
		only = a.trim_prefix("only=") if a.begins_with("only=") else only
	for m in get_method_list():
		if (m.name as String).begins_with("test_") and (only == "" or only in m.name):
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


## A flat park with nothing in it. The sun stands low behind -Z, where the camera of _pose() looks.
func _plain(height: float) -> ParkData:
	var d := ParkData.new()
	d.heights.resize((ParkData.CELLS + 1) * (ParkData.CELLS + 1))
	d.heights.fill(height)
	d.sun_dir = Vector3(0, 0.2, -1).normalized()
	return d


var no_water := _plain(0.0)
var all_water := _plain(-1.0)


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


func _of(ids: Array) -> Photo: # a photo of these subjects, "duck_3" or "bridge", most prominent first
	var p := Photo.new()
	p.pose = _pose()
	for id: String in ids:
		var s := _sighting(id.get_slice("_", 0))
		s.id = id
		p.sightings.append(s)
	return p


func _contest_round() -> PhotoRound:
	var r := PhotoRound.new()
	r.objectives = [_open("duck"), _open("bridge"), _open("deer")] as Array[Objective]
	r.objectives[0].shared = true
	r.objectives[0].contested = true
	return r


func test_a_contested_subject_is_claimed() -> void:
	var r := _contest_round()
	var none_busy := func(_id: String) -> bool: return true
	var busy := func(id: String) -> bool: return id != "duck_3"
	var a := r.aim(_of(["duck_3"]), no_water, none_busy)
	check(a.objective == 0 and a.claim == "duck_3", "a free duck is claimed by its own name")
	a = r.aim(_of(["duck_3"]), no_water, busy)
	check(a.objective == -1 and a.busy == "duck_3", "one that is out of reach completes nothing and says which")
	a = r.aim(_of(["duck_3", "duck_4"]), no_water, busy)
	check(a.objective == 0 and a.claim == "duck_4", "another duck in the same photo still counts")
	a = r.aim(_of(["duck_3", "deer_1"]), no_water, busy)
	check(a.objective == 2 and a.claim == "", "so does another open objective, without a claim")
	r.file(_of(["bridge"]), no_water)
	a = r.aim(_of(["duck_3", "bridge"]), no_water, busy)
	check(a.objective == -1 and a.busy == "duck_3", "but it never replaces a finished photo by accident")
	a = r.aim(_of(["duck_3"]), no_water, busy)
	check(r.photos.size() == 1 and r.uses_left == 10, "asking changes nothing")
	var small := _of(["duck_3"])
	small.sightings[0].issue = "Too small"
	a = r.aim(small, no_water, busy)
	check(a.busy == "" and a.message == "Too small", "a duck that can hardly be seen is no reason to refuse the photo")
	var distant := _of(["duck_3"])
	distant.sightings[0].depth = 99.0
	a = r.aim(distant, no_water, busy)
	check(a.objective == -1 and a.busy == "duck_3", "one in plain sight is, also from too far away, as the viewfinder says")


func test_only_the_claimed_subject_counts() -> void:
	var r := _contest_round()
	var p := _of(["duck_3", "duck_4"])
	check(r.file(p, no_water).objective == -1, "without the server's word a contested subject completes nothing")
	var q := _of(["duck_3", "duck_4"])
	q.claim = "duck_4"
	check(r.file(q, no_water).objective == 0 and q.subject.id == "duck_4", "with it, the photo is judged by the claimed one")
	var liar := _contest_round()
	var fake := _of(["bridge"])
	fake.claim = "duck_4"
	check(liar.file(fake, no_water).objective == 1, "claiming a duck that is not in the photo gains nothing")


func test_a_lost_photo_leaves_no_trace() -> void:
	var r := _contest_round()
	var first := _of(["duck_1"])
	first.claim = "duck_1"
	r.use_camera()
	r.file(first, no_water)
	var retake := _of(["duck_3"])
	retake.claim = "duck_3"
	r.use_camera()
	r.file(retake, no_water)
	var later := _of(["bridge"])
	r.use_camera()
	r.file(later, no_water)
	check(r.objectives[0].photo == retake and retake.number == 2 and later.number == 3, "a retake replaces")
	check(r.undo(2, no_water) == retake, "somebody was faster")
	check(r.objectives[0].photo == first and first.objective == 0, "the earlier photo is back")
	check(r.objectives[1].photo == later and later.number == 3, "other photos keep their objective and number")
	check(r.uses_left == 8, "the camera use is back")
	var next := _of(["deer_1"])
	r.file(next, no_water)
	check(next.number == 4, "a number is never used twice")
	check(r.undo(2, no_water) == null and r.uses_left == 8, "it cannot be lost twice")


## available, captured, exhausted, recovering, available: all from the one time the server sent.
func test_states_of_a_contested_subject() -> void:
	var c := Contest.new(MatchConfig.named())
	var S := Contest.State
	check(c.state("duck_1", 20.0) == S.AVAILABLE and c.is_free("duck_1", 20.0), "free at first")
	c.hear("duck_1", 2, 32.0)
	check([20.0, 20.4].all(func(t: float) -> bool: return c.state("duck_1", t) == S.CAPTURED), "captured")
	check([21.0, 30.4].all(func(t: float) -> bool: return c.state("duck_1", t) == S.EXHAUSTED), "exhausted")
	check([30.6, 31.9].all(func(t: float) -> bool: return c.state("duck_1", t) == S.RECOVERING), "recovering")
	check(c.state("duck_1", 32.0) == S.AVAILABLE and c.is_free("duck_1", 32.0) and not c.is_free("duck_1", 31.9), "available after exactly twelve seconds")
	check(c.is_free("duck_2", 25.0), "other ducks stay free")
	near(c.left("duck_1", 26.0), 6.0, "six seconds left")
	check(c.busy(25.0) == ["duck_1"] and c.busy(33.0).is_empty(), "the list of busy ones empties by itself")
	c.sync({"duck_4": {"by": 1, "until": 40.0}})
	check(c.busy(25.0) == ["duck_4"], "after a drop, the server's list replaces everything")
	c.clear()
	check(c.busy(25.0).is_empty(), "a new match starts clean")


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


## Alone, the theme stays until the player starts. Online it leaves at the server's moment.
func test_reading_the_theme() -> void:
	var P := MatchDirector.Phase
	var d := MatchDirector.new()
	d.now = 50.0
	d.start_round(MatchConfig.named(), d.now, true)
	d._process(40.0)
	check(d.phase == P.THEME, "nobody is rushed when playing alone")
	d.go()
	check(d.phase == P.COUNTDOWN and is_zero_approx(d.since_start()), "the match clock starts with the countdown")
	near(d.left(), 3.0, "a full countdown")
	d.go()
	near(d.left(), 3.0, "a second press changes nothing")
	d._process(3.0)
	check(d.phase == P.PHOTOGRAPHY, "then photography")
	d.free()
	d = MatchDirector.new()
	d.now = 50.0
	d.start_round(MatchConfig.named(), 58.0, true)
	check(d.phase == P.THEME and is_equal_approx(d.left(), 8.0), "online there are eight seconds")
	d.go()
	check(d.phase == P.THEME, "and nobody can start earlier than the others")
	d._process(8.5)
	check(d.phase == P.COUNTDOWN and is_equal_approx(d.left(), 2.5) and is_equal_approx(d.since_start(), 0.5), "the countdown starts at the server's moment, however slow the device")
	d._process(2.5 + 90.0 + 120.0)
	check(d.phase == P.PHOTOGRAPHY, "one phase at a time")
	d._process(0.0)
	d._process(0.0)
	check(d.phase == P.SUBMITTED, "and the match still ends on time")
	d.free()


func test_recent_themes_are_kept() -> void:
	Settings.use_scratch()
	check(Settings.recent_themes.is_empty(), "nothing played yet")
	for id: String in ["golden_hour", "the_other_side", "golden_hour"]:
		Settings.played_theme(id)
	Settings.recent_themes = []
	Settings._load()
	check(Settings.recent_themes == ["golden_hour", "the_other_side"], "kept on this device, newest first: %s" % [Settings.recent_themes])
	var f := ConfigFile.new()
	f.load(Settings.path)
	f.set_value("results", "themes", [3, "golden_hour", {}, "gone"])
	f.save(Settings.path)
	Settings._load()
	check(Settings.recent_themes == ["golden_hour"], "a damaged file does no harm: %s" % [Settings.recent_themes])
	Settings.use_scratch()


func test_camera_uses_run_out() -> void:
	var r := PhotoRound.new()
	var n := 0
	while r.use_camera():
		n += 1
	check(n == 10, "exactly ten uses")
	check(not r.use_camera(), "no eleventh")


func test_phase_times() -> void:
	var d := MatchDirector.new()
	d.start_round(MatchConfig.named())
	for i in 190:
		d._process(1.0 / 60.0)
	check(d.phase == MatchDirector.Phase.PHOTOGRAPHY, "photography after three seconds")
	var fast := d.left()
	d._process(89.0) # one enormous frame must not stretch the round
	near(d.left(), fast - 89.0, "clock follows time, not frames", 0.01)
	d._process(1.0)
	check(d.phase == MatchDirector.Phase.EDITING, "editing starts by itself")
	near(d.left(), 120.0 - (1.0 - (fast - 89.0)), "time lost to a slow frame comes off the next phase", 0.01)
	d._process(d.left())
	check(d.phase == MatchDirector.Phase.SUBMITTED, "editing ends by itself at zero")
	d._process(RoundRules.SUBMITTED_SECONDS + 0.01)
	check(d.phase == MatchDirector.Phase.REVIEW, "then the review")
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
		check(route <= MatchConfig.named().route_limit() + 0.01, "seed %d needs a %.0f m route" % [i, route])
	var a := ObjectiveGenerator.generate(99, data.spawn, subjects).map(func(o: Objective) -> String: return o.title)
	var b := ObjectiveGenerator.generate(99, data.spawn, subjects).map(func(o: Objective) -> String: return o.title)
	check(a == b, "same seed gives the same objectives")
	print("  routes: average %.0f m, longest %.0f m, %d different objectives used" % [total / ROUNDS, longest, seen.size()])
	for s in subjects:
		s.free()


## The park with its real animals, as every device sees it when the countdown starts.
func _real_subjects(data: ParkData, animals: Wildlife) -> Array[PhotoSubject]:
	var out: Array[PhotoSubject] = []
	for s in data.subjects:
		out.append(_subject(s.kind, s.xform.origin, s.zone, s.half))
	var park := EvergreenPark.new()
	park.data = data
	animals.populate(park)
	animals.settle()
	out.append_array(animals.critters)
	park.free()
	return out


## Two objectives for all, three for each player alone: different, but equally hard and equally far.
## Every pair the server can draw, in every theme.
func test_eight_different_sets_are_equally_hard() -> void:
	for theme in MatchTheme.playable():
		_equal_sets_of(theme)


func _equal_sets_of(theme: MatchTheme) -> void:
	var data: ParkData = load("res://assets/parks/evergreen/park.res")
	var animals := Wildlife.new()
	var subjects := _real_subjects(data, animals)
	var places := {}
	for s in subjects:
		places.get_or_add(s.kind, []).append(s)
	var config := MatchConfig.named()
	var may := func(family: String) -> Array: return theme.pool().filter(func(c: Dictionary) -> bool: return c.family == family and not c.get("alone", false))
	var gaps: Array[float] = []
	var slowest := 0
	var rules := 0
	var a_few: Array = may.call("animal")
	var marks: Array = may.call("landmark")
	for i in a_few.size() * marks.size(): # every pair the server can draw
		var shared: Array[String] = [a_few[i % a_few.size()].id, marks[i / a_few.size()].id]
		var before := Time.get_ticks_msec()
		var sets := ObjectiveGenerator.sets(i, data.spawn, subjects, config, shared, theme)
		slowest = maxi(slowest, Time.get_ticks_msec() - before)
		check(sets.size() == 8, "a set for each of eight places")
		var routes: Array[float] = []
		var levels := {}
		var different := {}
		var users := {}
		for list: Array[Objective] in sets:
			check(list.size() == 5, "five objectives")
			check(list[0].id == shared[0] and list[1].id == shared[1], "the shared ones come first, match %d" % i)
			check(list.map(func(o: Objective) -> bool: return o.shared) == [true, true, false, false, false], "two shared, three alone")
			check(list[0].contested and not list[1].contested, "only what exists several times is contested")
			var kinds := {}
			var level := 0
			rules += list.filter(func(o: Objective) -> bool: return o.rule != Objective.Rule.SHOW).size()
			for o in list:
				check(o.id in theme.objectives, "%s belongs to %s" % [o.id, theme.title])
				kinds[o.kind] = true
				level += o.difficulty
				if not o.shared:
					users[o.id] = users.get(o.id, 0) + 1
			check(kinds.size() == 5, "no subject twice, match %d" % i)
			levels[level] = true
			different[",".join(list.map(func(o: Objective) -> String: return o.id))] = true
			routes.append(ObjectiveGenerator.shortest_route(list, data.spawn, places))
		check(levels.size() == 1, "the same difficulty for all, match %d: %s" % [i, levels.keys()])
		check(different.size() == 8, "eight different sets, match %d" % i)
		check(users.values().max() <= 4, "at most four players on one individual objective, match %d: %s" % [i, users])
		check(routes.max() <= config.route_limit() + 0.01, "match %d has a route of %.0f m" % [i, routes.max()])
		gaps.append(routes.max() - routes.min())
	gaps.sort()
	print("  %s: walking differs by %.0f m (median), %.0f m (95%%), %.0f m (worst); %.1f of 5 ask for more than showing something; slowest draw %d ms" % [theme.title, gaps[gaps.size() / 2], gaps[int(gaps.size() * 0.95)], gaps[-1], rules / (gaps.size() * 8.0), slowest])
	check(gaps[int(gaps.size() * 0.95)] <= 25.0, "95%% of matches differ by at most 25 m, not %.0f" % gaps[int(gaps.size() * 0.95)])
	var titles := func() -> Array: return ObjectiveGenerator.sets(7, data.spawn, subjects, config, [a_few[0].id, marks[0].id], theme).map(func(l: Array[Objective]) -> Array: return l.map(func(o: Objective) -> String: return o.title))
	check(titles.call() == titles.call(), "every device works out the same eight sets")
	for s in subjects:
		if not s.moves:
			s.free()
	animals.free()


func test_every_theme_is_complete() -> void:
	var data: ParkData = load("res://assets/parks/evergreen/park.res")
	var there := {"duck": true, "deer": true, "butterfly": true}
	for s in data.subjects:
		there[s.kind] = true
	var catalog := {}
	for c: Dictionary in ObjectiveGenerator.catalog():
		check(not catalog.has(c.id), "%s exists once" % c.id)
		check(Objective.RULES.has(c.get("rule", "show")), "%s has a rule the game knows" % c.id)
		catalog[c.id] = c
	check(MatchTheme.all().size() == 6, "six themes for Evergreen Park")
	for t in MatchTheme.all():
		check(MapInfo.named(t.map).id == t.map, "%s belongs to a map" % t.title)
		check(t.title != "" and t.line != "" and t.direction.size() >= 3 and not t.concepts.is_empty() and not t.surroundings.is_empty(), "%s says what it is about" % t.title)
		if not t.casual:
			check(t.needs != "" and not t.ranked, "%s says why it cannot be played" % t.title)
			continue
		check(MapInfo.named(t.map).open, "the map of %s exists" % t.title)
		check(ResourceLoader.exists(t.picture) and t.alt != "", "%s has a picture and says what it shows" % t.title)
		var ids := {}
		for id: String in t.objectives:
			ids[id] = true
			check(catalog.has(id) and catalog[id].kind in t.subjects and there.has(catalog[id].kind), "%s fits %s and the park" % [id, t.title])
		check(ids.size() == t.objectives.size(), "%s names no objective twice" % t.title)
		check(t.pool().size() == ids.size(), "and all of them can be drawn")
	check(MatchTheme.playable().size() == 5 and MatchTheme.playable(true).all(func(t: MatchTheme) -> bool: return t.ranked), "five can be played, and ranked play has its own list")
	check(MatchTheme.named("nonsense") == null and MatchTheme.named("golden_hour").title == "Golden Hour", "found by name")


func test_themes_rotate() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var recent: Array[String] = []
	var times := {}
	var again := 0
	for i in 3000:
		var t := MatchTheme.pick(recent, rng)
		times[t.id] = times.get(t.id, 0) + 1
		again += 1 if t.id == (recent[0] if not recent.is_empty() else "") else 0
		recent = MatchTheme.remember(recent, t.id)
		check(recent.size() <= 3 and recent[0] == t.id, "the last three are remembered, newest first")
	check(times.size() == 5 and times.values().min() > 500, "every theme gets its turn: %s" % times)
	check(again > 10 and again < 180, "the same again is rare, but never forbidden: %d of 3000" % again)
	var three := MatchTheme.suggest(["golden_hour", "the_other_side"], 3)
	check(three.size() == 3 and three.all(func(t: MatchTheme) -> bool: return t.id not in ["golden_hour", "the_other_side"]), "what was not played lately is suggested first")
	var days := range(20700, 20710).map(func(d: int) -> String: return MatchTheme.of_day(Time.get_date_string_from_unix_time(d * 86400)).id)
	check(days.slice(0, 5) == days.slice(5) and days.slice(0, 5).all(func(id: String) -> bool: return days.count(id) == 2), "the daily challenge goes through all of them in turn: %s" % [days])


## The five objectives of a player alone come from the theme too.
func test_a_theme_alone() -> void:
	var data: ParkData = load("res://assets/parks/evergreen/park.res")
	var animals := Wildlife.new()
	var subjects := _real_subjects(data, animals)
	var places := {}
	for s in subjects:
		places.get_or_add(s.kind, []).append(s)
	for theme in MatchTheme.playable():
		var used := {}
		var routes := 0.0
		var level := 0.0
		for i in 60:
			var picks := ObjectiveGenerator.generate(i, data.spawn, subjects, MatchConfig.named(), theme)
			var kinds := {}
			for o in picks:
				kinds[o.kind] = true
				used[o.id] = true
				level += o.difficulty / 60.0
				check(o.id in theme.objectives, "%s belongs to %s" % [o.id, theme.title])
			check(picks.size() == 5 and kinds.size() == 5, "five different subjects")
			var route := ObjectiveGenerator.shortest_route(picks, data.spawn, places)
			routes += route / 60.0
			check(route <= MatchConfig.named().route_limit() + 0.01, "%s, seed %d needs a %.0f m route" % [theme.title, i, route])
		print("  %s alone: %.0f m, difficulty %.1f, %d of %d objectives used" % [theme.title, routes, level, used.size(), theme.objectives.size()])
		check(used.size() >= theme.objectives.size() - 1, "nearly everything in %s comes up" % theme.title)
	for s in subjects:
		if not s.moves:
			s.free()
	animals.free()


## The match server cannot see the park, so it gets a list of everything that can be out of reach
## for a while: where it is and from how far a photo of it is possible.
## Written anew with: tools/gd.sh 60 --headless res://tests/run_tests.tscn -- write-subjects
func test_the_server_knows_the_animals() -> void:
	const FILE := "res://data/subjects.json"
	var data: ParkData = load("res://assets/parks/evergreen/park.res")
	var animals := Wildlife.new()
	var park := EvergreenPark.new()
	park.data = data
	animals.populate(park)
	var families := {}
	for c: Dictionary in ObjectiveGenerator.catalog():
		families[c.kind] = c.family
	var table := {}
	for c in animals.critters:
		var low := Vector2(INF, INF)
		var high := -low
		for i in 3000:
			var at: Vector3 = c.pose_at(i * 0.1).at
			low = low.min(Vector2(at.x, at.z))
			high = high.max(Vector2(at.x, at.z))
		table[c.id] = [(low.x + high.x) * 0.5, (low.y + high.y) * 0.5, (high - low).length() * 0.5 + c.photo_range() + 1.0]
	for s in data.subjects:
		if families.get(s.kind) in MatchConfig.named().exhaustible:
			var p := _subject(s.kind, s.xform.origin, s.zone, s.half)
			table[s.id] = [p.position.x, p.position.z, p.photo_range() + 1.0]
			p.free()
	for id: String in table:
		table[id] = table[id].map(func(v: float) -> float: return snappedf(v, 0.1))
	if "write-subjects" in OS.get_cmdline_user_args():
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		f.store_string("{\n" + ",\n".join(table.keys().map(func(id: String) -> String: return "\t\"%s\": %s" % [id, JSON.stringify(table[id])])) + "\n}\n")
		f.close()
	var known: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	check(known.keys() == table.keys(), "the server's list names every animal, flower and bench")
	for id: String in table:
		check(known.has(id) and range(3).all(func(i: int) -> bool: return absf(known[id][i] - table[id][i]) < 0.11), "%s is where the server thinks: %s, %s" % [id, table[id], known.get(id)])
	animals.free()
	park.free()


func test_two_of_a_kind_in_one_photo() -> void:
	var o := _open("duck", Objective.Rule.PAIR)
	var one := _sighting("duck")
	var two := _sighting("duck")
	check(o.judge(one, _pose(), no_water, [one]) != "", "one duck is not enough")
	check(o.judge(one, _pose(), no_water, [one, two]) == "", "two are")
	check(o.judge(one, _pose(), no_water, [one, _sighting("deer")]) != "", "a duck and a deer are not two ducks")
	check(o.judge(one, _pose(), no_water, [one, _sighting("duck", "Something is in the way")]) != "", "the second one must be visible too")
	check(o.judge(one, _pose(), no_water, [one, _sighting("duck", "", 0.3, 90.0)]) != "", "and not at the horizon")


## What a camera at `eye` that points at a subject would be told.
func _told(rule: Objective.Rule, eye: Vector3, at: Vector3, half: Vector3, place := no_water, near_too: Array = [], flash := false) -> String:
	var s := _subject("gazebo", at, "A", half)
	add_child(s)
	var pose := _pose(eye)
	pose.xform = pose.xform.looking_at(at)
	pose.flash = flash
	var m := Framing.measure(pose, s.transform, half)
	m.merge({"subject": s, "kind": "gazebo", "id": "gazebo", "issue": ""})
	var seen := [m]
	for v: Variant in near_too: # a distance, or what is different about it
		var other := {"kind": "flower_pink", "id": "flowers_1", "issue": "", "depth": 4.0, "coverage": 0.1, "clear": 1.0}
		other.merge(v if v is Dictionary else {"depth": v}, true)
		seen.append(other)
	var said := _open("gazebo", rule).judge(m, pose, place, seen)
	remove_child(s)
	s.free()
	return said


func test_against_the_light() -> void:
	var R := Objective.Rule.BACKLIGHT
	var eye := Vector3(0, 1.6, 0)
	check(_told(R, eye, Vector3(0, 2, -10), Vector3.ONE) == "", "the sun is behind the subject")
	check(_told(R, eye, Vector3(6.5, 2, -10), Vector3.ONE) == "", "or a little beside it")
	check(_told(R, eye, Vector3(8, 2, -7), Vector3.ONE) == "Stand so that the sun is behind it", "but not far beside it")
	check(_told(R, eye, Vector3(0, 2, 10), Vector3.ONE) == "Stand so that the sun is behind it", "nor behind the camera")
	check(_told(R, eye, Vector3(0, 2, -10), Vector3.ONE, no_water, [], true) != "", "a flash takes the effect away")


func test_a_silhouette_needs_the_sky() -> void:
	var R := Objective.Rule.SILHOUETTE
	var eye := Vector3(0, 1.6, 0)
	var half := Vector3(4.6, 3.3, 4.6)
	check(_told(R, eye, Vector3(0, 4, -14), half) == "", "dark in front of the bright sky")
	check(_told(R, eye, Vector3(0, 4, 14), half) != "", "not with the sun behind the camera")
	check(_told(R, eye, Vector3(0, 4, -14), half, no_water, [], true) != "", "not with a flash")
	check(_told(R, Vector3(0, 22, 0), Vector3(0, 4, -14), half) != "", "not from above, where the ground is behind it")
	var wood := _plain(0.0)
	wood.trunks = PackedVector3Array([Vector3(1, 0, -20)])
	check(_told(R, eye, Vector3(0, 4, -14), half, wood) != "", "not in front of a tree")
	wood.trunks = PackedVector3Array([Vector3(14, 0, -20), Vector3(0, 0, -8)])
	check(_told(R, eye, Vector3(0, 4, -14), half, wood) == "", "a tree beside or in front of it does not hide the sky")


func test_low_angle_and_from_above() -> void:
	var low := Objective.Rule.LOW_ANGLE
	var above := Objective.Rule.FROM_ABOVE
	var tower := Vector3(0, 4, -14)
	var flower := Vector3(0, 0.3, -2.5)
	check(_told(low, Vector3(0, 0.9, 0), tower, Vector3(3, 4, 3)) == "", "looking up at something tall")
	check(_told(low, Vector3(0, 0.9, 0), Vector3(0, 1.2, -10), Vector3.ONE) != "", "level is not low")
	check(_told(low, Vector3(0, 1.6, 0), flower, Vector3.ONE * 0.3) != "", "a flower from standing is not low")
	check(_told(above, Vector3(0, 1.6, 0), flower, Vector3.ONE * 0.3) == "", "it is from above")
	check(_told(above, Vector3(0, 0.9, 0), Vector3(0, 0.3, -4), Vector3.ONE * 0.3) != "", "not when crouching and further away")
	check(_told(above, Vector3(0, 0.9, 0), tower, Vector3(3, 4, 3)) != "", "nor when looking up")


## The tip of a theme sends players into the flowers. Nobody can fit a whole bed into the picture there.
func test_standing_in_the_flowers() -> void:
	var finder := SubjectFinder.new(get_viewport().find_world_3d())
	var bed := _subject("flower_pink", Vector3(0, 0.32, 0), "A", Vector3(1.88, 0.32, 1.88))
	var hall := _subject("gazebo", Vector3(40, 2, 0), "A", Vector3(3, 2, 3))
	add_child(bed)
	add_child(hall)
	var all: Array[PhotoSubject] = [bed, hall]
	var from := func(at: Vector3, down: float) -> Framing.Pose: # looks along -x
		var pose := _pose(at, 1.0, 1.6)
		pose.xform.basis = Basis.from_euler(Vector3(-deg_to_rad(down), PI / 2.0, 0))
		return pose
	for r: float in [0.0, 0.5, 1.0, 1.5, 2.0]:
		for down: float in [50.0, 65.0, 80.0]:
			if r == 2.0 and down == 80.0: # that shows the ground beside the bed
				continue
			var pose: Framing.Pose = from.call(Vector3(r, 1.62, 0), down)
			pose.focus = finder.look(pose, all)[0].depth # as the autofocus does
			var seen := finder.look(pose, all)
			var where := "%.1f m from the middle, looking %d degrees down" % [r, down]
			check(seen.size() == 1 and seen[0].kind == "flower_pink", "flowers are found " + where)
			if seen.size() == 1:
				for rule: Objective.Rule in [Objective.Rule.SHOW, Objective.Rule.CLOSE_UP, Objective.Rule.FROM_ABOVE]:
					check(_open("flower_pink", rule).judge(seen[0], pose, no_water, seen) == "", "and count as rule %d, %s" % [rule, where])
				check(absf(seen[0].depth - 1.3 / sin(deg_to_rad(down))) < 0.45 and seen[0].sharp > 0.9, "the flowers in front of the lens are what has to be sharp " + where)
	check(finder.look(from.call(Vector3(0, 1.62, 0), 0.0), all).is_empty(), "looking over the bed at the horizon does not show it")
	check(finder.look(from.call(Vector3(-2.6, 1.62, 0), 70.0), all).is_empty(), "nor does the ground beside it")
	check(finder.look(from.call(Vector3(40, 1.62, 0), 45.0), all).is_empty(), "the floor of a building is not the building")
	var far := _pose(Vector3(0, 1.62, 5), 1.0, 5.0)
	far.xform = far.xform.looking_at(bed.position)
	var whole := Framing.measure(far, bed.transform, bed.half)
	check(finder.look(far, all)[0].rect == whole.rect, "from a distance the whole bed is measured, as before")
	for s: PhotoSubject in all:
		remove_child(s)
		s.free()


func test_something_close_in_front() -> void:
	var R := Objective.Rule.FOREGROUND
	var eye := Vector3(0, 1.6, 0)
	var at := Vector3(0, 2, -11)
	var with := func(trunks: Array, rocks := []) -> ParkData:
		var d := _plain(0.0)
		d.trunks = PackedVector3Array(trunks)
		d.boulders = PackedFloat32Array(rocks)
		return d
	check(_told(R, eye, at, Vector3.ONE) != "", "an empty meadow has no foreground")
	check(_told(R, eye, at, Vector3.ONE, with.call([Vector3(1.2, 0, -4)])) == "", "a tree in front frames it")
	check(_told(R, eye, at, Vector3.ONE, with.call([Vector3(6, 0, -4)])) != "", "one beside the picture does not")
	check(_told(R, eye, at, Vector3.ONE, with.call([Vector3(1.2, 0, -20)])) != "", "nor one behind the subject")
	check(_told(R, eye, at, Vector3.ONE, with.call([Vector3(1.2, 0, -9)])) != "", "nor one right beside it")
	check(_told(R, eye, at, Vector3.ONE, with.call([Vector3(1.2, 0, 4)])) != "", "nor one behind the camera")
	check(_told(R, eye, at, Vector3.ONE, with.call([], [0.5, 0.4, -5.0, 0.8])) == "", "a rock works too")
	check(_told(R, eye, at, Vector3.ONE, no_water, [4.0]) == "", "and so do flowers")
	check(_told(R, eye, at, Vector3.ONE, no_water, [10.0]) != "", "but not flowers at its feet")
	check(_told(R, eye, at, Vector3.ONE, no_water, [{"kind": "gazebo"}]) != "", "a second one of the same kind is no frame")
	check(_told(R, eye, at, Vector3.ONE, no_water, [{"kind": "butterfly", "coverage": 0.01}]) != "", "nor is something tiny")
	check(_told(R, eye, at, Vector3.ONE, no_water, [{"clear": 0.17}]) != "", "nor flowers behind a hill")
	check(_told(R, eye, at, Vector3.ONE, with.call([], [0.5, 0.0, -3.0, 0.65])) != "", "nor a rock below the edge of the picture")


## A server that says something and hangs up at once. In a browser both arrive between two frames.
func _last_words(words: Dictionary, room: String) -> NetClient:
	var listener := TCPServer.new()
	check(listener.listen(0, "127.0.0.1") == OK, "a port is free")
	var client := NetClient.new()
	client.url = "ws://127.0.0.1:%d" % listener.get_local_port()
	client.enter(room, "Ana")
	var server := WebSocketPeer.new()
	var greeted := false
	for i in 400:
		if listener.is_connection_available():
			server.accept_stream(listener.take_connection())
		server.poll()
		if server.get_available_packet_count() > 0:
			server.send_text(JSON.stringify(words))
			server.close(4000, words.why)
			greeted = true
			break
		client._process(0.0)
		OS.delay_msec(2)
	check(greeted, "the client said hello")
	for i in 20: # the client draws a slow frame meanwhile
		server.poll()
		OS.delay_msec(2)
	client.set_meta("said", "")
	client.closed.connect(func(why: String) -> void: client.set_meta("said", why))
	client._process(0.0)
	listener.stop()
	return client


func test_the_last_words_of_the_server_are_heard() -> void:
	var c := _last_words({"t": "no", "why": "old"}, "ABCD")
	check(c.get_meta("said") == "There is a newer version. Reload the page.", "an old game is told to reload: \"%s\"" % c.get_meta("said"))
	check(not c.is_trying(), "and stops knocking")
	c.free()
	c = _last_words({"t": "no", "why": "room"}, "*")
	check(c.get_meta("said") == "" and c.is_trying(), "no public match yet is no reason to give up")
	check(c._knocks == 1 and c._tries == 0, "it counts as an answer, not as a lost line: %d knocks, %d lost" % [c._knocks, c._tries])
	c.free()


## The first answer of a server that needs `far` ms, to a client whose own device stops for `stall` ms.
func _first_trip(far: int, stall: int) -> float:
	var listener := TCPServer.new()
	check(listener.listen(0, "127.0.0.1") == OK, "a port is free")
	var client := NetClient.new()
	client.url = "ws://127.0.0.1:%d" % listener.get_local_port()
	client.enter("ABCD", "Ana")
	var server := WebSocketPeer.new()
	var due := 0
	var answer := ""
	for i in 1000:
		if listener.is_connection_available():
			server.accept_stream(listener.take_connection())
		server.poll()
		while server.get_available_packet_count() > 0:
			var m: Dictionary = JSON.parse_string(server.get_packet().get_string_from_utf8())
			if m.t == "hello":
				server.send_text(JSON.stringify({"t": "welcome", "token": "x", "id": "1", "slot": 0, "kept": [], "lost": []}))
			elif m.t == "ping" and answer == "":
				answer = JSON.stringify({"t": "pong", "c": m.c, "s": 0.0})
				due = Time.get_ticks_msec() + far
				if stall > 0:
					server.send_text(answer)
					server.poll()
					OS.delay_msec(stall)
		if answer != "" and stall == 0 and Time.get_ticks_msec() >= due:
			server.send_text(answer)
			server.poll()
			due += 1000000
		client._process(0.0)
		if client.round_trip > 0.0:
			break
		OS.delay_msec(2)
	var trip := client.round_trip
	listener.stop()
	client.free()
	return trip


func test_a_device_that_stops_is_not_a_slow_line() -> void:
	var trip := _first_trip(500, 0)
	check(trip > 0.45, "a server far away is slow: %.2f s" % trip)
	trip = _first_trip(0, 700)
	check(trip > 0.0 and trip < 0.1, "a hidden tab or a slow frame is not: %.2f s" % trip)


## How long until somebody who moves like this has reached a speed, in seconds.
func _until_speed(from: Vector3, goal: Vector3, done: Callable, rate := 60) -> float:
	var v := from
	for i in rate * 3:
		if done.call(v):
			return i / float(rate)
		v = Gait.change(v, goal, 1.0 / rate)
	return INF


func test_starting_and_stopping_take_a_moment() -> void:
	var ahead := Vector3(0, 0, -1)
	var jog := _until_speed(Vector3.ZERO, ahead * Gait.JOG, func(v: Vector3) -> bool: return v.length() > Gait.JOG * 0.98)
	check(jog > 0.14 and jog < 0.32, "a jog builds up in %.2f s" % jog)
	var sprint := _until_speed(Vector3.ZERO, ahead * Gait.SPRINT, func(v: Vector3) -> bool: return v.length() > Gait.SPRINT * 0.98)
	check(sprint > 0.34 and sprint < 0.65, "a sprint in %.2f s" % sprint)
	var stop := _until_speed(ahead * Gait.JOG, Vector3.ZERO, func(v: Vector3) -> bool: return v.length() < 0.05)
	check(stop > 0.12 and stop < 0.28, "a jog ends in %.2f s" % stop)
	stop = _until_speed(ahead * Gait.SPRINT, Vector3.ZERO, func(v: Vector3) -> bool: return v.length() < 0.05)
	check(stop > 0.22 and stop < 0.42, "a sprint in %.2f s" % stop)
	var way := {}
	for rate: int in [30, 144]: # a slow device must not run a different way
		var v := Vector3.ZERO
		var at := 0.0
		for i in rate:
			v = Gait.change(v, ahead * Gait.SPRINT if i < rate / 2 else Vector3.ZERO, 1.0 / rate)
			at += v.length() / rate
		way[rate] = at
	near(way[30], way[144], "the same way at 30 and 144 frames", 0.25)


func test_turning_is_quick_and_keeps_the_pace() -> void:
	var v := Vector3(0, 0, -1) * Gait.JOG
	var slowest := INF
	var turned := INF
	for i in 60:
		v = Gait.change(v, Vector3(1, 0, 0) * Gait.JOG, 1 / 60.0)
		slowest = minf(slowest, v.length())
		if turned == INF and rad_to_deg(v.angle_to(Vector3(1, 0, 0))) < 8.0:
			turned = i / 60.0
	check(turned < 0.17, "a corner of 90 degrees takes %.2f s" % turned)
	check(slowest > Gait.JOG * 0.55, "without stopping: slowest %.1f m/s" % slowest)
	var back := _until_speed(Vector3(0, 0, -1) * Gait.JOG, Vector3(0, 0, 1) * Gait.JOG, func(w: Vector3) -> bool: return w.z > Gait.JOG * 0.9)
	check(back < 0.36, "and turning round %.2f s" % back)


func test_steps_fit_the_speed() -> void:
	var before := 0.0
	for speed: float in [1.0, Gait.WALK, Gait.JOG, Gait.SPRINT]:
		var a_second: float = speed / Gait.step_length(speed)
		check(a_second > before and a_second > 1.2 and a_second < 4.2, "%.1f m/s is %.1f steps a second" % [speed, a_second])
		before = a_second
	var S := Gait.State
	for pair: Array in [[0.0, S.IDLE], [0.2, S.IDLE], [Gait.WALK, S.WALK], [Gait.JOG, S.JOG], [Gait.SPRINT, S.SPRINT]]:
		check(Gait.pace(pair[0]) == pair[1], "%.1f m/s is %s" % [pair[0], S.keys()[pair[1]]])
	# A foot that stands on the ground stays where it is: the leg swings as far as the body travels.
	for speed: float in [1.5, Gait.WALK]:
		var reach := 2.0 * Gait.LEG * sin(Gait.swing(speed))
		near(reach, Gait.step_length(speed), "at %.1f m/s the feet do not slide" % speed, 0.05)
	check(Gait.swing(0.0) == 0.0 and Gait.swing(Gait.SPRINT) < 1.0, "nobody swings a leg standing still, or does the splits")


func test_what_is_underfoot() -> void:
	var data: ParkData = load(EvergreenPark.DIR + "park.res")
	var on := func(x: float, z: float, above := 0.0) -> String: return Surface.at(data, Vector3(x, data.height_at(x, z) + above, z))
	var found := {}
	for x in range(-95, 96):
		for z in range(-95, 96):
			if Vector2(x, z).length() < 95.0:
				var s: String = on.call(x, z)
				found[s] = found.get(s, 0) + 1
	check(found.get("grass", 0) > 8000, "most of the park is grass: %s" % [found])
	for s: String in ["dirt", "gravel", "stone", "sand", "wet"]:
		check(found.get(s, 0) > 100, "some of it is %s" % s)
	check(on.call(28.0, 55.0) == "sand", "the playground: %s" % on.call(28.0, 55.0))
	check(on.call(3.0, -3.0) == "wet", "the lake: %s" % on.call(3.0, -3.0))
	check(on.call(-60.0, -52.0) == "dirt", "a trail in the forest: %s" % on.call(-60.0, -52.0))
	for l: Dictionary in data.landmarks:
		if l.id in ["dock", "bridge"]:
			var p: Vector3 = l.xform * (Vector3(0, 0.62, -6) if l.id == "dock" else Vector3(0, 3.05, 0))
			check(Surface.at(data, p) == {"dock": "wood", "bridge": "stone"}[l.id], "on the %s: %s" % [l.id, Surface.at(data, p)])
	var clips := Array(DirAccess.get_files_at("res://assets/audio"))
	for s: String in Surface.ALL:
		for n in Surface.TAKES:
			check(clips.has("step_%s_%d.wav" % [s, n + 1]), "a sound for a step on %s, take %d" % [s, n + 1])


## Others are drawn between the positions that arrive ten times a second. On a curve the drawn way
## must stay close to the real one and must not change direction with a jerk at each of them.
func test_others_move_without_a_jerk() -> void:
	var r := RemotePlayer.new(1, "Ana", null)
	var real := func(t: float) -> Vector3: return Vector3(cos(t * 1.1), 0, sin(t * 1.1)) * 7.0
	for i in 60:
		r.heard({"time": i * 0.1, "at": real.call(i * 0.1), "yaw": 0.0, "pitch": 0.0, "flags": 0})
	var off := 0.0
	var jerk := 0.0
	var was: Array[Vector3] = []
	for i in range(0, 90): # only the newest 24 are kept
		var t := 3.9 + i / 60.0
		was.append(r.at(t).at)
		off = maxf(off, was[-1].distance_to(real.call(t)))
		if was.size() > 2:
			jerk = maxf(jerk, ((was[-1] - was[-2]) - (was[-2] - was[-3])).length() * 3600.0)
	check(off < 0.01, "at most %.1f cm from the real way" % (off * 100.0))
	check(jerk < 7.0 * 1.1 * 1.1 * 1.6, "no more force than the curve itself: %.1f m/s²" % jerk)
	r.forget()
	r.heard({"time": 1.0, "at": Vector3.ZERO, "yaw": 0.0, "pitch": 0.0, "flags": 0})
	r.heard({"time": 1.1, "at": Vector3(0.6, 0, 0), "yaw": 0.0, "pitch": 0.0, "flags": 0})
	r.heard({"time": 1.2, "at": Vector3(30.0, 0, 0), "yaw": 0.0, "pitch": 0.0, "flags": 0})
	r.heard({"time": 1.3, "at": Vector3(30.6, 0, 0), "yaw": 0.0, "pitch": 0.0, "flags": 0})
	check(r.at(1.05).at.x > 0.0 and r.at(1.05).at.x < 0.6, "somebody who is put elsewhere does not swing back first")
	r.free()


func test_ways_through_the_park() -> void:
	var data: ParkData = load(EvergreenPark.DIR + "park.res")
	var nav := BotNavigation.new(data)
	var spawn := Vector2(data.spawn.x, data.spawn.z)
	var S := EvergreenLayout.LANDMARKS
	for id: String in S:
		if id == "bridge":
			continue
		var there: Vector2 = S[id].at
		var way := nav.path(spawn, there)
		check(way.size() > 1 and way[-1].distance_to(there) < 7.0, "a way to the %s" % id)
		var blocked := 0
		for p in way:
			for t in data.trunks:
				if Vector2(t.x, t.z).distance_to(p) < 0.6:
					blocked += 1
		check(blocked == 0, "that leads through no tree")
	var over := nav.path(Vector2(2, -46), Vector2(34, -30))
	check(nav.length(over) < 50.0 and not Array(over).any(func(p: Vector2) -> bool: return nav.wet(p)), "over the bridge, with dry feet: %.0f m" % nav.length(over))
	var pond := Vector2(3, -3)
	check(nav.wet(nav.nearest(pond)) and not nav.wet(spawn), "it knows what is water")
	var wet_steps := 0
	var straightened := 0
	for i in 24: # between two dry places around the lake, never through it to save a corner
		var a := nav.nearest(pond + Vector2(44, 0).rotated(TAU * i / 24.0))
		var b := nav.nearest(pond + Vector2(44, 0).rotated(TAU * (i + 3) / 24.0))
		var way := nav.path(a, b)
		if nav.wet(a) or nav.wet(b) or way.size() < 2 or Array(way).any(func(p: Vector2) -> bool: return nav.wet(p)):
			continue
		straightened += 1
		for k in range(1, way.size()):
			for n in 20:
				wet_steps += 1 if nav.wet(way[k - 1].lerp(way[k], n / 20.0)) else 0
	check(straightened > 6 and wet_steps == 0, "%d ways between dry corners, %d steps in the water" % [straightened, wet_steps])
	var round_lake := nav.path(Vector2(-26, 30), Vector2(33, 30))
	check(nav.length(round_lake) < 90.0, "along the shore: %.0f m" % nav.length(round_lake))
	check(nav.path(spawn, Vector2(3, -3)).size() > 1, "into the lake, if it has to be")
	check(nav.nearest(Vector2(400, 0)).length() < 101.0, "nobody plans a way out of the park")
	var from := Time.get_ticks_usec()
	for i in 20:
		nav.path(Vector2(70, 50), Vector2(-60, -50))
	check(Time.get_ticks_usec() - from < 20 * 12000, "the longest way takes %.1f ms to find" % ((Time.get_ticks_usec() - from) / 20000.0))


## Moves somebody for a while and returns how they are drawn at the end.
func _drawn(r: RemotePlayer, going: Vector3, seconds: float, flags := 0, yaw := 0.0) -> Dictionary:
	for i in int(seconds * 60):
		r.animate({"at": Vector3.ZERO, "yaw": yaw, "pitch": 0.0, "flags": flags, "speed": Vector2(going.x, going.z).length(), "going": going}, 1 / 60.0)
	return r.body


func test_others_have_a_body() -> void:
	var r := RemotePlayer.new(1, "Ana", null)
	var ahead := Vector3(0, 0, -1)
	for speed: float in [Gait.WALK, Gait.JOG, Gait.SPRINT]:
		_drawn(r, ahead * speed, 1.0)
		var from: float = r.steps
		_drawn(r, ahead * speed, 2.0)
		near(r.steps - from, 2.0 * speed / Gait.step_length(speed), "as many steps as somebody really takes at %.1f m/s" % speed, 0.02)
		near(r.body.swing, Gait.swing(speed), "and as long ones", 0.01)
	check(_drawn(r, ahead * Gait.JOG, 0.5).way.y > 0.99, "legs swing forwards")
	check(_drawn(r, -ahead * Gait.JOG, 0.5).way.y < -0.99, "backwards when somebody walks backwards")
	check(_drawn(r, Vector3.RIGHT * Gait.JOG, 0.5).way.x > 0.99, "and sideways")
	check(_drawn(r, Vector3.ZERO, 1.0).swing < 0.01, "standing still, they rest")
	var breath := {}
	for i in 90:
		breath[snappedf(_drawn(r, Vector3.ZERO, 0.05).breath, 0.05)] = true
	check(breath.size() > 10, "but breathe")
	check(_drawn(r, ahead * Gait.JOG, 0.3, RemotePlayer.AIR).air > 0.9, "a jump is seen")
	check(_drawn(r, ahead * Gait.JOG, 0.06).low > 0.2, "and the landing")
	check(_drawn(r, ahead * Gait.JOG, 0.6).low < 0.05, "for a moment")
	check(_drawn(r, ahead * 9.0, 0.3, RemotePlayer.LOW | RemotePlayer.SLIDE).slide > 0.9, "a slide is not a crouch")
	_drawn(r, Vector3.ZERO, 1.0)
	_drawn(r, Vector3.ZERO, 0.6, 0, 0.5)
	check(absf(r.rotation.y) < 0.1 and r.body.twist > 0.4, "looking aside turns the head: body %.2f, head %.2f" % [r.rotation.y, r.body.twist])
	_drawn(r, Vector3.ZERO, 1.0, 0, 1.6)
	check(absf(r.rotation.y + r.body.twist - 1.6) < 0.01 and r.body.twist < 0.7, "further round the body follows: %.2f" % r.body.twist)
	_drawn(r, Vector3.ZERO, 1.0, RemotePlayer.RAISED, 1.6)
	check(absf(r.body.twist) < 0.05, "and with the camera at the eye it faces the subject")
	r.free()


func test_the_code_that_owns_the_entries() -> void:
	Settings.use_scratch()
	check(Settings.entry_code == "", "a player who enters nothing has no code")
	var code: String = Settings.code_for_entries()
	check(RegEx.create_from_string("^[0-9a-f]{32}$").search(code) != null, "a random code: %d characters" % code.length())
	check(Settings.code_for_entries() == code, "the same one every time")
	Settings.entry_code = ""
	Settings._load()
	check(Settings.entry_code == code, "and after a restart")
	Settings.forget_entries()
	check(Settings.entry_code == "" and Settings.code_for_entries() != code, "after deleting, new entries have nothing to do with the old ones")
	Settings.use_scratch()
	check(Settings.entry_code == "", "tests start without")


## The same cases as in web/match/rating.test.mjs: game and server have to mean the same rank.
func test_ranks_have_the_names_of_the_server() -> void:
	check(Rank.of(0) == {"tier": "bronze", "division": "III", "rr": 0, "next": "Bronze II"}, "0 is %s" % Rank.of(0))
	check(Rank.of(778) == {"tier": "gold", "division": "II", "rr": 78, "next": "Gold I"}, "778 is %s" % Rank.of(778))
	check(Rank.of(1799) == {"tier": "elite", "division": "I", "rr": 99, "next": "Apex"}, "1799 is %s" % Rank.of(1799))
	check(Rank.of(2145) == {"tier": "apex", "division": "", "rr": 345, "next": ""}, "2145 is %s" % Rank.of(2145))
	check(Rank.title(778) == "Gold II" and Rank.title(1900) == "Apex" and Rank.title(-1) == "Unranked", "names: %s, %s, %s" % [Rank.title(778), Rank.title(1900), Rank.title(-1)])
	var tiers: Array = Rank.file().tiers
	check(tiers.size() == 7 and tiers.all(func(t: String) -> bool: return Rank.COLORS.has(t) and MatchConfig.named(t).id == t and MatchConfig.named(t).ranked), "every tier has a colour and a timing")


func test_the_code_for_ranked_play() -> void:
	Settings.use_scratch()
	check(Settings.rank_code == "", "a player who never looks for a ranked match has no code")
	var code: String = Settings.code_for_rank()
	check(RegEx.create_from_string("^[0-9a-f]{32}$").search(code) != null and Settings.code_for_rank() == code, "a random code, the same every time")
	check(Settings.code_for_entries() != code, "another one than for judged photos, so nobody can match the two")
	Settings.rank_code = ""
	Settings._load()
	check(Settings.rank_code == code, "it is still there after a restart")
	Settings.forget_rank()
	check(Settings.rank_code == "" and Settings.entry_code != "", "deleting it leaves the other one alone")
	Settings.use_scratch()
	check(Settings.rank_code == "", "tests start without")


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


# --- editing --------------------------------------------------------------------------------

func _five(missing: Array = []) -> EditSession:
	var out: Array[Photo] = []
	for i in 5:
		out.append(null if i in missing else Photo.new())
	return EditSession.new(out)


func test_editing_goes_on_when_a_photo_is_lost() -> void:
	var s := _five()
	s.edits[0].adjust("exposure", 0.5)
	s.edits[3].adjust("contrast", 20)
	s.confirmed[3] = true
	s.selected = 3
	var left := s.photos.duplicate()
	left[1] = null
	var next := EditSession.carry_on(left, s)
	check(next.photos[1] == null and next.edits[0].value("exposure") == 0.5 and next.edits[3].value("contrast") == 20.0, "all other edits are kept")
	check(next.confirmed[3] and next.selected == 3, "and the player stays where they were")


func test_edit_values_are_cleaned() -> void:
	var e := PhotoEdit.new()
	check(e.untouched(), "a new edit is untouched")
	for id: String in PhotoEdit.ADJUSTMENTS:
		var a: Dictionary = PhotoEdit.ADJUSTMENTS[id]
		e.adjust(id, 1e9)
		near(e.value(id), a.max, id + " stops at its top")
		e.adjust(id, -1e9)
		near(e.value(id), a.min, id + " stops at its bottom")
		e.adjust(id, NAN)
		near(e.value(id), 0.0, id + " survives a broken number")
		e.adjust(id, a.fine * 3.0)
		near(e.value(id), a.fine * 3.0, id + " keeps fine steps")
		e.adjust(id, 0.0)
	check(e.untouched(), "back to zero is untouched again")
	var messy := PhotoEdit.clean_look({"exposure": "loud", "contrast": INF, "grain": -4, "shadows": 300, "made_up": 1, "tint": 7})
	check(messy == {"shadows": 100.0, "tint": 7.0}, "only valid values survive: %s" % messy)
	check(PhotoEdit.show_value("exposure", 0.3) == "+0.3" and PhotoEdit.show_value("tint", -20.0) == "−20" and PhotoEdit.show_value("grain", 0.0) == "0", "numbers read as on the target picture")


## Whatever is asked for, the finished crop never shows an empty corner.
func test_crop_and_rotation_stay_inside_the_photo() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst := 0.0
	for i in 4000:
		var e := PhotoEdit.new()
		e.set_aspect(PhotoEdit.ASPECTS[rng.randi() % 5][1])
		e.set_crop(Rect2(rng.randf_range(-0.5, 1.0), rng.randf_range(-0.5, 1.0), rng.randf_range(-0.2, 1.4), rng.randf_range(-0.2, 1.4)))
		e.set_angle(rng.randf_range(-60.0, 60.0))
		var f := e.frame()
		check(f.size.x > 0.05 and f.size.y > 0.05, "crop %d is too small: %s" % [i, f])
		if e.aspect > 0.0 and e.crop_size() < 1.0 and i % 7 == 0:
			e.set_crop_size(1.0)
			f = e.frame()
		var a := deg_to_rad(e.angle)
		for c: Vector2 in [f.position, f.end, Vector2(f.end.x, f.position.y), Vector2(f.position.x, f.end.y)]:
			var p := (c - Vector2(0.5, 0.5)) * Vector2(PhotoEdit.SOURCE_ASPECT, 1.0)
			var src := Vector2(cos(a) * p.x + sin(a) * p.y, cos(a) * p.y - sin(a) * p.x) / Vector2(PhotoEdit.SOURCE_ASPECT, 1.0)
			worst = maxf(worst, maxf(absf(src.x), absf(src.y)) - 0.5)
	check(worst < 0.0005, "a corner reaches %.4f outside the photo" % worst)
	var e := PhotoEdit.new()
	for shape: Array in PhotoEdit.ASPECTS:
		if shape[1] > 0.0:
			e.set_aspect(shape[1])
			near(e.shape(), shape[1], "crop shape " + shape[0], 0.002)
			e.set_crop_size(0.6)
			near(e.crop_size(), 0.6, "crop size with " + shape[0], 0.002)
			near(e.shape(), shape[1], "still %s when smaller" % shape[0], 0.002)
	e = PhotoEdit.new()
	e.set_crop(Rect2(0.2, 0.2, 0.7, 0.7))
	var before := e.frame()
	e.set_angle(30.0)
	e.set_angle(0.0)
	check(e.frame().is_equal_approx(before), "rotating back returns the player's own crop")


func test_undo_redo() -> void:
	var s := _five()
	check(not s.can_undo() and s.undo() == "", "nothing to undo at first")
	for v in range(1, 30): # one drag
		s.adjust("contrast", v)
	s.seal()
	s.adjust("exposure", 0.5)
	s.select(3)
	s.adjust("exposure", 1.0)
	s.shape("Rotation", func(e: PhotoEdit) -> void: e.set_angle(10.0))
	check(s.undo() == "Rotation" and s.edits[3].angle == 0.0 and s.edits[3].value("exposure") == 1.0, "undo takes back only the rotation")
	check(s.undo() == "Exposure" and s.selected == 3, "undo on photo 4")
	check(s.undo() == "Exposure" and s.selected == 0, "undo returns to photo 1")
	check(s.undo() == "Contrast" and s.edits[0].untouched(), "a whole drag is one step")
	check(not s.can_undo(), "everything is undone")
	for name in ["Contrast", "Exposure", "Exposure", "Rotation"]:
		check(s.redo() == name, "redo " + name)
	check(not s.can_redo() and s.edits[0].value("contrast") == 29.0 and s.edits[3].angle == 10.0, "redo brings everything back")
	s.undo()
	s.adjust("grain", 5)
	check(not s.can_redo(), "a new change ends redo")
	for i in 500:
		s.seal()
		s.adjust("tint", 1 + i % 2)
	var n := 0
	while s.undo() != "":
		n += 1
	check(n == EditSession.HISTORY, "history is capped at %d, was %d" % [EditSession.HISTORY, n])


func test_copy_paste_and_presets() -> void:
	var s := _five([1])
	check(not s.paste(), "nothing to paste yet")
	s.adjust("saturation", 20)
	s.shape("Crop", func(e: PhotoEdit) -> void: e.set_crop(Rect2(0, 0, 0.5, 0.5)))
	s.copy()
	s.adjust("saturation", 60)
	s.select(2)
	s.shape("Crop", func(e: PhotoEdit) -> void: e.set_angle(5.0))
	s.paste()
	check(s.edits[2].value("saturation") == 20.0 and s.edits[2].angle == 5.0 and s.edits[2].crop.size == Vector2.ONE, "paste brings sliders, and leaves crop alone")
	check(s.not_opened() == 2, "photos 4 and 5 were not opened (%d)" % s.not_opened())
	s.apply_look(Presets.defaults()[1].look, "Cool Tone", true)
	check(s.every_photo().all(func(i: int) -> bool: return s.edits[i].same_look(Presets.DEFAULTS[1].look)), "a preset reaches every photo")
	check(s.edits[1].untouched() and s.not_opened() == 0, "the missed one stays empty, and nothing counts as forgotten")
	s.undo()
	check(s.edits[2].value("saturation") == 20.0 and s.edits[4].untouched() and s.edits[0].value("saturation") == 60.0, "one undo takes it off all of them")
	s.select(1)
	check(not s.can_edit() and not s.adjust("tint", 5) and not s.copy() and not s.reset(), "a missed photo cannot be edited")


func test_submitting_locks_everything() -> void:
	var s := _five([4])
	s.adjust("exposure", 0.4)
	for i in 3:
		check(s.confirm(), "confirm %d moves on" % i)
	check(s.selected == 3 and not s.confirm(), "the missed photo is skipped, and the last confirm says so")
	s.submit(7.5)
	check(s.locked and s.time_left == 7.5, "locked with the time that was left")
	check(s.photos[0].edit.value("exposure") == 0.4, "the photo carries its edit")
	check(not s.adjust("exposure", 1.0) and s.undo() == "" and not s.paste() and not s.reset() and not s.apply_look({"tint": 5}, "x", true), "nothing changes after submitting")
	s.submit(1.0)
	check(s.time_left == 7.5, "submitting twice changes nothing")
	var none := _five([0, 1, 2, 3, 4])
	check(not none.can_edit() and not none.confirm() and none.not_opened() == 0, "a round without photos still works")
	none.submit(0.0)
	check(none.locked, "and can be submitted")


func test_presets_survive_bad_files() -> void:
	for bad: Variant in [null, 5, "x", [], [1, 2], [{}, {"name": 5, "look": "no"}], [{"name": "   "}]]:
		check(Presets.clean(bad) == Presets.defaults(), "falls back for %s" % [bad])
	var p := Presets.clean([{"name": "  My\nvery long preset name ", "look": {"exposure": 99}}, {}, {}, {"name": "Fourth"}])
	check(p.size() == 3 and p[0].name.length() <= Presets.NAME_LENGTH and "\n" not in p[0].name and p[0].look == {"exposure": 2.0}, "cleaned: %s" % p[0])
	for d: Dictionary in Presets.DEFAULTS:
		check(d.name.length() <= Presets.NAME_LENGTH, d.name + " fits its own limit")


func test_keys() -> void:
	for group: String in Settings.KEYS:
		var seen := {}
		for k: Array in Settings.KEYS[group]:
			for code: int in k[2]:
				check(not seen.has(code), "%s: %s and %s share %s" % [group, k[0], seen.get(code), Settings.key_name(code)])
				seen[code] = k[0]
	check(Settings.key_name(KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_Z) == "Ctrl+Shift+Z", "names read normally")
	check(Settings.rebind("edit_copy", KEY_MASK_CTRL | KEY_V) == "Paste settings", "taking a used key says whose it was")
	check(Settings.keys_of("edit_paste") == [KEY_MASK_CTRL | KEY_C], "and swaps the two")
	check(Settings.rebind("jump", KEY_J) == "", "a free key swaps nothing")
	check(InputMap.action_get_events("jump").size() == 1 and InputMap.action_get_events("jump")[0].physical_keycode == KEY_J, "the game listens to the new key")
	Settings.presets[2].name = "Mine"
	Settings.save()
	Settings._custom.clear()
	Settings.presets = Presets.defaults()
	Settings._load()
	Settings._bind()
	check(Settings.key_label("jump") == "J" and Settings.key_label("edit_copy") == "Ctrl+V" and Settings.presets[2].name == "Mine", "keys and presets are remembered")
	Settings.reset_keys()
	check(Settings.key_label("jump") == "Space" and Settings.key_label("edit_copy") == "Ctrl+C", "back to the original keys")
	Settings.use_scratch()


func test_pressure_bands() -> void:
	for pair: Array in [[120.0, 0], [30.01, 0], [30.0, 1], [10.01, 1], [10.0, 2], [5.01, 2], [5.0, 3], [0.0, 3]]:
		check(MatchConfig.named().tension(pair[0]) == pair[1], "%.2f s is band %d" % pair)


func test_match_modes() -> void:
	var want := {"casual": [90, 120], "bronze": [90, 120], "silver": [80, 110], "gold": [70, 100], "platinum": [60, 90], "diamond": [50, 80], "elite": [40, 70], "apex": [40, 70]}
	check(MatchConfig.ids() == want.keys(), "every mode is configured")
	for id: String in want:
		var c := MatchConfig.named(id)
		check(c.photo_seconds == want[id][0] and c.edit_seconds == want[id][1], "%s lasts %s" % [id, want[id]])
		check(c.open == (id == "casual") and c.ranked == (id != "casual"), "only casual can be chosen")
		check(c.builds_at() > 10.0 and c.builds_at() <= 30.0 and c.tension(c.edit_seconds) == 0, "%s builds up before the last ten seconds" % id)
	check(MatchConfig.named("nonsense").id == "casual", "an unknown mode falls back to casual")
	check(MatchConfig.clock_text(90.0) == "1:30" and MatchConfig.clock_text(9.2) == "0:10" and MatchConfig.clock_text(0.0) == "0:00", "clock text")
	check(MatchConfig.notices(90.0) == [60, 30] and MatchConfig.notices(50.0) == [30] and MatchConfig.notices(40.0).is_empty(), "notices fit the length")


## Slow, uneven frames, for every mode: each phase once, in order, ending on the second.
func test_phases_never_skip_or_repeat() -> void:
	var P := MatchDirector.Phase
	var rng := RandomNumberGenerator.new()
	for id: String in MatchConfig.ids():
		for worst: float in [0.02, 1.5, 70.0]:
			var d := MatchDirector.new()
			var seen := []
			var real := 0.0
			var ended := []
			d.phase_changed.connect(func(p: MatchDirector.Phase) -> void:
				seen.append(p)
				ended.append(d.ends_at))
			d.start_round(MatchConfig.named(id))
			while d.phase != P.REVIEW and real < 900.0:
				var step := rng.randf_range(0.001, worst)
				real += step
				d._process(step)
			check(seen == [P.COUNTDOWN, P.PHOTOGRAPHY, P.EDITING, P.SUBMITTED, P.REVIEW], "%s, frames up to %.2f s: %s" % [id, worst, seen])
			near(ended[2], 3.0 + d.config.photo_seconds + d.config.edit_seconds, "%s ends on time" % id, 0.001)
			d.free()


## Two devices with different frame rates and one server clock always agree.
func test_followed_clock() -> void:
	var server := [100.0]
	var pair: Array[MatchDirector] = [MatchDirector.new(), MatchDirector.new()]
	for d in pair:
		d.follow = func() -> float: return server[0]
		d.now = server[0]
	pair[0].start_round(MatchConfig.named("elite"), 102.0)
	server[0] = 104.0 # the second device hears about it later
	pair[1].start_round(MatchConfig.named("elite"), 102.0)
	var rng := RandomNumberGenerator.new()
	for i in 4000:
		server[0] += rng.randf_range(0.0, 0.05)
		pair[0]._process(0.016)
		pair[1]._process(0.25)
		check(pair[0].phase == pair[1].phase and pair[0].ends_at == pair[1].ends_at, "same phase at %.1f" % server[0])
	server[0] -= 5.0
	var was := pair[0].now
	pair[0]._process(0.016)
	check(pair[0].now == was, "a corrected clock never runs backwards")
	for d in pair:
		d.free()


## Every knob of the difficulty does what it says, and gives everyone the same match.
func test_difficulty() -> void:
	var data: ParkData = load("res://assets/parks/evergreen/park.res")
	var subjects: Array[PhotoSubject] = []
	for s in data.subjects:
		subjects.append(_subject(s.kind, s.xform.origin, s.zone, s.half))
	for a in [["duck", Vector3(4, 0, 14), "Lakeside"], ["deer", Vector3(-56, 3, -40), "Old Forest"], ["butterfly", Vector3(55, 1, -3), "Flower Gardens"]]:
		subjects.append(_subject(a[0], a[1], a[2]))
	var facts := func(c: MatchConfig) -> Dictionary:
		var out := {"route": 0.0, "living": 0, "level": 0, "worst": 0.0}
		var places := {}
		for s in subjects:
			places.get_or_add(s.kind, []).append(s)
		for i in 40:
			var picks := ObjectiveGenerator.generate(i, data.spawn, subjects, c)
			var again := ObjectiveGenerator.generate(i, data.spawn, subjects, c)
			check(picks.map(func(o: Objective) -> String: return o.title) == again.map(func(o: Objective) -> String: return o.title), "same objectives for everyone")
			var route := ObjectiveGenerator.shortest_route(picks, data.spawn, places)
			out.route += route / 40.0
			out.worst = maxf(out.worst, route)
			for o in picks:
				out.living += 1 if o.kind in ["duck", "deer", "butterfly"] else 0
				out.level += o.difficulty
		return out
	var easy: Dictionary = facts.call(MatchConfig.named("casual"))
	var hard: Dictionary = facts.call(MatchConfig.named("casual", "demanding"))
	var elite: Dictionary = facts.call(MatchConfig.named("elite"))
	print("  casual %s\n  demanding %s\n  elite %s" % [easy, hard, elite])
	check(hard.route > easy.route and hard.living > easy.living and hard.level > easy.level, "demanding is further, livelier and more complex")
	check(elite.worst <= MatchConfig.named("elite").route_limit() + 0.01, "a short match never gets a route nobody can run")
	var w := Wildlife.new()
	var pace := func(at: float) -> float: return (w.moment(3, at + 0.1) - w.moment(3, at)) / 0.1
	w.use(MatchConfig.named("casual"))
	check(is_equal_approx(w.moment(3, 12.5), 12.5), "standard animals move as before")
	w.use(MatchConfig.named("casual", "demanding"))
	var least := INF
	var most := 0.0
	for i in 300:
		least = minf(least, pace.call(i * 0.1))
		most = maxf(most, pace.call(i * 0.1))
	check(least > 0.0 and most > 1.4 and most > least * 2.0, "less predictable, never backwards: %.2f to %.2f" % [least, most])
	w.free()
	var o := Objective.new()
	o.kind = "duck"
	o.min_size = 0.3
	var duck := _subject("duck", Vector3.ZERO, "lake", Vector3.ONE * 0.3)
	var seen := {"kind": "duck", "issue": "", "subject": duck, "depth": 3.0, "span": 0.2}
	check(o.judge(seen, null, no_water) != "", "a small subject is not enough when size is required")
	seen.span = 0.4
	check(o.judge(seen, null, no_water) == "", "a bigger one is")
	duck.free()
	for s in subjects:
		s.free()
