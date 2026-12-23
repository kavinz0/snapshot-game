extends Node
## Headless unit tests: tools/gd.sh 60 --headless res://tests/run_tests.tscn

var _failed := 0
var _checks := 0


func _ready() -> void:
	Settings.use_scratch()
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
	check(d.phase == MatchDirector.Phase.EDITING, "editing starts by itself")
	near(d.left(), RoundRules.EDIT_SECONDS - (1.0 - (fast - 29.0)), "time lost to a slow frame comes off the next phase", 0.01)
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


# --- editing --------------------------------------------------------------------------------

func _five(missing: Array = []) -> EditSession:
	var out: Array[Photo] = []
	for i in 5:
		out.append(null if i in missing else Photo.new())
	return EditSession.new(out)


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
	for pair: Array in [[30.0, 0], [20.01, 0], [20.0, 1], [10.01, 1], [10.0, 2], [5.01, 2], [5.0, 3], [0.0, 3]]:
		check(RoundRules.pressure(pair[0]) == pair[1], "%.2f s is band %d" % pair)
