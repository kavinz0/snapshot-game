extends "res://tests/play_test.gd"
## One player of a real online match, played by the bot. tools/net_test.mjs starts several of
## these with a local match server and compares what each of them saw.
##   -- <role> <report file> <shared folder> --server=ws://... [--speed=4]
## Roles: host never submits by hand, drop loses the line for a while, quit closes the game while
## editing, late comes 9 s into photography, wait comes too late and plays the second match. guest
## and hunter are company for tools/shots_online.sh; hunter flashes the first player. With a window
## the photos are real ones.

var net: NetClient
var role := ""
var shared := ""
var report := {"phases": [], "refused": [], "taken": [], "lost": [], "own": [], "seen": {}, "offline_shots": 0}
var _pictures := []
var _tracking := true


func _ready() -> void:
	add_child(preload("res://scripts/dev/hidden_window.gd").new())
	var args := OS.get_cmdline_user_args()
	role = args[0]
	shared = args[2]
	for a in args:
		if a.begins_with("--speed="):
			NetClient.speed = float(a.trim_prefix("--speed="))
			Engine.time_scale = NetClient.speed
	Settings.use_scratch()
	main = load("res://scenes/main/main.tscn").instantiate()
	main.straight_in = true
	main.headless_bot = DisplayServer.get_name() == "headless"
	add_child(main)
	while not main.ready_to_play:
		await get_tree().process_frame
	player = main.player
	main.set_process_unhandled_input(false) # the real mouse stays out of it
	main.unattended = true
	net = main.online.net
	for s in preload("res://tests/sample_photos.gd").load_all():
		_pictures.append(s.photo.small)
	main.director.phase_changed.connect(func(p: MatchDirector.Phase) -> void:
		if p != MatchDirector.Phase.TITLE:
			report.phases.append([MatchDirector.Phase.keys()[p], main.director.now, net.room.get("start", 0.0)]))
	net.message.connect(func(m: Dictionary) -> void:
		if m.t == "refused":
			report.refused.append(m.why)
		elif m.t == "taken":
			report.taken.append([m.id, m.by, m.n, m.until])
		elif m.t == "lost":
			report.lost.append([m.id, m.by, m.n])
		elif m.t == "flashed":
			report.flashed = {"by": m.by, "slot": m.slot, "dazzled": main.interference.visible, "safe": main.online.safe_left(), "uses": main.round_state.uses_left})
	await _play()
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "", true, true))
	f.close()
	if role != "quit": # that one just disappears
		net.leave()
		await get_tree().create_timer(0.3).timeout
	get_tree().quit()


func _wait_for(what: Callable, limit := 60.0) -> bool:
	var until := Time.get_ticks_msec() + limit * 1000.0 * maxf(4.0 / NetClient.speed, 1.0) # limits suit four times speed
	while not what.call():
		if Time.get_ticks_msec() > until:
			var from := get_stack().slice(1, 3).map(func(c: Dictionary) -> String: return "%s:%d" % [c.function, c.line])
			report.stuck = "%s, %s, waiting in %s" % [role, MatchDirector.Phase.keys()[main.director.phase], from]
			return false
		await get_tree().process_frame
	return true


func _file(file: String) -> String:
	return shared.path_join(file)


func _enter() -> void:
	main.open_online()
	main.online.lobby._name.text = {"guest": "Ben", "hunter": "Mira"}.get(role, role.capitalize())
	if role == "host":
		main.online.lobby._go("")
		await _wait_for(func() -> bool: return net.online and not net.room.is_empty())
		var f := FileAccess.open(_file("code"), FileAccess.WRITE)
		f.store_string(net.room.code)
		f.close()
	else:
		await _wait_for(func() -> bool: return FileAccess.file_exists(_file("code")) and FileAccess.get_file_as_string(_file("code")).length() == 4)
		if role in ["late", "wait"]:
			await _wait_for(func() -> bool: return FileAccess.file_exists(_file("photography")))
			await _wait_for(func() -> bool: return Time.get_unix_time_from_system() > float(FileAccess.get_file_as_string(_file("photography"))) + (9.0 if role == "late" else 40.0) / NetClient.speed)
		main.online.lobby._code.text = FileAccess.get_file_as_string(_file("code"))
		main.online.lobby._join()
		await _wait_for(func() -> bool: return net.online and not net.room.is_empty())


