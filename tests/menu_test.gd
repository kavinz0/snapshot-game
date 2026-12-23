extends Node
## From the first screen into the park and back: the startup, the menu, real loading, the gallery and
## the challenge of the day.   tools/gd.sh 55 --headless res://tests/menu_test.tscn

var main: Main
var _failed := 0


func check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failed += 1


func _ready() -> void:
	add_child(preload("res://scripts/dev/hidden_window.gd").new())
	Settings.use_scratch()
	StepLoader.budget = -1 # a frame after every step, as on a slow computer
	Album.folder = "user://test_album/"
	Album.clear()
	await _loader()
	_maps()
	_album()
	_challenge()
	main = load("res://scenes/main/main.tscn").instantiate()
	main.headless_bot = DisplayServer.get_name() == "headless"
	add_child(main)
	await _menu()
	await _into_the_park()
	print("[menu] %d failed" % _failed)
	get_tree().quit(1 if _failed else 0)


func _frames(n := 2) -> void:
	for i in n:
		await get_tree().process_frame


# --- the loader -----------------------------------------------------------------------------

func _loader() -> void:
	var l := StepLoader.new()
	var order := []
	var seen := []
	l.add_files("Files", ["res://assets/icons/duck.svg", "res://assets/icons/deer.svg"])
	l.add("Work", func() -> void: order.append(1))
	l.add("Work", func() -> void:
		await get_tree().process_frame
		order.append(2))
	l.moved.connect(func() -> void: seen.append([l.stage, l.share()]))
	check(l.share() == 0.0, "nothing is done before it starts")
	var ok: bool = await l.run()
	check(ok and order == [1, 2] and l.share() == 1.0, "every step ran in order, waiting ones too")
	var rises := true
	for i in range(1, seen.size()):
		rises = rises and seen[i][1] >= seen[i - 1][1]
	check(rises and seen.any(func(s: Array) -> bool: return s[1] > 0.0 and s[1] < 1.0), "the share only rises and shows what is really done")
	check(l.kept.size() == 2, "loaded files are held until the park uses them")
	var bad := StepLoader.new()
	var after := []
	bad.add_files("Files", ["res://assets/icons/nothing_here.svg"])
	bad.add("Work", func() -> void: after.append(1))
	check(not await bad.run() and "nothing_here" in bad.problem and after.is_empty() and bad.share() < 1.0, "a missing file stops the loading and says which")
	var no := StepLoader.new()
	no.add("Work", func() -> bool: return false)
	check(not await no.run() and no.problem != "", "a step can report that it failed")


func _maps() -> void:
	var ids := MapInfo.ids()
	check(ids.size() == 7 and ids[0] == "evergreen", "seven maps are described")
	var whole := ids.all(func(id: String) -> bool:
		var m := MapInfo.named(id)
		return m.title != "" and m.line != "" and m.environment != "" and m.time != "" and m.weather != "")
	check(whole, "each has a name, a line, an environment, a time and a weather")
	check(ids.filter(func(id: String) -> bool: return MapInfo.named(id).open).size() == 1, "only the park that exists can be opened")
	check(MapInfo.named("unknown").id == "evergreen", "an unknown name gives the park")
	var last := ""
	var same := 0
	for i in 40:
		var t := MapInfo.named("evergreen").next_tip()
		same += int(t == last)
		last = t
	check(same == 0, "no tip comes twice in a row")


func _album() -> void:
	check(Album.all().is_empty(), "the album starts empty")
	var img := Image.create(1280, 720, false, Image.FORMAT_RGB8)
	img.fill(Color.ORANGE)
	var e := PhotoEdit.new()
	e.adjust("exposure", 0.5)
	for i in Album.MOST + 3:
		Album.keep(img, e, {"objective": "Photograph a duck", "score": i})
	var all := Album.all()
	check(all.size() == Album.MOST and int(all[0].score) == Album.MOST + 2, "it keeps the newest %d" % Album.MOST)
	check(DirAccess.get_files_at(Album.folder).size() == Album.MOST + 1, "old pictures leave no files behind")
	var p := Album.photo(all[0])
	check(p != null and p.edit.value("exposure") == e.value("exposure") and p.image.get_width() == Album.WIDTH, "a photo comes back with its edit")
	Album.remove(all[0].id)
	check(Album.all().size() == Album.MOST - 1 and int(Album.all()[0].score) == Album.MOST + 1, "one photo can be deleted")
	FileAccess.open(Album.folder + "album.json", FileAccess.WRITE).store_string("{broken")
	check(Album.all().is_empty(), "a damaged list does not break the game")
	Album.clear()


func _challenge() -> void:
	check(Challenge.seed_for("2026-12-23") == Challenge.seed_for("2026-12-23") and Challenge.seed_for("2026-12-23") != Challenge.seed_for("2026-12-24"), "every day has its own five objectives, the same for everybody")
	Challenge.record("2026-12-23", 300)
	Challenge.record("2026-12-23", 250)
	check(Challenge.best("2026-12-23") == 300, "the best round of the day stays")
	check(Challenge.best("2026-12-24") == -1, "the next day starts without a result")
	Challenge.record("2026-12-24", 10)
	check(Challenge.best("2026-12-24") == 10, "and has its own best")


