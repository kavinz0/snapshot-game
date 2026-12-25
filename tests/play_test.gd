extends Node
## A bot that plays through the real controller, physics and photo rules. Headless, faster than
## real time:  tools/gd.sh 55 --headless --fixed-fps 60 res://tests/play_test.tscn -- moves
##             tools/gd.sh 55 --headless --fixed-fps 60 res://tests/play_test.tscn -- rounds 1 6
## The whole minute with real pictures needs a window:
##             tools/gd.sh 55 --fixed-fps 60 --disable-vsync res://tests/play_test.tscn -- loop

var main: Main
var player: PlayerController
var _failed := 0
var _vaults := 0


func _ready() -> void:
	add_child(preload("res://scripts/dev/hidden_window.gd").new())
	Settings.use_scratch()
	main = load("res://scenes/main/main.tscn").instantiate()
	main.straight_in = true
	main.headless_bot = DisplayServer.get_name() == "headless"
	add_child(main)
	while not main.ready_to_play:
		await get_tree().process_frame
	player = main.player
	player.vaulted.connect(func() -> void: _vaults += 1)
	var args := OS.get_cmdline_user_args()
	if args[0] == "moves":
		await _moves()
	elif args[0] == "loop":
		await _loop()
	elif args[0] == "extras":
		await _extras()
	elif args[0] == "rivals":
		await _rivals()
	elif args[0] == "possible":
		await _everything_is_possible(int(args[1]), int(args[2]))
	else:
		await _rounds(int(args[1]), int(args[2]))
	print("[play] %d failed" % _failed)
	get_tree().quit(1 if _failed else 0)


func check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failed += 1


func _begin(seed_value: int, theme: MatchTheme = null) -> void:
	main.start_round(seed_value, MatchConfig.named(), main.director.now, [], 0, theme, false)
	main.director.enter(MatchDirector.Phase.PHOTOGRAPHY, 600.0)
	player.active = true


func _tick(n := 1) -> void:
	for i in n:
		await get_tree().physics_frame


func _release() -> void:
	for a in ["move_forward", "sprint", "walk", "jump", "crouch", "move_left", "move_right"]:
		Input.action_release(a)


func _face(p: Vector3) -> float:
	var d := p - player.global_position
	player.yaw = atan2(-d.x, -d.z)
	return Vector2(d.x, d.z).length()


## Runs to a point. Sidesteps and jumps when it stops making progress, as a player would.
func _run_to(p: Vector3, limit: float, reach := 0.6, until := Callable()) -> bool:
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var t := 0.0
	var best := INF
	var stale := 0.0
	var side := 0.0
	var turn := 1.0
	var tries := 0
	var hop := 0.0
	while t < limit:
		var d := _face(p)
		if d < reach or (until.is_valid() and until.call()):
			_release()
			return true
		if side > 0.0:
			side -= 1 / 60.0
			player.yaw += turn * 1.1
		if d < best - 0.05:
			best = d
			stale = 0.0
		else:
			stale += 1 / 60.0
		if stale > 0.25:
			stale = 0.0
			best = INF
			tries += 1
			hop = 0.2
			if tries % 2 == 0: # a jump did not help, so go around
				side = 0.35 + 0.12 * tries
				turn = -turn if tries % 6 == 0 else turn
		hop -= 1 / 60.0
		if hop > 0.0:
			Input.action_press("jump")
		else:
			Input.action_release("jump")
		await _tick()
		t += 1 / 60.0
	_release()
	return false


## What the bot is leaning on, to tell a real trap from a bot that cannot steer.
func _touching() -> String:
	var out := []
	for i in player.get_slide_collision_count():
		var c := player.get_slide_collision(i)
		out.append("%s at %s" % [c.get_normal().snappedf(0.1), c.get_position().snappedf(0.1)])
	var best := ""
	var near := INF
	for l in main.park.data.landmarks:
		var d: float = l.xform.origin.distance_to(player.global_position)
		if d < near:
			near = d
			best = "%s local %s" % [l.id, (l.xform.affine_inverse() * player.global_position).snappedf(0.1)]
	return "%s; nearest %s" % [out, best]


func _landmark(id: String, n := 0) -> Transform3D:
	for l in main.park.data.landmarks:
		if l.id == id:
			if n == 0:
				return l.xform
			n -= 1
	return Transform3D.IDENTITY


func _walk_through(label: String, id: String, points: Array[Vector3], check_height: float) -> void:
	var x := _landmark(id)
	var first := x * points[0]
	_begin(1)
	player.place(Vector3(first.x, main.park.data.height_at(first.x, first.z) + 0.1, first.z), 0.0)
	await _tick(20)
	for i in range(1, points.size()):
		var ok := await _run_to(x * points[i], 8.0)
		var gap := player.global_position.y - (x * points[i]).y
		if not ok:
			check(false, "%s: stuck before point %d at local %s" % [label, i, x.affine_inverse() * player.global_position])
			return
		if i == points.size() - 1 or i == 2:
			check(absf(gap) < check_height, "%s: height at point %d is off by %.2f m" % [label, i, gap])
	check(true, label + ": walked through")