func _ready_up(count: int) -> void:
	await _wait_for(func() -> bool: return net.room.phase == "lobby" and net.room.players.filter(func(p: Dictionary) -> bool: return p.on).size() >= count, 90.0)
	main.online.lobby._ready_button.pressed.emit()


func _play() -> void:
	var P := MatchDirector.Phase
	await _enter()
	if role == "wait":
		report.waiting = main.online.lobby.visible and not main.online.playing
		await get_tree().process_frame
		report.waiting_text = main.online.lobby._status.text
	else:
		if role != "late":
			await _ready_up(3)
		if not await _wait_for(func() -> bool: return main.director.phase == P.PHOTOGRAPHY):
			return
		if role == "host":
			var f := FileAccess.open(_file("photography"), FileAccess.WRITE)
			f.store_string(str(Time.get_unix_time_from_system()))
			f.close()
		report.seed = main.round_state.seed_value
		report.slot = net.slot
		report.sets = main.sets.map(func(l: Array) -> Array: return l.map(func(o: Objective) -> String: return o.id))
		report.objectives = main.round_state.objectives.map(func(o: Objective) -> String: return o.title)
		if role in ["host", "hunter"]:
			await _flash_someone()
		await _photograph()
		await _wait_for(func() -> bool: return main.director.phase == P.EDITING)
		_tracking = false
		_note_animals()
		await _edit()
		if role == "quit":
			return
		if not await _wait_for(func() -> bool: return main.online.ranking.has("list") and main.director.phase == P.REVIEW, 90.0):
			return
		await _wait_for(func() -> bool: return not main.results.revealing())
		report.ranking = main.online.ranking.list
		report.own_total = main._scoring.total
		report.own_photos = main._scoring.scores.map(func(s: PhotoScore) -> int: return s.total if s else 0)
		report.counted = {}
		for slot: int in main.online._rounds:
			report.counted[slot] = main.online._rounds[slot].score.total
		report.button = [main.results._match_button.text, main.results._match_button.disabled]
		if main.results.visible:
			main.results._match_button.pressed.emit()
		await _wait_for(func() -> bool: return main.online.board.visible and main.online.board._lines.size() == report.ranking.size(), 5.0)
		report.board_heading = main.online.board._heading.text
		main.online.board.to_lobby.emit()
		await get_tree().process_frame
		report.lobby_again = main.online.lobby.visible and not main.online.board.visible and main.director.phase == P.TITLE
	if role in ["guest", "hunter"]:
		return
	# A second match straight afterwards, with the one who had to wait.
	await _ready_up(4)
	if await _wait_for(func() -> bool: return main.director.phase == P.COUNTDOWN):
		report.second = {"seed": main.round_state.seed_value, "photos": main.round_state.photos.size(), "match": net.room.match, "others": main.online._others.size()}
		await _wait_for(func() -> bool: return main.director.phase == P.PHOTOGRAPHY)


func _process(_delta: float) -> void:
	if not _tracking or main == null or main.online == null or not main.online.playing or main.director.phase != MatchDirector.Phase.PHOTOGRAPHY:
		return
	var t := main.director.since_start()
	report.own.append([t, player.global_position.x, player.global_position.z])
	for slot: int in main.online._others:
		var seen: Dictionary = main.online._others[slot].at(t - RemotePlayer.BEHIND)
		if not seen.is_empty():
			(report.seen.get_or_add(str(slot), []) as Array).append([t - RemotePlayer.BEHIND, seen.at.x, seen.at.z])


