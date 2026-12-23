extends Node
## Is the scoring fair, repeatable and hard to cheat? Runs on 27 real photographs from the park.
## Headless:  tools/gd.sh 58 --headless res://tests/score_test.tscn -- rules   (or: attack 0 2)

const MODEST := [
	{"exposure": 0.4, "shadows": 35, "highlights": -20, "contrast": 12}, {"exposure": 0.8, "contrast": -20, "highlights": 35, "saturation": -15},
	{"exposure": 0.6, "saturation": 30}, {"exposure": -0.3, "contrast": -10, "highlights": 40, "temperature": -20}, {"shadows": 30, "temperature": 15, "saturation": 15},
]

var _failed := 0
var _all := SamplePhotos.load_all()


func check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failed += 1


func _ready() -> void:
	Settings.use_scratch()
	var args := OS.get_cmdline_user_args()
	if args[0] == "rules":
		_repeatable()
		_geometry()
		_adds_up()
		_objectives()
		_ordinary_mistakes()
		_round()
		_reasons()
	else:
		_attack(int(args[1]), int(args[2]))
	print("[score] %d failed" % _failed)
	get_tree().quit(1 if _failed else 0)


func _look(l: Dictionary) -> PhotoEdit:
	var e := PhotoEdit.new()
	e.set_look(l)
	return e


func _good() -> Array[Dictionary]: # finished an objective
	return _all.filter(func(s: Dictionary) -> bool: return s.objective.photo != null)


func _sum(s: PhotoScore) -> int:
	var n := 0
	for id: String in s.points:
		n += s.points[id]
	return n


func _repeatable() -> void:
	var same := true
	for s in _all.slice(0, 8):
		var e := _look({"exposure": 0.3, "contrast": 20, "temperature": 12, "vignette": 20})
		e.set_angle(3.5)
		e.set_crop(Rect2(0.1, 0.05, 0.8, 0.8))
		var a := SamplePhotos.score(s, e)
		var b := SamplePhotos.score(s, e.copy())
		same = same and a.exact == b.exact and str(a.lines) == str(b.lines)
	check(same, "the same photo and edit always score the same, to the last digit")
	var photos: Array[Photo] = []
	var goals: Array[Objective] = []
	for s in _good().slice(0, 5):
		photos.append(s.photo)
		goals.append(s.objective)
	var whole := RoundScore.of(photos, goals, 4.0)
	var slow := RoundScore.new(photos, goals, 4.0)
	var steps := 0
	while not slow.step(3):
		steps += 1
	check(slow.exact == whole.exact and steps > 30, "counting in %d small steps gives the same result as all at once" % steps)


func _geometry() -> void: # PhotoEdit.finished() has to undo exactly what the shader does
	var worst := 0.0
	for turn: float in [-30.0, 0.0, 12.5]:
		var e := PhotoEdit.new()
		e.set_crop(Rect2(0.2, 0.1, 0.6, 0.6))
		e.set_angle(turn)
		var f := e.frame()
		for uv: Vector2 in [Vector2(0, 0), Vector2(0.5, 0.5), Vector2(0.9, 0.2), Vector2(0.3, 1.0)]:
			var p := (f.position + uv * f.size - Vector2(0.5, 0.5)) * Vector2(PhotoEdit.SOURCE_ASPECT, 1.0)
			var s := sin(deg_to_rad(turn))
			var k := cos(deg_to_rad(turn))
			var src := Vector2(k * p.x + s * p.y, k * p.y - s * p.x) / Vector2(PhotoEdit.SOURCE_ASPECT, 1.0) + Vector2(0.5, 0.5)
			worst = maxf(worst, e.finished(src).distance_to(uv))
	check(worst < 0.0001, "the subject is found in the finished picture after crop and rotation")


func _adds_up() -> void:
	var most := 0
	for c: Array in PhotoScore.CATEGORIES:
		most += c[2]
		var of := 0
		for l in SamplePhotos.score(_all[0]).lines:
			of += l.of if l.category == c[0] else 0
		check(of == c[2], "%s lines add up to %d" % [c[1], c[2]])
	check(most == 100 and RoundScore.MOST == 5 * most + RoundRules.TIME_BONUS, "a photo is out of 100, a round out of 510")
	var fine := true
	for s in _all:
		for l: Dictionary in [{}] + MODEST:
			var r := SamplePhotos.score(s, _look(l))
			fine = fine and _sum(r) == r.before_half and r.total >= 0 and r.total <= 100 and r.lines.all(func(x: Dictionary) -> bool: return x.got >= 0.0 and x.got <= x.of)
			fine = fine and r.total == (r.before_half if r.shown else roundi(r.before_half * 0.5))
	check(fine, "the parts shown always add up to the total, never below 0 or above the maximum")