func _moves() -> void:
	await _walk_through("dock", "dock", [Vector3(0, 0, 7), Vector3(0, 0.62, 0), Vector3(0, 0.62, -11.5)], 0.25)
	await _walk_through("bridge there", "bridge", [Vector3(-18, 0, 0), Vector3(-11, 1.3, 0), Vector3(0, 3.05, 0), Vector3(11, 1.3, 0), Vector3(18, 0.9, 0)], 1.2)
	await _walk_through("bridge back", "bridge", [Vector3(18, 0, 0), Vector3(11, 1.3, 0), Vector3(0, 3.05, 0), Vector3(-11, 1.3, 0)], 0.5)
	await _walk_through("lookout stair", "lookout", [Vector3(0, 0, 14), Vector3(0, 0, 11.4), Vector3(0, 5.2, 1.6), Vector3(0, 5.2, -1.4)], 0.3)
	var inside := false
	for side in 6: # the open side is wherever the layout put it
		var a := TAU * (side + 0.5) / 6.0
		var x := _landmark("gazebo")
		var from := x * (Vector3(cos(a), 0, sin(a)) * 7.0)
		_begin(1)
		player.place(Vector3(from.x, main.park.data.height_at(from.x, from.z) + 0.1, from.z), 0.0)
		await _tick(15)
		inside = await _run_to(x.origin, 1.6)
		if inside:
			check(absf(player.global_position.y - (x.origin.y + 0.54)) < 0.15, "gazebo: standing on its floor (%.2f)" % (player.global_position.y - x.origin.y))
			break
	check(inside, "gazebo: can walk in")

	var bench := _landmark("bench")
	_begin(1)
	var start := bench * Vector3(0, 0, 5)
	player.place(Vector3(start.x, main.park.data.height_at(start.x, start.z) + 0.05, start.z), 0.0)
	await _tick(15)
	_vaults = 0
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for i in 90:
		var d := _face(bench * Vector3(0, 0, -5))
		if (bench.affine_inverse() * player.global_position).z < 1.2:
			Input.action_press("jump")
		await _tick()
		if d < 2.5:
			break
	check(_vaults > 0, "vault: over a bench at a sprint")
	check((bench.affine_inverse() * player.global_position).z < -1.0, "vault: lands on the far side")
	_release()

	for side: float in [-1.0, 1.0]:
		var dock := _landmark("dock")
		var wet := dock * Vector3(side * 4.2, 0, -11.2)
		_begin(1)
		player.place(Vector3(wet.x, main.park.data.height_at(wet.x, wet.z) + 0.05, wet.z), 0.0)
		await _tick(15)
		Input.action_press("move_forward")
		for i in 90:
			if _face(dock * Vector3(0, 0, -11.2)) < 0.5:
				break
			if i > 12:
				Input.action_press("jump")
			await _tick()
		_release()
		await _tick(20)
		check(player.global_position.y > 0.5, "climbs out of the lake onto the dock, side %d (feet at %.2f m)" % [side, player.global_position.y])

	_begin(1)
	player.place(main.park.data.spawn, main.park.data.spawn_yaw)
	await _tick(10)
	Input.action_press("move_forward")
	await _tick(45)
	check(absf(player.ground_speed() - Gait.JOG) < 0.3, "jogging speed %.2f" % player.ground_speed())
	Input.action_press("sprint")
	await _tick(30)
	check(absf(player.ground_speed() - Gait.SPRINT) < 0.4, "sprint speed %.2f" % player.ground_speed())
	Input.action_press("crouch")
	await _tick(4)
	check(player.sliding and player.ground_speed() > Gait.SPRINT, "slide is faster than a sprint at first: %.2f" % player.ground_speed())
	await _tick(90)
	check(not player.sliding, "slide ends by itself")
	_release()
	await _tick(20)
	check(player.ground_speed() < 0.1, "stops quickly")

	await _states()

	# Nobody leaves the park: run outward in twelve directions.
	var worst := 0.0
	for i in 12:
		var a := TAU * i / 12.0
		player.place(Vector3(cos(a) * 88, main.park.data.height_at(cos(a) * 88, sin(a) * 88) + 0.5, sin(a) * 88), 0.0)
		await _run_to(Vector3(cos(a), 0, sin(a)) * 200.0, 3.0)
		worst = maxf(worst, Vector2(player.global_position.x, player.global_position.z).length())
		if player.global_position.y < main.park.data.height_at(player.global_position.x, player.global_position.z) - 0.5:
			check(false, "fell through the ground at %d degrees" % (i * 30))
	check(worst < main.park.data.play_radius + 2.0, "edge of the park holds: furthest %.1f m" % worst)


func _state() -> String:
	return Gait.State.keys()[player.state()]


## Every state of the body, in the order in which somebody would go through them, and the steps.
func _states() -> void:
	var feet := []
	var listen := func(surface: String, force: float) -> void: feet.append([surface, force])
	player.stepped.connect(listen)
	_begin(1)
	player.place(main.park.data.spawn, main.park.data.spawn_yaw)
	await _tick(20)
	check(_state() == "IDLE" and feet.is_empty(), "standing still: %s, no steps" % _state())
	Input.action_press("move_forward")
	Input.action_press("walk")
	await _tick(40)
	check(_state() == "WALK" and absf(player.ground_speed() - Gait.WALK) < 0.2, "slowly: %s at %.2f m/s" % [_state(), player.ground_speed()])
	Input.action_release("walk")
	await _tick(30)
	feet.clear()
	var from := player.distance_run
	await _tick(120)
	var many := (player.distance_run - from) / Gait.step_length(Gait.JOG)
	check(_state() == "JOG" and absf(feet.size() - many) <= 1.0, "normally: %s, %d steps on %.1f m" % [_state(), feet.size(), player.distance_run - from])
	check(feet.all(func(f: Array) -> bool: return f[0] in Surface.ALL), "each on something: %s" % [feet.map(func(f: Array) -> String: return f[0])])
	Input.action_press("sprint")
	await _tick(35)
	check(_state() == "SPRINT", "fast: %s" % _state())
	Input.action_release("sprint")
	Input.action_press("jump")
	await _tick(4)
	Input.action_release("jump")
	check(_state() == "JUMP", "up: %s" % _state())
	await _tick(18)
	check(_state() == "FALL", "down: %s" % _state())
	feet.clear()
	var seen := {}
	for i in 30:
		await _tick()
		seen[_state()] = true
	check(seen.has("LAND") and seen.has("JOG"), "and on: %s" % [seen.keys()])
	check(not feet.is_empty() and feet[0][1] > 1.0, "a landing is louder than a step")
	Input.action_press("crouch")
	await _tick(20)
	check(_state() == "CROUCH", "low: %s" % _state())
	_release()
	await _tick(25)
	main.camera.set_raised(true, true)
	await _tick(3)
	check(_state() == "CAMERA_RAISED", "camera at the eye: %s" % _state())
	player.act(Gait.State.PHOTOGRAPHING, 0.3)
	check(_state() == "PHOTOGRAPHING", "the moment of a photo: %s" % _state())
	await _tick(25)
	check(_state() == "CAMERA_RAISED", "is over soon: %s" % _state())
	main.camera.set_raised(false, true)
	player.act(Gait.State.INTERACTING, INF)
	check(_state() == "INTERACTING", "busy with something: %s" % _state())
	player.act(Gait.State.INTERACTING, 0.0)
	await _tick(2)
	check(_state() == "IDLE", "and done: %s" % _state())
	var dock := _landmark("dock")
	player.place(dock * Vector3(0, 0.75, -2), dock.basis.get_euler().y)
	feet.clear()
	Input.action_press("move_forward")
	await _tick(50)
	_release()
	check(feet.size() > 1 and feet.all(func(f: Array) -> bool: return f[0] == "wood"), "wood under the feet on the dock: %s" % [feet])
	player.stepped.disconnect(listen)


