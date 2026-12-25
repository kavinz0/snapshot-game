extends Node
## Bots, played for real: their own bodies in the real park, the real camera rules, the real scoring.
##   tools/gd.sh 100 --headless --fixed-fps 60 res://tests/bot_test.tscn -- senses
##   tools/gd.sh 100 --headless --fixed-fps 60 res://tests/bot_test.tscn -- rounds casual 1 6
## With real pictures, their edits and their points (needs a window):
##   tools/gd.sh 100 --fixed-fps 60 --disable-vsync res://tests/bot_test.tscn -- points casual 1 3

var main: Main
var trace := false ## every change of mind, for a single round
var _failed := 0


func _ready() -> void:
	add_child(preload("res://scripts/dev/hidden_window.gd").new())
	Settings.use_scratch()
	main = load("res://scenes/main/main.tscn").instantiate()
	main.straight_in = true
	main.unattended = true
	main.headless_bot = DisplayServer.get_name() == "headless"
	add_child(main)
	while not main.ready_to_play:
		await get_tree().process_frame
	main.set_process_unhandled_input(false)
	var args := OS.get_cmdline_user_args()
	trace = "trace" in args
	match args[0]:
		"senses": await _senses()
		"rounds": await _rounds(args[1], int(args[2]), int(args[3]))
		"points": await _points(args[1], int(args[2]), int(args[3]))
	print("[bots] %d failed" % _failed)
	get_tree().quit(1 if _failed else 0)


func check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failed += 1


func _tick(n := 1) -> void:
	for i in n:
		await get_tree().physics_frame


func _begin(seed_value: int) -> void:
	main.start_round(seed_value, MatchConfig.named(), main.director.now, [], 0, MatchTheme.playable()[seed_value % MatchTheme.playable().size()], false)
	main.director.began = main.director.now - main.director.config.countdown
	main.director.enter(MatchDirector.Phase.PHOTOGRAPHY, main.director.config.photo_seconds)


func _stand(b: BotController, x: float, z: float, at: Vector3) -> void:
	var y := main.park.data.height_at(x, z)
	b.body.place(Vector3(x, y, z), atan2(x - at.x, z - at.z))
	b.camera.rest()


# --- what a bot can know ----------------------------------------------------------------------

