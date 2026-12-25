extends Node
## A person in an online match with bots. tools/bot_net_test.mjs starts several of these with a local
## server and compares what each of them saw. The person only watches; the bots play.
##   -- <role> <report file> <shared folder> --server=ws://... [--speed=4]
## Roles: host invites five bots to a private match, stay joins, leave joins and closes the game in
## the middle of photography, solo looks for a quick match and finds nobody.

var main: Main
var net: NetClient
var role := ""
var shared := ""
var report := {"refused": [], "ran": [], "tags": {}, "walked": {}}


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
	main.unattended = true
	main.headless_bot = DisplayServer.get_name() == "headless"
	add_child(main)
	while not main.ready_to_play:
		await get_tree().process_frame
	main.set_process_unhandled_input(false)
	net = main.online.net
	net.message.connect(func(m: Dictionary) -> void:
		if m.t == "refused":
			report.refused.append([m.get("as", -1), m.why])
		elif m.t == "take":
			report.ran.append([int(m.slot), m.shots.size()]))
	await _play()
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "", true, true))
	f.close()
	if role != "leave":
		net.leave()
		await get_tree().create_timer(0.3).timeout
	get_tree().quit()


func _wait_for(what: Callable, limit := 80.0) -> bool:
	var until := Time.get_ticks_msec() + limit * 1000.0
	while not what.call():
		if Time.get_ticks_msec() > until:
			report.stuck = "%s in %s" % [get_stack()[1].line, MatchDirector.Phase.keys()[main.director.phase]]
			return false
		await get_tree().process_frame
	return true


func _play() -> void:
	var P := MatchDirector.Phase
	var file := shared.path_join("code")
	var lobby := main.online.lobby
	main.open_online()
	lobby._name.text = role.capitalize()
	if role == "solo":
		lobby._go("*")
		await _wait_for(func() -> bool: return net.online and not net.room.is_empty())
		await get_tree().process_frame
		report.searching = lobby._status.text
		await _wait_for(func() -> bool: return net.room.players.size() > 1)
		await get_tree().process_frame
		report.found = lobby._status.text
		report.seats = lobby._slots.map(func(s: Dictionary) -> String: return "%s|%s" % [s.name.text, s.note.text])
	elif role == "host":
		lobby._go("")
		await _wait_for(func() -> bool: return net.online and not net.room.is_empty())
		for tier: String in ["casual", "expert", "skilled", "casual", "casual"]:
			var before: int = net.room.players.size()
			lobby.add_bot.emit(tier)
			await _wait_for(func() -> bool: return net.room.players.size() > before)
		FileAccess.open(file, FileAccess.WRITE).store_string(net.room.code)
	else:
		await _wait_for(func() -> bool: return FileAccess.file_exists(file) and FileAccess.get_file_as_string(file).length() == 4)
		lobby._code.text = FileAccess.get_file_as_string(file)
		lobby._join()
	if role != "solo":
		await _wait_for(func() -> bool: return net.online and net.room.get("players", []).size() == 8)
		lobby._ready_button.pressed.emit()
	if not await _wait_for(func() -> bool: return main.director.phase == P.PHOTOGRAPHY):
		return
	report.slot = net.slot
	for p: RemotePlayer in main.online._others.values():
		report.tags[p.slot] = p.title
	if role == "leave":
		await _wait_for(func() -> bool: return main.director.left() < 45.0)
		return # closes without a word
	var was := {}
	while main.director.phase == P.PHOTOGRAPHY:
		for p: RemotePlayer in main.online._others.values():
			if p.visible:
				report.walked[p.slot] = report.walked.get(p.slot, 0.0) + (p.position.distance_to(was[p.slot]) if was.has(p.slot) else 0.0)
				was[p.slot] = p.position
		await get_tree().process_frame
	await _wait_for(func() -> bool: return main.director.phase == P.EDITING and main.director.left() < 100.0)
	main.submit()
	var from := main.director.now
	if not await _wait_for(func() -> bool: return main.online.ranking.has("list")):
		return
	report.waited = main.director.now - from
	report.ranking = main.online.ranking.list
	await _wait_for(func() -> bool: return main.director.phase == P.REVIEW and not main.results.revealing())
	main.online.open_board()
	await get_tree().process_frame
	report.board = main.online.board._lines.map(func(l: Control) -> String: return " ".join(l.find_children("*", "Label", true, false).map(func(x: Label) -> String: return x.text)))