## Whole rounds: run to each objective, frame it, and use the real rules to file the photo.
func _rounds(from: int, to: int) -> void:
	for seed_value in range(from, to + 1):
		var some := MatchTheme.playable()
		_begin(seed_value, some[seed_value % some.size()])
		await _tick(5)
		var clock := main.director.now
		var stuck := ""
		var left: Array = main.round_state.objectives.duplicate()
		while not left.is_empty():
			var pick: Objective
			var target: PhotoSubject
			var near := INF
			for o: Objective in left:
				for s in main._all:
					var d := s.global_position.distance_to(player.global_position)
					if o.accepts(s.kind) and d < near:
						near = d
						pick = o
						target = s
			left.erase(pick)
			var shot: Array = [null]
			var look := func() -> bool:
				if Engine.get_physics_frames() % 6 == 0:
					shot[0] = _try_shot(target, pick)
				return shot[0] != null
			await _run_to(target.global_position, 25.0, 0.8, look)
			# A reflection is only there from across the water, a silhouette only against the sky: walk
			# round to the nearest place that has it, as a player would. Animals may have moved on by then.
			for i in 4:
				var spot := _spot_for(target, pick) if shot[0] == null and pick.rule != Objective.Rule.SHOW else Vector3.INF
				if spot != Vector3.INF:
					await _run_to(spot, 14.0, 0.5, look)
					for wait in 90 if target.moves else 6: # a person would wait for the animal there
						if shot[0] == null:
							await _tick()
							look.call()
			if shot[0] == null: # too close for the whole subject: step back and try again, as a player would
				var away := (player.global_position - target.global_position) * Vector3(1, 0, 1)
				await _run_to(player.global_position + away.normalized() * 9.0, 4.0, 1.0, look)
				if shot[0] == null:
					await _run_to(target.global_position, 12.0, 4.0, look)
			if shot[0] == null:
				stuck = "%s (%.0f m away), bot is at %s, floor %s, moving %.1f m/s, touching %s" % [pick.title, target.global_position.distance_to(player.global_position), player.global_position.snappedf(0.1), player.is_on_floor(), player.ground_speed(), _touching()]
				break
			main.round_state.use_camera()
			var r := main.round_state.file(shot[0], main.park.data)
			if r.objective < 0:
				stuck = pick.title + " was refused: " + r.message
				break
			await _tick(54) # time a person needs to raise, frame and shoot
		var took := main.director.now - clock
		check(stuck == "", "round %d, %s: %s" % [seed_value, main.round_state.theme.title, stuck if stuck else "5 of 5 in %.1f s, %.0f m run" % [took, player.distance_run]])


## The nearest place around a subject from which the photo would count now, INF without one.
func _spot_for(s: PhotoSubject, o: Objective) -> Vector3:
	for p in _around(s):
		if _try_shot(s, o, p):
			return p
	return Vector3.INF


## Places around a subject, the nearest to the player first.
func _around(s: PhotoSubject) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	for r: float in [1.5, 2.2, 3.0, 4.0, 6.0, 9.0, 13.0, 18.0, 25.0]:
		for i in 16:
			var p := s.global_position + Vector3(r, 0, 0).rotated(Vector3.UP, TAU * i / 16.0)
			spots.append(Vector3(p.x, main.park.data.height_at(p.x, p.z), p.z)) # the lake is a metre deep, so this can be in it
	var here := player.global_position
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(here) < b.distance_squared_to(here))
	return spots


## Would a photo from here, aimed at the subject, count? Tries the zoom a player would pick,
## standing first, then crouching. The flash stays off. `also` can ask for more of the photo.
func _try_shot(s: PhotoSubject, o: Objective, from := player.global_position, also := Callable()) -> Photo:
	for height: float in [PlayerController.STAND_EYE, PlayerController.LOW_EYE]:
		for zoom: float in [1.0, 1.8, 3.0, 5.0]:
			var pose := Framing.Pose.new()
			var eye := from + Vector3(0, height, 0)
			var aim := s.global_position
			if o.rule == Objective.Rule.PAIR:
				aim = (aim + _companion(s).global_position) * 0.5
			if o.rule == Objective.Rule.REFLECTION:
				aim.y = 0.0
			if eye.distance_to(aim) < 1.0:
				return null
			pose.xform = Transform3D(Basis.IDENTITY, eye).looking_at(aim)
			pose.zoom = zoom
			pose.focus = eye.distance_to(s.global_position)
			var seen := main._finder.look(pose, main._all)
			for x in seen:
				if o.judge(x, pose, main.park.data, seen) == "":
					var p := Photo.new()
					p.pose = pose
					p.sightings = seen
					if not also.is_valid() or also.call(p):
						return p
	return null