func _senses() -> void:
	_begin(1)
	var crew := BotCrew.new(main)
	add_child(crew)
	var b := crew.add(1, "expert", "explorer", 5)
	b.thinking = false # only the eyes and the memory
	var duck := main.subject("duck_1")
	var animals := b.eyes.known.values().filter(func(m: Dictionary) -> bool: return m.subject.moves)
	var far := animals.map(func(m: Dictionary) -> float: return m.at.distance_to(m.subject.global_position))
	check(animals.size() > 20 and animals.all(func(m: Dictionary) -> bool: return not m.sure), "a bot has only a rumour of where %d animals live" % animals.size())
	check(far.max() > 1.0, "and that is not where it is now: up to %.1f m off" % far.max())

	_stand(b, -8.0, 45.0, Vector3(-8, 0, 90)) # with the back to the lake
	await _tick(60)
	check(not b.eyes.known.duck_1.sure, "it does not see what is behind it")
	_stand(b, 2.0, 29.0, duck.global_position)
	await _tick(120)
	check(b.eyes.known.duck_1.sure and b.eyes.known.duck_1.at.distance_to(duck.global_position) < 0.6, "it sees a duck in front of it")
	_stand(b, 2.0, 29.0, Vector3(2, 0, 90))
	var last: Vector3 = b.eyes.known.duck_1.at
	await _tick(600)
	check(b.eyes.known.duck_1.at.is_equal_approx(last) and duck.global_position.distance_to(last) > 0.5, "turned away it remembers the old place, while the duck swims on")
	# Behind a tree: places from which the way to an animal is blocked.
	var tried := 0
	var peeked := 0
	for k: Dictionary in b.eyes.known.values():
		var s: PhotoSubject = k.subject
		if not s.moves or tried >= 6:
			continue
		for i in 40:
			var at := s.global_position + Vector3(6.0 + i * 0.4, 0, 0).rotated(Vector3.UP, i * 0.7)
			at.y = main.park.data.height_at(at.x, at.z) + PlayerController.STAND_EYE
			if not main.clear_line(at, s.global_position) and at.y > 1.0:
				tried += 1
				b.eyes.forget(s.id)
				b.eyes.look(at, atan2(at.x - s.global_position.x, at.z - s.global_position.z), 0.0, s.id)
				peeked += 1 if b.eyes.sees(s.id) else 0
				break
	check(tried >= 4 and peeked == 0, "nor does it see through hills and trees: %d animals looked for from behind something" % tried)

	# Its camera is as slow as anybody's.
	_stand(b, 2.0, 29.0, duck.global_position)
	b.camera.raise(true)
	check(b.camera.amount == 0.0, "raising the camera takes time")
	await _tick(12)
	check(b.camera.amount == 1.0, "0.16 s, like a player's")
	var from := b.body.yaw
	b.camera.face(from + 2.0, 0.0)
	await _tick(6)
	check(absf(b.body.yaw - from) < 0.1 * deg_to_rad(b.is_like.turn) + 0.02, "it cannot turn in no time: %.0f degrees in 0.1 s" % rad_to_deg(absf(b.body.yaw - from)))
	b.camera.focus = 2.0
	b.camera.autofocus()
	await _tick(6)
	check(b.camera.hunting(), "and focusing takes time as well")

	# Several on one device must not stop its picture.
	# 1.5 ms alone, up to 2.9 beside other work; sorting anew for every photo took 12.
	var fastest := INF
	for i in 20:
		var t := Time.get_ticks_usec()
		b.planner.choose(b.round_state.objectives, b.eyes.known, b.body.global_position, main.director.now, b.within_reach)
		fastest = minf(fastest, (Time.get_ticks_usec() - t) / 1000.0)
	check(fastest < 4.0, "planning a whole round takes %.1f ms" % fastest)
	for i in 3:
		crew.add(2 + i, "casual", "explorer", 6 + i).thinking = false
	await _tick(2)
	for c in crew.bots:
		c._think_in = 0.0
	await _tick(2) # the signal comes before the step
	var thought := crew.bots.filter(func(c: BotController) -> bool: return c._think_in > 0.0).size()
	check(thought in [1, 2], "of four that want to think at once, %d did after two steps" % thought)
	await _tick(4)
	check(crew.bots.all(func(c: BotController) -> bool: return c._think_in > 0.0), "and soon all of them had their turn")
	crew.clear()


# --- whole rounds -----------------------------------------------------------------------------

## One bot, one round. Watches it like a referee and returns what it did.
func _play(tier: String, seed_value: int, crew: BotCrew) -> Dictionary:
	_begin(seed_value)
	crew.clear()
	var styles := BotPersonality.styles()
	var b := crew.add(1, tier, styles[seed_value % styles.size()], seed_value)
	var out := {"bot": b, "fastest": 0.0, "jump": 0.0, "times": [], "wrong": 0, "spent": {}}
	b.photographed.connect(func(p: Photo) -> void:
		out.times.append(p.taken_at)
		if p.pose.xform.origin.distance_to(b.body.global_position + Vector3(0, b.body.eye_height, 0)) > 0.05:
			out.wrong += 1
		var again := main.look_from(p.pose)
		if again.map(func(s: Dictionary) -> String: return s.id) != p.sightings.map(func(s: Dictionary) -> String: return s.id):
			out.wrong += 1)
	var was := b.body.global_position
	while main.director.phase == MatchDirector.Phase.PHOTOGRAPHY:
		await _tick()
		var step := (b.body.global_position - was)
		step.y = 0.0
		out.jump = maxf(out.jump, step.length())
		was = b.body.global_position
		var doing: String = BotDecisionSystem.Doing.keys()[b.decisions.doing]
		out.spent[doing] = out.spent.get(doing, 0.0) + 1.0 / 60.0
		if trace and b.decisions.hint != "" and b.decisions.hint != out.get("hint", ""):
			print("             ", b.decisions.hint, " zoom %.1f" % b.camera.zoom)
		out.hint = b.decisions.hint
		if trace and doing != out.get("last", ""):
			out.last = doing
			print("       %5.1f %s %s %s" % [main.director.since_start(), doing, b.round_state.objectives[b.decisions.index].id if b.decisions.index >= 0 else "", b.decisions.target])
	return out