## Turns to the nearest player and flashes them, twice: the second one has to be refused.
func _flash_someone() -> void:
	await _tick(int(60 * NetClient.speed * (0.5 if role == "host" else 4.0)))
	var pick := func() -> RemotePlayer: # the nearest one in sight
		var out: RemotePlayer
		for p: RemotePlayer in main.online._others.values():
			if p.visible and (role != "hunter" or p.slot == 0) and (out == null or p.position.distance_to(player.position) < out.position.distance_to(player.position)) and main.clear_line(main.camera.global_position, p.chest()):
				out = p
		return out
	main.camera.set_raised(true, true)
	main.camera.targeting = true
	var hold: Array = [null]
	await _wait_for(func() -> bool: # keeps the camera on them, as a player would
		hold[0] = pick.call()
		var near: RemotePlayer = hold[0]
		if near == null:
			return false
		var d := near.chest() - main.camera.global_position
		player.yaw = atan2(-d.x, -d.z)
		player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		return main.online.aim().get("why", "none") == "", 4.0)
	var near: RemotePlayer = hold[0]
	if near == null:
		return
	report.aim = main.online.aim().get("label", "")
	main.online.flash_player()
	await _wait_for(func() -> bool: return report.has("flashed"), 3.0)
	net.say({"t": "flash", "slot": near.slot}) # a game that was tampered with would not ask itself first
	report.aim_again = "still safe" if main.director.since_start() < near.safe_until else "open"
	await _wait_for(func() -> bool: return not report.refused.is_empty(), 3.0)
	report.second_flash = report.refused.pop_back()
	main.camera.set_raised(false, true)
	player.pitch = 0.0


func _photograph() -> void:
	if role in ["host", "quit"]:
		await _duel()
	var list := main.round_state.objectives.duplicate()
	if role in ["drop", "late"]:
		list.reverse() # they leave the animals to the two in the duel
	for o in list:
		for attempt in 4: # somebody else may be faster
			if main.director.left() < 6.0 or main.director.phase != MatchDirector.Phase.PHOTOGRAPHY or o.done() or await _go_and_take(o):
				break
	if role == "late": # three seconds more than the others
		await _wait_for(func() -> bool: return main.director.left() < 4.0)
		main.power_ups.carried.assign(["time_fragment"])
		main.power_ups.use(0)
	report.objectives_done = main.round_state.objectives.filter(func(o: Objective) -> bool: return o.done()).size()


## The nearest subject for an objective that is not out of reach.
func _nearest(o: Objective, from: Vector3) -> PhotoSubject:
	var out: PhotoSubject
	for s in main._all:
		if o.accepts(s.kind) and (not o.contested or main.contest.is_free(s.id, main.director.since_start())) and (out == null or s.global_position.distance_to(from) < out.global_position.distance_to(from)):
			out = s
	return out


## A photo from here, now, if one is possible.
func _now(target: PhotoSubject, o: Objective) -> Photo:
	main.wildlife.clock = main.director.since_start()
	main.wildlife.settle()
	var shot := _try_shot(target, o)
	if shot:
		shot.taken_at = main.director.since_start() - main.director.config.countdown
	return shot


## True when it counted, or will be decided later because the line is down.
func _go_and_take(o: Objective) -> bool:
	var target := _nearest(o, player.global_position)
	if target == null:
		await _tick(60)
		return false
	var shot: Array = [null]
	var look := func() -> bool:
		if Engine.get_physics_frames() % 6 == 0:
			shot[0] = _now(target, o)
		return shot[0] != null or main.director.left() < 5.0
	var line_down: bool = role == "drop" and main.round_state.photos.size() == 1
	await _run_to(target.global_position, 25.0, 0.8, look)
	if shot[0] == null:
		return false
	if line_down: # the connection goes just before this photo and is back a little later
		var good := net.url
		net.url = "ws://127.0.0.1:9/"
		net.cut()
		await _wait_for(func() -> bool: return not net.online, 5.0)
		get_tree().create_timer(4.0).timeout.connect(func() -> void:
			net.url = good
			net._tries = 1)
		shot[0] = _now(target, o)
		if shot[0] == null:
			return false
		report.offline_shots += 1
	return await _take(shot[0])