## The nearest other one of its kind.
func _companion(s: PhotoSubject) -> PhotoSubject:
	var out := s
	for o in main._all:
		if o != s and o.kind == s.kind and (out == s or o.global_position.distance_to(s.global_position) < out.global_position.distance_to(s.global_position)):
			out = o
	return out


# --- power-ups --------------------------------------------------------------------------------

## Runs to every place where a power-up lies, takes two, uses each and checks what it changes.
func _extras() -> void:
	var P := MatchDirector.Phase
	var ups := main.power_ups
	_begin(3)
	await _tick(5)
	check(ups._items.size() == 6, "six power-ups in the park")
	for i in 6:
		var spot := PowerUps.SPOTS[i]
		check(main.park.data.height_at(spot.x, spot.y) > 0.05 and not main.park.data.is_water(spot.x, spot.y), "place %d is on dry land" % (i + 1))
	for i in 6:
		var it: Dictionary = ups._items[i]
		var there := await _run_to(it.node.global_position, 30.0, 1.2, func() -> bool: return it.taken)
		check(there and it.taken == (i < 2) and ups.carried.size() == mini(i + 1, 2), "place %d reached on foot, %s" % [i + 1, "taken" if i < 2 else "left there, because two is the most"])
	var seen := {}
	for id: String in PowerUps.KINDS:
		ups.carried.assign([id])
		var left := main.director.left()
		var kind: Dictionary = PowerUps.KINDS[id]
		ups.use(0)
		match id:
			"golden_lens": seen[id] = main.camera.focus_speed == 3.0
			"focus_battery": seen[id] = main.camera.powered
			"prism_filter": seen[id] = ups.is_on(id)
			"time_fragment": seen[id] = absf(main.director.left() - left - 3.0) < 0.01
			"speed_burst":
				player.place(main.park.data.spawn, main.park.data.spawn_yaw)
				ups._apply()
				Input.action_press("move_forward")
				Input.action_press("sprint")
				await _tick(40)
				seen[id] = absf(player.ground_speed() - Gait.SPRINT * 1.33) < 0.3
				_release()
			"subject_compass":
				await get_tree().process_frame
				await get_tree().process_frame
				var c := ups.compass()
				player.yaw = wrapf(player.yaw - c.get("angle", 0.0), -PI, PI)
				seen[id] = absf(ups.compass().get("angle", 1.0)) < 0.01 and ups.compass().distance > 1.0
		check(seen[id] and ups.carried.is_empty(), "%s: %s" % [kind.title, kind.tells])
		if kind.seconds > 0.0:
			var began := main.director.now
			while ups.is_on(id) and main.director.now - began < 30.0:
				await get_tree().process_frame
			check(absf(main.director.now - began - kind.seconds) < 0.8 and player.boost == 1.0 and main.camera.focus_speed == 1.0 and not main.camera.powered, "and it ends after %d s" % kind.seconds)
	await _aiming()
	# A whole short match: what is left disappears, and the extra seconds come out of the editing.
	var quick := MatchConfig.named()
	quick.photo_seconds = 6.0
	quick.edit_seconds = 9.0
	main.start_round(4, quick)
	await _until(P.PHOTOGRAPHY)
	var from := main.director.now
	ups.carried.assign(["prism_filter", "time_fragment"])
	ups.use(1)
	ups.use(0)
	ups.carried.assign(["golden_lens"])
	await _until(P.EDITING)
	var photo_time := main.director.now - from
	check(ups.carried.is_empty() and ups.running.is_empty() and ups._items.is_empty(), "nothing is kept after photography")
	await _until(P.SUBMITTED)
	check(absf(photo_time - 9.0) < 0.06 and absf(main.director.now - from - 15.0) < 0.06, "a Time Fragment gives 3 s of photography and takes them from the editing (%.2f, %.2f in all)" % [photo_time, main.director.now - from])
	await _until(P.REVIEW)
	main.start_round(5)
	check(main.director.extra == 0.0 and ups._items.size() == 6 and player.boost == 1.0, "the next round starts without any of it")


## Aiming the flash at another player, without a server.
func _aiming() -> void:
	var on := main.online
	var other := RemotePlayer.new(2, "Ben", load(EvergreenPark.DIR + "light.res"))
	on._others[2] = other
	main.world.add_child(other)
	var from := main.park.data.spawn
	var ahead := Basis(Vector3.UP, main.park.data.spawn_yaw) * Vector3.FORWARD
	var put := func(p: Vector3) -> void:
		other.forget()
		other.heard({"time": 1.0, "at": Vector3(p.x, main.park.data.height_at(p.x, p.z), p.z), "yaw": 0.0, "pitch": 0.0, "flags": 0})
		player.place(from, main.park.data.spawn_yaw)
		_face(p)
		await _tick(4)
		await get_tree().process_frame
		await get_tree().process_frame
		other.draw_at(main.director.since_start(), 0.01) # as in every frame of a match
	main.camera.set_raised(true, true)
	main.camera.targeting = true
	await put.call(from + ahead * 8.0)
	var a := on.aim()
	check(a.get("label", "") == "Ben" and a.why == "", "a player 8 m ahead can be flashed %s" % [a.get("why", "nobody")])
	other.safe_until = main.director.since_start() + 5.0
	check(on.aim().get("why", "") == "still safe", "not while safe")
	other.safe_until = -1.0
	player.yaw += 0.9
	await get_tree().process_frame
	check(on.aim().is_empty(), "not at the edge of the view")
	await put.call(from + ahead * 31.5)
	check(on.aim().get("why", "too far away") == "too far away", "not from more than 30 m")
	other.visible = false
	check(on.aim().is_empty(), "not when the player is gone")
	on._others.clear()
	other.queue_free()
	main.camera.set_raised(false, true)
	check(not main.camera.targeting, "lowering the camera leaves the flash mode")
	var worst := 0.0
	for soft: bool in [false, true]:
		var turns := 0
		var was := 0.0
		var rising := true
		var most := 0.0
		for i in 520:
			var k := Interference.strength(i / 100.0, 2.0, soft)
			if (k < was - 0.0001 and rising) or (k > was + 0.0001 and not rising):
				rising = not rising
				turns += 1
			was = k
			most = maxf(most, k)
		check(turns == 1 and was == 0.0 and most <= (0.31 if soft else 0.95), "the %s disruption rises once and fades once, at most %d%%" % ["softer" if soft else "normal", roundi(most * 100)])