# --- the menu -------------------------------------------------------------------------------

func _press(action: String) -> void:
	for down in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = down
		get_viewport().push_input(e)
	await _frames()


func _pad(button: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		get_viewport().push_input(e)
	await _frames()


func _focused() -> String:
	var f := get_viewport().gui_get_focus_owner()
	return f.get_meta("id", "") if f else ""


func _menu() -> void:
	check(main.startup.visible, "the startup screen is there from the first frame")
	while not main.ready_to_play:
		await get_tree().process_frame
	await _frames(3)
	check(main.title.visible and main.park == null, "the menu opens without loading the park")
	check(not is_instance_valid(main.startup) or not main.startup.visible or main.startup.leaving, "the startup screen leaves")
	main.title.skip()
	await _frames()
	check(_focused() == "play", "PLAY is chosen first")
	var order := [_focused()]
	for i in 4:
		await _press("ui_down")
		order.append(_focused())
	check(order == ["play", "competitions", "gallery", "settings", "quit"], "the arrow keys reach all five")
	await _press("ui_down")
	check(_focused() == "play", "and go round")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	check(_focused() == "competitions", "a controller moves the choice")
	await _pad(JOY_BUTTON_A)
	check(main.title.page == "competitions" and _focused() == "challenge", "and opens a page")
	await _pad(JOY_BUTTON_B)
	check(main.title.page == "main" and _focused() == "competitions", "B goes back to where it was")
	await _press("ui_down")
	await _press("ui_accept")
	check(main.gallery.visible and main.park == null, "GALLERY opens the player's own photographs, without the park")
	await _press("ui_cancel")
	check(not main.gallery.visible and main.title.visible and _focused() == "gallery", "and closes again")
	await _press("ui_down")
	await _press("ui_accept")
	check(main.pause.visible and main.park == null, "SETTINGS opens the settings")
	main.pause.resume.emit()
	await _frames()
	check(not main.pause.visible and _focused() == "settings", "and closes again")
	await _delete_entries()
	main.title.choose("quit", true)
	await _frames()
	check(main.title.page == "goodbye", "in a browser QUIT says goodbye, because a page cannot close itself")
	main.title.choose("stay")
	await _frames()
	check(main.title.page == "main", "and one can stay")
	main.title.open_page("play")
	await _frames()
	check(main.title.ids() == ["online", "solo", "practice", "back"], "PLAY offers online, solo and practice")


# --- the theme ------------------------------------------------------------------------------


## The way of somebody who comes back another day only to delete what they entered.
func _delete_entries() -> void:
	var server := TCPServer.new()
	server.listen(0, "127.0.0.1")
	main.entries.url = "http://127.0.0.1:%d/api/play" % server.get_local_port()
	var code := "ab".repeat(16)
	Settings.entry_code = code
	for status: String in ["503 Service Unavailable", "200 OK"]:
		main.pause.open(false)
		main.pause._entries_button.pressed.emit()
		main.pause._entries_button.pressed.emit()
		var heard := ""
		var peer: StreamPeerTCP
		for i in 600:
			if peer == null and server.is_connection_available():
				peer = server.take_connection()
			if peer:
				peer.poll()
				if peer.get_available_bytes() > 0:
					heard += peer.get_utf8_string(peer.get_available_bytes())
				if code in heard:
					break
			await get_tree().process_frame
		check(heard.begins_with("POST /api/play") and code in heard, "deleting reaches the server from the main menu, without a park")
		if peer:
			peer.put_data(("HTTP/1.1 %s\r\nContent-Length: 2\r\nConnection: close\r\n\r\n{}" % status).to_utf8_buffer())
		for i in 600:
			if "Deleting" not in main.pause._entries_button.text:
				break
			await get_tree().process_frame
		check(("deleted" if status.begins_with("200") else "again") in main.pause._entries_text.text, "%s: %s" % [status, main.pause._entries_text.text])
		check(Settings.entry_code == ("" if status.begins_with("200") else code), "the code is forgotten only when it worked")
		main.pause.resume.emit()
	server.stop()


func _themes() -> void:
	main.title.choose("solo")
	await _frames()
	var t := main.themes
	check(t.visible and not main.loading.visible, "SOLO ROUND asks for a theme first, and loads nothing yet")
	var first := t.offered()
	check(first.size() == 3 and _focused_in(t) == first[0], "three of them, the first one chosen: %s" % [first])
	await _press("ui_right")
	check(_focused_in(t) == first[1], "the arrow keys move between them")
	await _press("ui_down")
	check(_focused_in(t) == "surprise", "down leads to the buttons")
	await _press("ui_right")
	await _press("ui_accept")
	var second := t.offered()
	check(second.size() == 3 and second != first and _focused_in(t) == "others", "others are one press away")
	var all := {}
	for id: String in first + second:
		all[id] = true
	check(all.size() == 5 and not all.has("life_in_motion"), "and after that every theme that can be played was shown")
	await _press("ui_cancel")
	check(not t.visible and main.title.visible and _focused() == "solo", "Esc leads back")
	main.title.choose("solo")
	await _frames()


func _theme_first() -> void:
	var intro := main.intro
	main.title.choose("solo")
	await _frames()
	main.themes.choose("the_other_side")
	await _frames(4)
	check(main.director.phase == MatchDirector.Phase.THEME and intro.visible and not main.hud.visible and not main.themes.visible, "the theme comes before the countdown")
	check(get_viewport().disable_3d, "and the park is not drawn behind it")
	var said := _all_text(intro)
	var t := MatchTheme.named("the_other_side")
	check(main.round_state.theme == t and said.contains(t.title.to_upper()) and said.contains(t.line) and said.contains("Evergreen Park"), "it names the theme and the map")
	check(main.round_state.objectives.all(func(o: Objective) -> bool: return said.contains(o.title) and o.id in t.objectives), "and all five objectives, which belong to the theme")
	check(Settings.recent_themes == ["the_other_side"], "it counts as played")
	await get_tree().create_timer(0.6).timeout
	check(main.director.phase == MatchDirector.Phase.THEME, "it waits for the player")
	await _press("ui_cancel")
	check(main.title.visible and not intro.visible and main.director.phase == MatchDirector.Phase.TITLE, "Esc leads back to the menu")
	main.title.choose("solo")
	await _frames()
	main.themes.choose("")
	await _frames(4)
	check(main.round_state.theme != null, "a surprise is a theme too: %s" % main.round_state.theme.title)
	await _press("ui_accept")
	check(main.director.phase == MatchDirector.Phase.COUNTDOWN and not intro.visible and main.hud.visible and not get_viewport().disable_3d, "Enter starts the countdown")
	check(_all_text(main.hud).contains(main.round_state.theme.title), "the theme stays on the screen while playing")


func _focused_in(t: ThemeChooser) -> String:
	var f := get_viewport().gui_get_focus_owner()
	return f.get_meta("id", "") if f and t.is_ancestor_of(f) else ""


func _all_text(root: Node) -> String:
	return "\n".join(root.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.is_visible_in_tree()).map(func(l: Label) -> String: return l.text))