## The same steps as Main.shoot(), with a prepared picture when there is no window to draw one.
func _take(photo: Photo) -> bool:
	if not main.headless_bot:
		await _real_photo(photo.pose)
		return photo.sightings.size() > 0
	photo.small = _pictures[(net.slot * 3 + main.round_state.photos.size()) % _pictures.size()]
	photo.image = photo.small
	photo.texture = ImageTexture.create_from_image(photo.small)
	if not main.may_take(photo):
		return false
	main.file_photo(photo)
	await _tick(54)
	if net.online and photo.waiting:
		await _wait_for(func() -> bool: return not photo.waiting or photo not in main.round_state.photos, 3.0)
	return photo in main.round_state.photos


## Two players stand at the same animal and press the shutter in the same instant.
func _duel() -> void:
	if role == "quit": # stands still for the host's flash first
		await _wait_for(func() -> bool: return report.has("flashed") or main.director.since_start() > 10.0)
	var o: Objective = main.round_state.objectives[0]
	main.wildlife.clock = 28.0
	main.wildlife.settle()
	var target := _nearest(o, main.park.data.spawn)
	await _run_to(target.global_position, 24.0 - main.director.since_start(), 4.5) # where it will be then
	await _wait_for(func() -> bool: return main.director.since_start() >= 28.0)
	var photo := _now(target, o)
	report.duel = {"id": target.id, "ready": photo != null, "before": main.round_state.uses_left}
	if photo == null:
		return
	report.duel.won = await _take(photo)
	report.duel.claim = photo.claim
	report.duel.after = main.round_state.uses_left
	report.duel.by = main.contest.by(target.id)
	report.duel.free = main.contest.is_free(target.id, main.director.since_start())
	photo = _now(target, o)
	if photo and not report.duel.won:
		var a := main.round_state.aim(photo, main.park.data.is_water, func(id: String) -> bool: return main.contest.is_free(id, main.director.since_start()))
		report.duel.again = a.claim == target.id # another free one in the frame would be fine
		if a.busy == target.id and not main.may_take(photo):
			report.duel.toast = main.hud._toast_label.text


## Raises the camera and presses the shutter, so the picture is what the game really draws.
func _real_photo(pose: Framing.Pose) -> void:
	var turn := pose.xform.basis.get_euler()
	player.yaw = turn.y
	player.pitch = turn.x
	main.camera.set_raised(true)
	main.camera.zoom_goal = pose.zoom
	await get_tree().create_timer(0.55).timeout
	await main.shoot()
	await get_tree().create_timer(0.25).timeout
	main.camera.set_raised(false)
	player.pitch = 0.0


func _note_animals() -> void:
	report.animals = []
	for t: float in [4.0, 31.5, 62.0, 90.0]:
		main.wildlife.clock = t
		main.wildlife.settle()
		for c in main.wildlife.critters:
			report.animals.append([snappedf(c.global_position.x, 0.001), snappedf(c.global_position.z, 0.001), snappedf(c.global_rotation.y, 0.001)])


func _edit() -> void:
	await _wait_for(func() -> bool: return main.editor.visible)
	var s := main.editor.session
	for i in s.photos.size():
		if s.photos[i]:
			s.edits[i].set_look({"exposure": 0.1 * (net.slot + 1), "saturation": 15})
			s.edits[i].set_angle(1.5 * (i - 2))
			s.edits[i].set_crop_size(0.85)
	report.photos_sent = main.round_state.photos.size()
	report.uses_left = main.round_state.uses_left
	await get_tree().create_timer(5.0 if role == "quit" else 8.0).timeout
	if role in ["drop", "late", "guest", "hunter"]:
		main.submit()