# --- competing for the same subjects ----------------------------------------------------------

const SHARED: Array[String] = ["duck", "fountain"]


func _begin_match(place := 3, shared := SHARED) -> void:
	main.start_round(7, MatchConfig.named(), main.director.now, shared, place)
	main.director.enter(MatchDirector.Phase.PHOTOGRAPHY, 600.0)
	player.active = true


func _titles(list: Array) -> Array:
	return list.map(func(o: Objective) -> String: return o.title)


func _rivals() -> void:
	await _own_objectives()
	await _photos_of_contested_ducks()
	await _back_after_a_drop()
	await _marks_in_the_park()
	await _disrupted()
	await _answers_in_the_editor()


## A photo of this very subject, from wherever it is possible. Moves the player there.
func _photo_of(id: String) -> Photo:
	main.wildlife.clock = main.director.since_start()
	main.wildlife.settle()
	await _tick()
	var s: PhotoSubject = main._all.filter(func(x: PhotoSubject) -> bool: return x.id == id)[0]
	var o := Objective.new()
	o.kind = s.kind
	for r: float in [5.0, 7.0, 9.0, 4.0]:
		for i in 24:
			var p := s.global_position + Vector3(r, 0, 0).rotated(Vector3.UP, TAU * i / 24.0)
			player.global_position = Vector3(p.x, main.park.data.height_at(p.x, p.z), p.z)
			var shot := _try_shot(s, o)
			if shot and shot.sightings.filter(func(x: Dictionary) -> bool: return x.kind == s.kind and x.issue == "").size() == 1 and shot.sightings[0].id == id:
				shot.small = Image.create(PhotoReader.SMALL.x, PhotoReader.SMALL.y, false, Image.FORMAT_RGB8)
				return shot
	return null


## The match as this device sees it, with the server's messages written by hand.
func _online_match() -> OnlineMatch:
	_begin_match(3)
	var on := main.online
	on.playing = true
	on.net.slot = 3
	on._names = {1: "Lily", 3: "Me"}
	for until in ["_safe_until", "_jammed_until", "_rest_until"]: # as a real match begins
		on.set(until, -1.0)
	return on


func _toast() -> String:
	return main.hud._toast_label.text


func _photos_of_contested_ducks() -> void:
	var on := _online_match()
	var r := main.round_state
	var t := main.director.since_start()
	on._on_message({"t": "taken", "id": "duck_0", "by": 1, "n": 1, "at": t, "until": t + 12.0})
	var shot := await _photo_of("duck_0")
	main.camera.set_raised(true, true)
	player.yaw = shot.pose.xform.basis.get_euler().y
	player.pitch = shot.pose.xform.basis.get_euler().x
	main.camera.zoom_goal = shot.pose.zoom
	await _tick(40)
	main._look()
	check(main.finder_view.sighting.get("id", "") == "duck_0" and main.finder_view.hint.begins_with("Unavailable for ") and not main.finder_view.wanted, "the viewfinder says so before anyone presses: %s" % main.finder_view.hint)
	main.camera.set_raised(false, true)
	check(not main.may_take(shot) and r.uses_left == 10 and r.photos.is_empty(), "a duck out of reach: no photo, no camera use")
	check(_toast().begins_with("Duck unavailable. Try again in 1") and _toast().ends_with(" seconds"), "and the reason: %s" % _toast())
	shot = await _photo_of("duck_1")
	check(main.may_take(shot) and shot.claim == "duck_1" and r.uses_left == 9, "another duck is claimed by name")
	main.file_photo(shot)
	check(main.hud.done_count() == 0 and not main.contest.is_free("duck_1", main.director.since_start()), "until the server has answered it is neither complete nor free")
	on._on_message({"t": "taken", "id": "duck_1", "by": 3, "n": 1, "at": t, "until": main.director.since_start() + 12.0})
	check(main.hud.done_count() == 1 and _toast() == "Shared objective complete", "the server's yes completes the objective")
	shot = await _photo_of("duck_2")
	check(main.may_take(shot), "a retake with a third duck")
	main.file_photo(shot)
	on._on_message({"t": "lost", "n": 2, "id": "duck_2", "by": 1, "until": main.director.since_start() + 11.9})
	check(_toast() == "Lily was faster. Your camera use is back" and r.uses_left == 9 and r.photos.size() == 1, "somebody was faster: %s" % _toast())
	check(main.hud.done_count() == 1 and r.objectives[0].photo.claim == "duck_1", "the earlier photo stays")
	shot = await _photo_of("duck_3")
	main.may_take(shot)
	main.file_photo(shot)
	on._on_message({"t": "refused", "n": 3, "why": "too far away"})
	check(r.photos.size() == 1 and r.uses_left == 9 and main.contest.is_free("duck_3", main.director.since_start()), "a photo that the match does not accept is given back and locks nothing: %s" % _toast())
	on.playing = false