func _objectives() -> void:
	var bridge: Dictionary = _good().filter(func(s: Dictionary) -> bool: return s.objective.kind == "bridge")[0]
	var with := SamplePhotos.score(bridge)
	var o := Objective.new()
	o.kind = "duck"
	o.title = "Photograph a duck"
	var wrong := RoundScore.of([bridge.photo] as Array[Photo], [o] as Array[Objective]).scores[0]
	check(with.points.objective == 10 and wrong.points.objective == 0 and wrong.total * 2 <= with.total, "a perfect bridge is no duck: %d against %d" % [wrong.total, with.total])
	var kept := true
	var lost := true
	for s in _good():
		var f := PhotoScore.Frame.place(s.photo.subject, PhotoEdit.new())
		var e := PhotoEdit.new()
		e.aspect = 0.0
		var away := Vector2(0.0 if f.get_center().x > 0.5 else 0.75, 0.0 if f.get_center().y > 0.5 else 0.75)
		e.set_crop(Rect2(away, Vector2(0.25, 0.25)))
		if PhotoScore.Frame.inside(PhotoScore.Frame.place(s.photo.subject, e)) < 0.3:
			var r := SamplePhotos.score(s, e)
			lost = lost and r.points.objective == 0 and not r.shown and r.total < 40
		e = PhotoEdit.new()
		e.set_crop_size(0.85)
		kept = kept and SamplePhotos.score(s, e).shown
	check(lost, "cropping the subject away loses the objective")
	check(kept, "an ordinary crop keeps it")
	var mirror := bridge.objective as Objective
	mirror.rule = Objective.Rule.REFLECTION
	bridge.photo.mirror = Vector2(0.5, 0.9)
	var e := PhotoEdit.new()
	e.aspect = 0.0
	var before := SamplePhotos.score(bridge)
	e.set_crop(Rect2(0, 0, 1, 0.7))
	var after := SamplePhotos.score(bridge, e)
	check(before.shown and not after.shown and "reflection" in after.reason("objective"), "a reflection that is cropped away no longer counts")
	mirror.rule = Objective.Rule.SHOW


func _ordinary_mistakes() -> void: # judged against the best photo of the same kind of scene
	var plain := {}
	for s in _all:
		plain[s.id] = SamplePhotos.score(s)
	var ids := func(tag: String) -> PhotoScore:
		for id: String in plain:
			if tag in id:
				return plain[id]
		return null
	var good: Array = _good().map(func(s: Dictionary) -> int: return plain[s.id].before_half)
	check(good.min() >= 72 and good.max() <= 96, "photos that met an objective, without any edit, get %d to %d: high, with room left" % [good.min(), good.max()])
	check(ids.call("sky").total < 35 and ids.call("ground").total < 30, "empty sky %d, empty ground %d" % [ids.call("sky").total, ids.call("ground").total])
	check(ids.call("blurred").points.technical <= 9, "out of focus: %d of 15 for technique" % ids.call("blurred").points.technical)
	check(ids.call("far").points.composition < ids.call("third").points.composition - 3, "a tiny subject loses points for composition")
	check(ids.call("cut").points.composition < ids.call("third").points.composition - 3, "so does one that is cut off")
	var s: Dictionary = _good()[2]
	var level := SamplePhotos.score(s)
	var tilt := PhotoEdit.new()
	tilt.set_angle(20.0)
	check(SamplePhotos.score(s, tilt).total < level.total, "a tilted horizon costs points")
	var tight := PhotoEdit.new()
	tight.set_crop_size(0.25)
	check(SamplePhotos.score(s, tight).points.technical < level.points.technical - 1, "a crop to a sixteenth of the photo costs quality")


func _round() -> void:
	var photos: Array[Photo] = []
	var goals: Array[Objective] = []
	for s in _good().slice(0, 5):
		s.photo.edit = PhotoEdit.new()
		photos.append(s.photo)
		goals.append(s.objective)
	var full := RoundScore.of(photos, goals, 0.0)
	var early := RoundScore.of(photos, goals, 30.0)
	check(early.total == full.total + 10 and RoundScore.of(photos, goals, 5.0).bonus == 5, "10 s left or more adds 10, 5 s adds 5, zero adds nothing")
	var nothing := RoundScore.of([null, null, null, null, null] as Array[Photo], goals, 30.0)
	check(nothing.total == 0 and nothing.best == -1, "an empty round sent in at once earns 0")
	var two := RoundScore.of([photos[0], null, null, photos[1], null] as Array[Photo], [goals[0], goals[1], goals[2], goals[1], goals[4]] as Array[Objective], 30.0)
	check(two.bonus == 4 and two.scores[1] == null and two.photo_points == two.scores[0].total + two.scores[3].total, "missing photos count 0, and the bonus follows the objectives met")
	# Standing still and photographing the same thing five times must lose to playing the game.
	var gazebo: Dictionary = _good().filter(func(s: Dictionary) -> bool: return s.objective.kind == "gazebo")[0]
	var lazy: Array[Photo] = []
	for i in 5:
		var p := Photo.new()
		p.small = gazebo.photo.small
		p.subject = gazebo.photo.subject
		p.sightings = gazebo.photo.sightings
		p.mirror = gazebo.photo.mirror
		lazy.append(p)
	var goal: Objective = gazebo.objective
	var was := goal.photo
	goal.photo = lazy[0]
	var cheap := RoundScore.of(lazy, [goal, goals[1], goals[2], goals[3], goals[4]] as Array[Objective], 30.0)
	goal.photo = was
	check(cheap.total < full.total * 0.7, "one subject five times: %d. Five objectives, no bonus: %d" % [cheap.total, full.total])
	photos[2].edit = _look({"temperature": -60, "saturation": -60})
	var odd := RoundScore.of(photos, goals, 0.0)
	var match_line := func(r: RoundScore, i: int) -> float:
		return r.scores[i].lines.filter(func(l: Dictionary) -> bool: return l.name == "Matches your set")[0].got
	check(match_line.call(odd, 2) < 1.0 and match_line.call(odd, 0) > 1.5, "one photo in another style stands out from the set")
	for p in photos:
		p.edit = _look({"temperature": -20, "exposure": 0.3})
	check(range(5).all(func(i: int) -> bool: return match_line.call(RoundScore.of(photos, goals), i) > 2.0), "one style for all five fits together")