# --- into the park --------------------------------------------------------------------------

func _into_the_park() -> void:
	var real: String = MapInfo.named("evergreen").files
	MapInfo.named("evergreen").files = "res://assets/parks/missing/"
	await _themes()
	main.themes.choose("golden_hour")
	while main.loading.busy:
		await get_tree().process_frame
	check(main.loading.visible and main.loading.failed and main.park == null, "a park that cannot be loaded says so")
	main.loading.back.emit()
	await get_tree().create_timer(0.5).timeout
	check(main.title.visible and not main.loading.visible, "and leads back to the menu")
	MapInfo.named("evergreen").files = real

	main.title.choose("online")
	await _frames(1)
	check(main.loading.visible and not main.title.visible, "the loading screen covers the change")
	main.themes.choose("") # a second press must not load a second park
	var stages := []
	var frames := 0
	while main.loading.busy:
		if main.loading.stage() not in stages:
			stages.append(main.loading.stage())
		frames += 1
		await get_tree().process_frame
	check(stages.size() >= 4 and frames >= 8, "it shows %d real stages over %d frames" % [stages.size(), frames])
	check(main.world.get_children().filter(func(n: Node) -> bool: return n is EvergreenPark).size() == 1, "there is one park")
	check(main.map_ready and main.online.lobby.visible and not main.title.visible, "the lobby opens when the park is ready")
	check(not main.results.visible and not main.editor.visible and not main.hud.visible, "with nothing left over behind it")
	main.online.lobby.back.emit()
	await _theme_first()
	var before := main.park
	check(main.title.get_child(0).texture == null and not ResourceLoader.has_cached("res://assets/maps/evergreen.webp"), "during a round the menu's picture takes no memory")
	main.go_title()
	check(main.title.get_child(0).texture != null, "and it is back with the menu")
	await _frames()
	check(main.title.visible and get_viewport().disable_3d, "back in the menu, the park is not drawn")
	main.title.choose("challenge")
	await _frames(1)
	check(main.park == before and not main.loading.busy and main.director.phase == MatchDirector.Phase.THEME, "the second time nothing is loaded again")
	check(main.round_state.seed_value == Challenge.seed_for(Challenge.today()) and main.challenge_day == Challenge.today(), "the challenge plays today's objectives")
	check(main.round_state.theme == MatchTheme.of_day(Challenge.today()), "with the theme of the day")
	main._again(true)
	check(main.director.phase == MatchDirector.Phase.COUNTDOWN and main.challenge_day != "" and main.round_state.theme == MatchTheme.of_day(Challenge.today()), "the same round again needs no reading")
	main._again(false)
	check(main.director.phase == MatchDirector.Phase.THEME and main.challenge_day == "" and main.round_state.theme, "a new round brings a theme of its own")
	main.go_title()
	main.start_round(5)
	check(main.challenge_day == "", "an ordinary round does not count for the challenge")
	main.go_title()