## Photography ends while a retake waits for the server. The retake was too late: the editor stays
## open, the earlier photo comes back in its place, and the other photo keeps its edits.
func _answers_in_the_editor() -> void:
	var on := _online_match()
	var r := main.round_state
	for id: String in ["duck_1", "duck_2"]:
		var shot := await _photo_of(id)
		check(main.may_take(shot), "%s is free: %s" % [id, _toast()])
		main.file_photo(shot)
		if id == "duck_1":
			on._on_message({"t": "taken", "id": id, "by": 3, "n": 1, "at": 0.0, "until": main.director.since_start() + 12.0})
			check(r.objectives[0].done() and r.objectives[1].shared and not r.objectives[1].done(), "one shared objective done, the other one still open")
	var fountain := await _photo_of(main._all.filter(func(x: PhotoSubject) -> bool: return x.kind == "fountain")[0].id)
	check(fountain != null and main.may_take(fountain) and fountain.claim == "", "and it can still be completed, without a claim")
	if fountain:
		main.file_photo(fountain)
	check(r.uses_left == 7, "three camera uses")
	main.director.enter(MatchDirector.Phase.EDITING, 100.0)
	for i in 120:
		if not main.editor.visible:
			await get_tree().process_frame
	await _tick(2)
	var ed := main.editor
	check(ed.visible and ed.session.photos[0].claim == "duck_2" and ed.session.photos[1] == fountain and main.marks.rings().is_empty(), "the editor opens with the retake, and no ring is left in the park: %s %s" % [ed.session.photos[0].claim, main.marks.rings().keys()])
	ed.session.edits[1].adjust("exposure", 0.5)
	for i in 2: # the same answer twice changes nothing
		on._on_message({"t": "lost", "n": 2, "id": "duck_2", "by": 1, "until": 40.0})
		check(ed.visible and ed.session.photos[0].claim == "duck_1" and main.director.phase == MatchDirector.Phase.EDITING, "it was too late: the earlier duck is back, the editor stays")
		check(ed.session.photos[1] == fountain and ed.session.edits[1].value("exposure") == 0.5 and r.uses_left == 8, "the other photo keeps its edits, one camera use came back")
	on._on_message({"t": "refused", "n": 3, "why": "disrupted"})
	check(fountain not in ed.session.photos and r.uses_left == 9, "a photo refused after the buzzer leaves the editor too")
	on.playing = false
	main.go_title()


## The ring on the ground and the dial above an animal that is out of reach.
func _marks_in_the_park() -> void:
	var on := _online_match()
	var marks := main.marks
	var shot := await _photo_of("duck_0")
	await _tick(20)
	check(marks.rings().is_empty() and marks.dials().is_empty(), "no marks while everything is free")
	var now := main.director.since_start()
	on._on_message({"t": "taken", "id": "duck_0", "by": 1, "n": 1, "at": now, "until": now + 2.5})
	await _tick(20)
	var duck: PhotoSubject = main._all.filter(func(x: PhotoSubject) -> bool: return x.id == "duck_0")[0]
	check(marks.rings().keys() == ["duck_0"], "one ring, around the duck that was taken")
	var ring: MeshInstance3D = marks.rings().duck_0
	check(ring.layers == PhotoCapture.EXTRAS_LAYER, "photos never show it")
	check(Vector2(ring.global_position.x - duck.global_position.x, ring.global_position.z - duck.global_position.z).length() < 0.2, "it follows the animal")
	check(marks.dials() == {"duck_0": "3"}, "and a dial counts the seconds: %s" % [marks.dials()])
	check(_toast() == "Lily photographed this duck", "whoever stands near hears of it: %s" % _toast())
	check(not main.may_take(shot), "it cannot be photographed")
	player.global_position += Vector3(34, 0, 0)
	await _tick(20)
	check(marks.dials().is_empty() and marks.rings().size() == 1, "from far away there is no dial")
	player.global_position -= Vector3(34, 0, 0)
	await _tick(130)
	check(marks.dials() == {"duck_0": "check"} and _toast() == "Duck available again", "a sign when it is free again, and a word to whoever had tried: %s, %s" % [marks.dials(), _toast()])
	check(main.may_take(shot), "and it can be photographed")
	await _tick(90)
	check(marks.rings().is_empty() and marks.dials().is_empty(), "then the marks are gone")
	now = main.director.since_start()
	on._on_message({"t": "taken", "id": "duck_3", "by": 1, "n": 2, "at": now, "until": now + 12.0})
	await _tick(5)
	main.director.enter(MatchDirector.Phase.TITLE)
	await _tick(5)
	check(marks.rings().is_empty(), "the end of photography clears everything")
	on.playing = false