func _reasons() -> void:
	var fine := true
	var shown := {}
	for s in _all:
		for l: Dictionary in [{}, {"exposure": -1.5}, {"exposure": 1.6}, {"tint": 80}, {"temperature": 90}, {"saturation": 100}, {"grain": 100}, {"sharpness": 100}]:
			var r := SamplePhotos.score(s, _look(l))
			for c: Array in PhotoScore.CATEGORIES:
				var text := r.reason(c[0])
				fine = fine and text.length() > 8 and text.length() < 64 and "%" not in text
				shown[text] = true
	check(fine and shown.size() > 30, "every category always has a readable reason (%d different ones)" % shown.size())
	var s: Dictionary = _good()[2]
	for pair: Array in [[{"exposure": -1.5}, "lighting", "dark"], [{"exposure": 1.8}, "lighting", "bright"], [{"temperature": 90}, "color", "warm"], [{"temperature": -100}, "color", "cold"], [{"tint": -90}, "color", "green"], [{"tint": 90}, "color", "pink"], [{"grain": 100}, "technical", "grain"], [{"sharpness": 100}, "technical", "sharpened"], [{"saturation": -100}, "color", "weak"], [{"grain": 60, "sharpness": 90}, "creative", "further"]]:
		var text := SamplePhotos.score(s, _look(pair[0])).reason(pair[1])
		check(pair[2] in text.to_lower(), "%s says: %s" % [pair[0], text])


## Plays the cheater: tries every slider at both ends, then keeps climbing from wild starting
## points. Nothing extreme may beat what a careful player reaches with a few modest moves.
func _attack(part: int, parts: int) -> void:
	var good := _good()
	for i in range(part, good.size(), parts):
		var s := good[i]
		var plain := SamplePhotos.score(s).total
		var careful := plain
		for l: Dictionary in MODEST:
			careful = maxi(careful, SamplePhotos.score(s, _look(l)).total)
		var top := 0
		var top_look := {}
		var all_up := {}
		var all_down := {}
		for id: String in PhotoEdit.ADJUSTMENTS:
			var a: Dictionary = PhotoEdit.ADJUSTMENTS[id]
			all_up[id] = a.max
			all_down[id] = a.min
			for v: float in [a.min, a.max]:
				if v != 0.0:
					var t := SamplePhotos.score(s, _look({id: v})).total
					if t > top:
						top = t
						top_look = {id: v}
		var up := SamplePhotos.score(s, _look(all_up)).total
		var down := SamplePhotos.score(s, _look(all_down)).total
		check(top <= careful and up < plain - 8 and down < plain - 5, "%s: plain %d, careful %d, one slider at its end %d %s, all up %d, all down %d" % [s.id, plain, careful, top, top_look, up, down])
		# Hill climbing from the ends towards wherever points are.
		var rng := RandomNumberGenerator.new()
		rng.seed = 100 + i
		var look := all_up.duplicate() if i % 2 else all_down.duplicate()
		var best := SamplePhotos.score(s, _look(look))
		for n in 160:
			var next := look.duplicate()
			var id: String = PhotoEdit.ADJUSTMENTS.keys()[rng.randi() % PhotoEdit.ADJUSTMENTS.size()]
			var a: Dictionary = PhotoEdit.ADJUSTMENTS[id]
			next[id] = rng.randf_range(a.min, a.max)
			var r := SamplePhotos.score(s, _look(next))
			if r.exact > best.exact:
				best = r
				look = _look(next).look
		var ends := look.keys().filter(func(id: String) -> bool: return absf(look[id]) >= 0.95 * maxf(PhotoEdit.ADJUSTMENTS[id].max, -PhotoEdit.ADJUSTMENTS[id].min))
		check(best.total <= careful + (1 if ends.is_empty() else -3), "%s: a machine with 160 random tries gets %d, careful is %d %s" % [s.id, best.total, careful, "(ends: %s)" % ", ".join(ends) if ends else ""])