func _rounds(tier: String, first: int, last: int) -> void:
	var crew := BotCrew.new(main)
	add_child(crew)
	var done := []
	var idle := 0
	for n in range(first, last + 1):
		var r := await _play(tier, n, crew)
		var b: BotController = r.bot
		var titles := b.round_state.objectives.map(func(o: Objective) -> String: return "%s%s" % ["+" if o.done() else "-", o.id])
		print("     round %d, %s: %d of 5, %d photos, %.0f m, %s   %s" % [n, b.is_like.style, b.round_state.completed(), b.round_state.photos.size(), b.body.distance_run, titles, r.times.map(func(t: float) -> int: return int(t))])
		print("       seconds: ", ", ".join(r.spent.keys().map(func(k: String) -> String: return "%s %.0f" % [k.to_lower(), r.spent[k]])))
		done.append(b.round_state.completed())
		check(r.jump < 11.5 / 60.0 + 0.02 and r.wrong == 0, "round %d: moves like a body (%.2f m a tick at most) and photographs from its own eyes" % [n, r.jump])
		var gap := INF
		for i in range(1, r.times.size()):
			gap = minf(gap, r.times[i] - r.times[i - 1])
		check(b.round_state.photos.size() <= RoundRules.CAMERA_USES and b.round_state.uses_left >= 0 and gap >= Main.SHUTTER_GAP - 0.02, "round %d: ten camera uses and a pause between two photos, like anybody" % n)
		idle += 1 if b.round_state.photos.is_empty() else 0
	var mean: float = done.reduce(func(a: int, x: int) -> int: return a + x, 0) / float(done.size())
	var want: Array = BotPersonality.file().tiers[tier].expected
	check(idle == 0, "never without a photo")
	check(done.size() < 4 or (mean >= want[0] and mean <= want[1]), "%s completes %.1f of 5 objectives on average, meant to be %.1f to %.1f" % [tier, mean, want[0], want[1]])
	crew.clear()


## The same with pictures: developed from its recipes, edited by the bot, counted by the real rules.
func _points(tier: String, first: int, last: int) -> void:
	var crew := BotCrew.new(main)
	add_child(crew)
	var all := []
	for n in range(first, last + 1):
		var r := await _play(tier, n, crew)
		var b: BotController = r.bot
		while main.director.phase == MatchDirector.Phase.EDITING and not b.finished():
			await get_tree().process_frame
		check(b.finished(), "round %d: sends its photos in by itself, with %.0f s left" % [n, b.session.time_left])
		var score := RoundScore.of(b.round_state.selection(), b.round_state.objectives, b.session.time_left)
		var plain: Array[Photo] = []
		var edits := []
		for p in b.round_state.selection():
			edits.append(p.edit.look if p else {})
			if p:
				p.edit = PhotoEdit.new()
			plain.append(p)
		var before := RoundScore.of(plain, b.round_state.objectives, 0.0)
		all.append(score.total)
		print("     round %d, %s: %d points (%d without its edits), %d of 5, photos %s" % [n, b.is_like.style, score.total, before.total, b.round_state.completed(), score.scores.map(func(s: PhotoScore) -> int: return s.total if s else 0)])
		if trace:
			print("       ", edits)
	var mean: int = all.reduce(func(a: int, x: int) -> int: return a + x, 0) / all.size()
	var want: Array = BotPersonality.file().tiers[tier].points
	check(all.size() < 4 or (mean >= want[0] and mean <= want[1]), "%s scores %s, %d on average, meant to be %d to %d" % [tier, all, mean, want[0], want[1]])
	crew.clear()