## What a disruption does to the one who is hit and to the one who did it.
func _disrupted() -> void:
	var on := _online_match()
	var shot := await _photo_of("duck_0")
	var now := main.director.since_start()
	main.camera.set_raised(true, true)
	on._on_message({"t": "flashed", "by": 1, "slot": 3, "until": now + 2.0, "safe": now + 8.0, "ready": now + 8.0})
	await _tick(12)
	check(_toast() == "Lily disrupted your camera", "whoever is hit knows by whom: %s" % _toast())
	check(main.interference.visible and on.jammed_left() > 1.6 and main.hud.status_text() == "Camera back in 2 s", "the picture is disturbed and the seconds are counted: %s" % main.hud.status_text())
	check(main.camera.raised, "the camera stays where it is")
	main.shoot()
	check(main.round_state.photos.is_empty() and main.round_state.uses_left == 10 and not main._exposing, "the shutter is locked, and pressing it costs nothing")
	check(_toast().begins_with("Camera disrupted"), "it says why: %s" % _toast())
	var from := player.global_position
	player.active = true
	Input.action_press("move_forward")
	await _tick(30)
	Input.action_release("move_forward")
	check(player.global_position.distance_to(from) > 0.4, "walking goes on")
	await _tick(90)
	check(not main.interference.visible and on.jammed_left() == 0.0 and _toast() == "Camera restored", "after two seconds everything is back: %s" % _toast())
	check(main.hud.status_text().begins_with("Safe for "), "and safe for a while: %s" % main.hud.status_text())
	shot = await _photo_of("duck_0")
	check(main.may_take(shot), "photos work again")
	now = main.director.since_start()
	on._on_message({"t": "flashed", "by": 3, "slot": 1, "until": now + 2.0, "safe": now + 8.0, "ready": now + 8.0})
	check(main.round_state.uses_left == 8 and _toast() == "You disrupted Lily", "doing it costs a camera use: %s" % _toast())
	on.flash_player()
	check(_toast() == "Ready again in 8 seconds", "and takes eight seconds to recover: %s" % _toast())
	main.camera.targeting = true
	main.camera.set_raised(true, true)
	main.camera.targeting = true
	await _tick(15)
	check(main.finder_view.sighting.is_empty() and main.finder_view.charge < 0.2, "the crosshair shows how far it has recovered")
	on._on_message({"t": "refused", "flash": true, "n": 0, "why": "not ready yet"})
	check(_toast() == "Not ready yet", "a refusal is explained: %s" % _toast())
	now = main.director.since_start()
	on._on_message({"t": "flashed", "by": 1, "slot": 3, "until": now + 2.0, "safe": now + 8.0, "ready": now + 8.0})
	main.director.enter(MatchDirector.Phase.EDITING, 60.0)
	await _tick(5)
	check(not main.interference.visible and on.jammed_left() == 0.0, "the end of photography ends a disruption")
	main.director.enter(MatchDirector.Phase.TITLE)
	on.playing = false


func _back_after_a_drop() -> void:
	var on := _online_match()
	for id: String in ["duck_1", "duck_2", "duck_4"]:
		var shot := await _photo_of(id)
		main.may_take(shot)
		main.file_photo(shot)
	var sent := on.missing([1], [{"n": 2, "id": "duck_2", "by": 1}])
	check(sent.map(func(p: Photo) -> int: return p.number) == [3], "only what never arrived is sent again: %s" % [sent.map(func(p: Photo) -> int: return p.number)])
	check(main.round_state.photos.map(func(p: Photo) -> int: return p.number) == [1, 3] and main.round_state.uses_left == 8, "and what somebody else took meanwhile is given back")
	on.playing = false


func _own_objectives() -> void:
	_begin_match(3)
	var mine := _titles(main.round_state.objectives)
	check(mine.slice(0, 2) == ["Photograph a duck", "Photograph the fountain"], "shared objectives come first: %s" % [mine])
	check(main.sets.size() == 8 and mine == _titles(main.sets[3]), "this player has the set of place 3")
	var headings := main.hud.headings()
	check(headings == ["Shared by everyone", "Only yours"], "the list says which are shared: %s" % [headings])
	_begin_match(5)
	check(_titles(main.round_state.objectives) != mine and _titles(main.round_state.objectives).slice(0, 2) == mine.slice(0, 2), "another place has other objectives, but the same shared ones")
	_begin(7)
	check(main.hud.headings().is_empty() and main.sets.is_empty() and not main.round_state.objectives.any(func(o: Objective) -> bool: return o.shared), "alone, nothing is shared")


## Every objective in the catalog, from the ground or wading, at three moments.
## Every objective at three moments; `part` of `parts`, because it takes a while.
func _everything_is_possible(part: int, parts: int) -> void:
	_begin(7)
	var data := main.park.data
	var all := ObjectiveGenerator.catalog()
	for n in range(part, all.size(), parts):
		var c: Dictionary = all[n]
		var o := Objective.new()
		o.kind = c.kind
		o.rule = Objective.RULES[c.get("rule", "show")]
		var moments := 0
		for t: float in [10.0, 45.0, 80.0]:
			main.wildlife.clock = t
			main.wildlife.settle()
			await _tick()
			var found := false
			for s in main._all:
				if s.kind != o.kind or found:
					continue
				for r: float in [3.0, 5.0, 7.0, 9.0, 12.0, 16.0, 21.0, 28.0]:
					for i in 24:
						var p := s.global_position + Vector3(r, 0, 0).rotated(Vector3.UP, TAU * i / 24.0)
						if not found: # the lake is a metre deep, so a player can stand anywhere
							player.global_position = Vector3(p.x, data.height_at(p.x, p.z), p.z)
							found = _try_shot(s, o) != null
			moments += 1 if found else 0
		check(moments == 3, "\"%s\" can be photographed (%d of 3 moments)" % [c.title, moments])


# --- the whole minute -----------------------------------------------------------------------

## Lets the clock run without drawing thousands of frames that nobody looks at.
func _wait_left(seconds: float) -> void:
	RenderingServer.render_loop_enabled = false
	while main.director.left() > seconds:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true


func _until(phase: MatchDirector.Phase, limit := 40.0) -> float: # returns how long it took
	var from := main.director.now
	while main.director.phase != phase and main.director.now - from < limit:
		await get_tree().process_frame
	return main.director.now - from


