extends Node
## A bot that plays through the real controller, physics and photo rules. Headless, faster than
## real time:  tools/gd.sh 55 --headless --fixed-fps 60 res://tests/play_test.tscn -- moves
##             tools/gd.sh 55 --headless --fixed-fps 60 res://tests/play_test.tscn -- rounds 1 6

var main: Main
var player: PlayerController
var _failed := 0
var _vaults := 0


func _ready() -> void:
	main = load("res://scenes/main/main.tscn").instantiate()
	main.headless_bot = true
	add_child(main)
	while not main.ready_to_play:
		await get_tree().process_frame
	player = main.player
	player.vaulted.connect(func() -> void: _vaults += 1)
	var args := OS.get_cmdline_user_args()
	if args[0] == "moves":
		await _moves()
	else:
		await _rounds(int(args[1]), int(args[2]))
	print("[play] %d failed" % _failed)
	get_tree().quit(1 if _failed else 0)


func check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failed += 1


func _begin(seed_value: int) -> void:
	main.start_round(seed_value)
	main.director.enter(MatchDirector.Phase.PHOTOGRAPHY, 600.0)
	player.active = true


func _tick(n := 1) -> void:
	for i in n:
		await get_tree().physics_frame


func _release() -> void:
	for a in ["move_forward", "sprint", "jump", "crouch", "move_left", "move_right"]:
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
	check(absf(player.ground_speed() - PlayerController.WALK) < 0.3, "walk speed %.2f" % player.ground_speed())
	Input.action_press("sprint")
	await _tick(30)
	check(absf(player.ground_speed() - PlayerController.SPRINT) < 0.4, "sprint speed %.2f" % player.ground_speed())
	Input.action_press("crouch")
	await _tick(4)
	check(player.sliding and player.ground_speed() > PlayerController.SPRINT, "slide is faster than a sprint at first: %.2f" % player.ground_speed())
	await _tick(90)
	check(not player.sliding, "slide ends by itself")
	_release()
	await _tick(20)
	check(player.ground_speed() < 0.1, "stops quickly")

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


## Whole rounds: run to each objective, frame it, and use the real rules to file the photo.
func _rounds(from: int, to: int) -> void:
	for seed_value in range(from, to + 1):
		_begin(seed_value)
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
			var ok := await _run_to(target.global_position, 14.0, 0.8, func() -> bool:
				if Engine.get_physics_frames() % 6 == 0:
					shot[0] = _try_shot(target, pick)
				return shot[0] != null)
			if shot[0] == null:
				stuck = "%s (%.0f m away), bot is at %s, floor %s, moving %.1f m/s, touching %s" % [pick.title, target.global_position.distance_to(player.global_position), player.global_position.snappedf(0.1), player.is_on_floor(), player.ground_speed(), _touching()]
				break
			main.round_state.use_camera()
			var r := main.round_state.file(shot[0], main.park.data.is_water)
			if r.objective < 0:
				stuck = pick.title + " was refused: " + r.message
				break
			await _tick(54) # time a person needs to raise, frame and shoot
		var took := main.director.now - clock
		check(stuck == "", "round %d: %s" % [seed_value, stuck if stuck else "5 of 5 in %.1f s, %.0f m run" % [took, player.distance_run]])


## Would a photo from here, aimed at the subject, count? Tries the zoom a player would pick.
func _try_shot(s: PhotoSubject, o: Objective) -> Photo:
	for zoom: float in [1.0, 1.8, 3.0, 5.0]:
		var pose := Framing.Pose.new()
		var eye := player.global_position + Vector3(0, PlayerController.STAND_EYE, 0)
		var aim := s.global_position
		if o.rule == Objective.Rule.REFLECTION:
			aim.y = 0.0
		if eye.distance_to(aim) < 1.0:
			return null
		pose.xform = Transform3D(Basis.IDENTITY, eye).looking_at(aim)
		pose.zoom = zoom
		pose.focus = eye.distance_to(s.global_position)
		for x in main._finder.look(pose, main._all):
			if o.judge(x, pose, main.park.data.is_water) == "":
				var p := Photo.new()
				p.pose = pose
				p.sightings = main._finder.look(pose, main._all)
				return p
	return null