func _press(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = (code & KEY_CODE_MASK) as Key
		e.keycode = e.physical_keycode
		e.ctrl_pressed = code & KEY_MASK_CTRL
		e.shift_pressed = code & KEY_MASK_SHIFT
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame


func _aim_and_shoot(i: int) -> void:
	for s in main._all:
		if main.round_state.objectives[i].accepts(s.kind):
			var at := s.global_position + Vector3(0, 0, 9)
			player.place(Vector3(at.x, main.park.data.height_at(at.x, at.z) + 0.05, at.z), 0.0)
			player.pitch = 0.0
			main.camera.set_raised(true, true)
			await _tick(20)
			await main.shoot()
			await _tick(40)
			return


## No shortcuts: the real countdown, 90 seconds of photographs, 120 seconds of editing, the lock
## and the review, all on their own. Then a second round that is sent in early.
func _loop() -> void:
	main.set_process_unhandled_input(false) # the real mouse stays out of it
	main.unattended = true # and so does whoever is using the computer meanwhile
	var P := MatchDirector.Phase
	main.start_round(11)
	check(absf(await _until(P.PHOTOGRAPHY) - 3.0) < 0.05, "3 second countdown")
	var began := main.director.now
	for i in 3:
		await _aim_and_shoot(i)
	check(main.round_state.photos.size() == 3, "three real photographs")
	main.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _wait_left(0.02)
	main.shoot() # pressed in the very last frame
	await _until(P.EDITING)
	check(absf(main.director.now - began - 90.0) < 0.05, "photography lasts 90 s (%.2f)" % (main.director.now - began))
	began = main.director.now
	while not main.editor.visible:
		await get_tree().process_frame
	var ed := main.editor
	check(main.round_state.photos.size() == 4 and ed.session.photos.has(main.round_state.photos[3]), "a photo taken at the buzzer reaches the editor")
	check(ed.session.every_photo().size() == 4 and ed.session.photos.has(null), "four photos and one empty place")
	check(get_viewport().disable_3d and main.world.process_mode == Node.PROCESS_MODE_DISABLED, "the park rests while editing")
	check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and Sfx._music.edit_calm.playing, "pointer visible, music on")
	await _press(KEY_6)
	await _press(KEY_RIGHT)
	await _press(KEY_MASK_SHIFT | KEY_7)
	await _press(KEY_1 + ed.session.every_photo()[1])
	await _press(KEY_8)
	main._pause()
	var held := main.director.now
	for i in 90:
		await get_tree().process_frame
	check(main.director.now == held and Sfx._music.edit_calm.stream_paused, "pausing stops the clock and the music")
	main._resume()
	check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not Sfx._music.edit_calm.stream_paused, "resuming keeps the pointer and brings the music back")
	var loud := []
	for t: float in [35.0, 14.0, 6.0, 1.0]:
		await _wait_left(t)
		loud.append([Sfx._music.edit_pulse.volume_db > -30.0, Sfx._music.edit_rush.volume_db > -40.0])
	check(loud == [[false, false], [true, false], [true, true], [true, true]], "music builds up in the right order %s" % [loud])
	await _until(P.SUBMITTED)
	check(absf(main.director.now - began - 120.0) < 0.05, "editing lasts 120 s (%.2f)" % (main.director.now - began))
	check(ed.session.locked and ed.session.time_left == 0.0, "submitted by itself at zero")
	check(not Sfx._music.edit_calm.playing, "music stops")
	await _until(P.REVIEW)
	check(main.results.visible and not ed.visible, "the results open by themselves")
	var kept := ed.session.every_photo()
	var second: PhotoEdit = main.round_state.selection()[kept[1]].edit
	var first: PhotoEdit = main.round_state.selection()[kept[0]].edit
	check(first.same_look(Settings.presets[1].look) and second.same_look(Settings.presets[2].look), "the photos in the review carry their edits")
	check(main.results._big._front.edit == first, "and are shown with them")
	check(main.results.revealing() and main.results.score.scores[ed.session.photos.find(null)] == null, "points are counted up, and the empty place has none")
	var started := main.director.now
	while main.results.revealing():
		await get_tree().process_frame
	check(main.director.now - started < 5.5 and int(main.results._total.text) == main.results.score.total and main.results.score.total > 60, "the result stands after %.1f s: %d points" % [main.director.now - started, main.results.score.total])
	var again := RoundScore.of(main.round_state.selection(), main.round_state.objectives, 0.0)
	check(again.exact == main.results.score.exact, "scoring the same round again gives exactly the same result")
	for i in 5:
		main.results.select(i)
		await get_tree().process_frame
	await _press(KEY_1 + kept[1])
	await _press(KEY_SPACE)
	check(main.results._selected == kept[1] and main.results._pair.original and main.director.phase == P.REVIEW, "Space compares in the review and does not start a round")

	main.start_round(12)
	check(not get_viewport().disable_3d and main.world.process_mode != Node.PROCESS_MODE_DISABLED, "the park is back for the next round")
	await _until(P.PHOTOGRAPHY)
	await _aim_and_shoot(0)
	main.director.ends_at = main.director.now
	await _until(P.EDITING)
	while not ed.visible:
		await get_tree().process_frame
	check(ed.session.current().untouched() and not ed.session.locked and not ed.session.can_undo(), "a new round starts with clean photos")
	await _wait_left(111.0)
	await _press(KEY_MASK_CTRL | KEY_ENTER)
	check(ed.session.locked and absf(ed.session.time_left - 111.0) < 0.1, "Ctrl+Enter submits early with %.1f s left" % ed.session.time_left)
	await _until(P.REVIEW)
	check("111" in main.results._summary.text or "110.9" in main.results._summary.text or "1:5" in main.results._summary.text, "the results say so: " + main.results._summary.text)

	main.start_round(13)
	await _until(P.PHOTOGRAPHY)
	main.director.ends_at = main.director.now
	await _until(P.EDITING)
	while not ed.visible:
		await get_tree().process_frame
	check(ed.session.every_photo().is_empty(), "a round without photos still opens the editor")
	ed.close() # as if the window had been hidden since the buzzer: the round must still finish
	ed.session = null
	main.director.ends_at = main.director.now
	await _until(P.REVIEW)
	check(ed.session != null and ed.session.locked and main.results.visible, "a round whose editor never opened still reaches the review")
	main.go_title()
	check(main.title.visible and not ed.visible and not Sfx._music.edit_calm.playing and get_viewport().disable_3d, "leaving for the title cleans up")
	await _tick(5)
