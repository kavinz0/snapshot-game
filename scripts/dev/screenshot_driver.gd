extends Node
## Plays the real game from a script and saves real frames. Development only.
##   tools/shots.sh <folder> [shot names...]

var main: Main
var out := ""


func _ready() -> void:
	add_child(preload("res://scripts/dev/hidden_window.gd").new())
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var wanted := Array(args).slice(1).filter(func(a: String) -> bool: return not a.begins_with("--"))
	DirAccess.make_dir_recursive_absolute(out)
	Settings.use_scratch()
	Graphics.dynamic_resolution = false
	Graphics.set_profile("quality")
	main = load("res://scenes/main/main.tscn").instantiate()
	main.straight_in = not wanted.any(func(s: String) -> bool: return s.begins_with("menu"))
	Settings.reduced_effects = wanted.has("menu_startup")
	add_child(main)
	var starting := 0
	while not main.ready_to_play:
		await get_tree().process_frame
		if wanted.has("menu_startup") and main.startup and not main.startup.leaving and main.startup._shown > [0.0, 0.5, 9.0][starting] and main.startup._text.is_visible_in_tree() and main.startup.get_child(0).modulate.a >= 1.0:
			starting += 1
			await _save("startup-%d" % starting) # real start of the game, with its real share
	main.set_process_unhandled_input(false) # the real mouse must not turn the view
	for shot in wanted:
		await call("shot_" + shot)
		await _save(shot)
	get_tree().quit()


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(shot + ".png"))
	print("[shot] ", shot)


func _wait(seconds: float) -> void:
	var until := main.director.now + seconds
	while main.director.now < until:
		await get_tree().process_frame


func _begin(seed_value := 7) -> void:
	main._resume()
	var some := MatchTheme.playable()
	main.start_round(seed_value, MatchConfig.named(), main.director.now, [], 0, some[seed_value % some.size()], false)
	main.director.enter(MatchDirector.Phase.PHOTOGRAPHY, main.director.config.photo_seconds)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main._had_mouse = false


## Stands somewhere and looks at a point.
func _stand(x: float, z: float, target: Vector3, zoom := 0.0) -> void:
	main.player.place(Vector3(x, main.park.data.height_at(x, z), z), 0.0)
	await _wait(0.15)
	var d := target - (main.player.global_position + Vector3(0, PlayerController.STAND_EYE, 0))
	main.player.yaw = atan2(-d.x, -d.z)
	main.player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	main.camera.set_raised(zoom > 0.0, true)
	if zoom > 0.0:
		main.camera.zoom_goal = zoom
	await _wait(0.8)


func _subject(id: String) -> PhotoSubject:
	for s in main._all:
		if s.id == id or s.kind == id:
			return s
	return null


func shot_title() -> void:
	await _wait(0.4)

func shot_vista() -> void:
	_begin()
	await _wait(0.6)

func shot_camera() -> void:
	_begin()
	await _stand(-8, 44, Vector3(3, 3.0, -10), 1.0)

func shot_gazebo() -> void:
	_begin()
	await _stand(-22, 24, _subject("gazebo").global_position)

func shot_bridge() -> void:
	_begin()
	await _stand(2, -28, _subject("bridge").global_position)

func shot_lake() -> void:
	_begin()
	await _stand(-7, 20, Vector3(6, 1.0, -30))

func shot_garden() -> void:
	_begin()
	await _stand(51, 6, Vector3(62, 2, -6))

func shot_forest() -> void:
	_begin()
	await _stand(-45, -30, Vector3(-58, 3.4, -42))

func shot_deer() -> void:
	_begin()
	var d := _subject("deer")
	await _stand(d.position.x + 7, d.position.z + 6, d.position, 2.0)

func shot_duck() -> void:
	_begin()
	var d := _subject("duck")
	await _stand(-6, 22, d.position, 3.0)
	main.player.yaw += 0.0
	await _aim(d)

func _aim(s: PhotoSubject) -> void:
	for i in 12:
		var d := s.global_position - main.camera.global_position
		main.player.yaw = atan2(-d.x, -d.z)
		main.player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await get_tree().process_frame
	main.camera.autofocus()
	await _wait(0.4)

func shot_butterfly() -> void:
	_begin()
	var b := _subject("butterfly")
	await _stand(b.position.x - 3.0, b.position.z + 3.0, b.position, 2.6)
	await _aim(b)

func shot_lookout() -> void:
	_begin()
	await _stand(48, 62, _subject("lookout").global_position)

func shot_playground() -> void:
	_begin()
	await _stand(20, 62, _subject("playground").global_position)

func shot_stones() -> void:
	_begin()
	await _stand(-52, 45, _subject("stones").global_position)

func shot_summit() -> void:
	_begin()
	main.player.place(Vector3(66, 17.0, 46), 0.0)
	await _wait(0.4)
	main.player.yaw = 0.95
	main.player.pitch = -0.12
	await _wait(0.6)

func shot_capture() -> void: # a finished round of real photos, then mid-round HUD
	_begin(7)
	await _play_round(3)

## A real round, edited like a player would, sent in and counted. Stops the reveal at `at` seconds.
func _result(count := 5, seed_value := 11, at := INF) -> ResultsScreen:
	var ed := await _edit_round(count, seed_value, 52.4)
	for v: Array in [["exposure", 0.5], ["shadows", 20], ["saturation", 10]]:
		ed.session.adjust(v[0], v[1])
	await _press_key(KEY_2)
	await _press_key(KEY_7)
	await _press_key(KEY_3)
	ed.session.adjust("exposure", 0.4)
	main.submit()
	while not main.results.visible:
		await get_tree().process_frame
	while main.results.revealing() and main.results._time < at:
		await get_tree().process_frame
	if at == INF:
		await _wait(0.6)
	return main.results

func shot_results() -> void:
	await _result()

func shot_results_reveal() -> void:
	await _result(5, 11, ResultsScreen.EACH * 2.0 + 0.2)

func shot_results_detail() -> void:
	var r := await _result(5, 7)
	r.select(0)
	r._open_category("lighting")
	await _wait(0.5)

func shot_results_missed() -> void:
	var r := await _result(3, 42)
	r.select(4)
	await _wait(0.5)

func shot_results_motion() -> void: # the whole reveal as single frames; run with EXTRA="--fixed-fps 20"
	await _result(5, 11, 0.0)
	var i := 0
	while main.results.revealing() or i < 100:
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.resize(960, 540, Image.INTERPOLATE_LANCZOS)
		img.save_png(out.path_join("motion-%03d.png" % i))
		i += 1

## A real round with real photos, then the editor. `count` = how many objectives get a photo.
func _edit_round(count := 5, seed_value := 11, seconds := 84.0) -> EditScreen:
	_begin(seed_value)
	await _play_round(count)
	main.director.enter(MatchDirector.Phase.EDITING, 600.0)
	while not main.editor.visible or main.editor.session == null or main.editor.session.photos.size() != 5:
		await get_tree().process_frame
	await _wait(0.4)
	main.director.ends_at = main.director.now + seconds
	return main.editor

func _press_key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = (code & KEY_CODE_MASK) as Key
		e.keycode = e.physical_keycode
		e.ctrl_pressed = code & KEY_MASK_CTRL
		e.shift_pressed = code & KEY_MASK_SHIFT
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame

func shot_edit() -> void: # the same slider values as target picture 14
	var ed := await _edit_round()
	await _press_key(KEY_3)
	for v: Array in [["exposure", 0.3], ["contrast", 12], ["highlights", -20], ["shadows", 18], ["saturation", 8], ["temperature", 6], ["sharpness", 12], ["vignette", 8], ["grain", 5]]:
		ed.session.adjust(v[0], v[1])
	await _wait(0.6)

func shot_edit_presets() -> void:
	var ed := await _edit_round(5, 11, 71.0)
	await _press_key(KEY_E)
	await _press_key(KEY_6)
	await _wait(0.5)

func shot_edit_tools() -> void:
	var ed := await _edit_round(5, 11, 62.0)
	ed.panel.open_tab(2)
	ed.session.shape("Crop", func(e: PhotoEdit) -> void:
		e.set_crop(Rect2(0.12, 0.08, 0.7, 0.7))
		e.set_angle(-6.0))
	await _wait(0.5)

func shot_edit_inventory() -> void:
	var ed := await _edit_round(4, 23, 108.0)
	await _press_key(KEY_7)
	await _press_key(KEY_ENTER)
	await _press_key(KEY_TAB)
	await _wait(0.4)

func shot_edit_missed() -> void:
	var ed := await _edit_round(3, 42, 92.0)
	await _press_key(KEY_5)
	await _wait(0.4)

func shot_edit_urgent() -> void:
	var ed := await _edit_round(5, 11, 4.4)
	await _press_key(KEY_8)
	await _wait(0.5)

func shot_edit_submitted() -> void:
	var ed := await _edit_round(5, 11, 9.0)
	await _press_key(KEY_MASK_SHIFT | KEY_6)
	main.submit()
	await _wait(0.8)

func shot_edit_worst() -> void: # longest names, a long key, the widest numbers, one missed photo
	for i in 3:
		Settings.presets[i].name = ["Wintermorgen", "Moody Forest", "J"][i]
	var ed := await _edit_round(4, 23, 108.0)
	ed._titles.fill("The standing stones")
	for id: String in PhotoEdit.ADJUSTMENTS:
		ed.session.adjust(id, 33.0 if id != "exposure" else -1.9)
	ed.session.adjust("temperature", -100.0)
	ed._refresh()
	await _wait(0.5)
	Settings.presets = Presets.defaults()

func shot_edit_zoom() -> void:
	var ed := await _edit_round(5, 11, 82.0)
	await _press_key(KEY_3)
	ed.stage.zoom_by(2.4, ed.stage.size * Vector2(0.6, 0.4))
	await _wait(0.4)

func shot_settings() -> void:
	main.pause._controls.visible = false
	main.pause.open(false)
	await _wait(0.3)

## Frames for a short recording. Run with EXTRA="--fixed-fps 20" so they are evenly spaced.
func shot_edit_motion() -> void:
	var ed := await _edit_round(5, 11, 82.0)
	await _press_key(KEY_3)
	await _wait(1.6)
	for i in 64:
		match i:
			5: _press_key(KEY_8)
			20: _press_key(KEY_4)
			30: _press_key(KEY_7)
			54: _press_key(KEY_SPACE)
		if i > 38 and i < 50:
			ed.panel.choose(1)
			ed._adjust("contrast", 12 + (i - 38) * 6)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.resize(683, 384, Image.INTERPOLATE_LANCZOS)
		img.save_jpg(out.path_join("motion_%02d.jpg" % i), 0.92)

func shot_edit_pause() -> void:
	await _edit_round(5, 11, 55.0)
	main._pause()
	for i in 3:
		await get_tree().process_frame

func shot_workshop() -> void:
	main._resume()
	main._open_workshop()
	while not main.editor.visible:
		await get_tree().process_frame
	await _wait(0.6)

## Every photo from three rounds as separate files, with what the game says is in them.
func shot_photos() -> void:
	for seed_value: int in [11, 23, 42]:
		_begin(seed_value)
		await _play_round(5)
		for p: Photo in main.round_state.photos:
			var o := main.round_state.objectives[p.objective].title if p.objective >= 0 else "none"
			p.image.save_png(out.path_join("photo_%d_%d.png" % [seed_value, p.number]))
			print("[photo] %d/%d %s | %s" % [seed_value, p.number, o, "; ".join(p.sightings.slice(0, 4).map(func(x: Dictionary) -> String: return "%s seen %.2f span %.2f cov %.3f sharp %.2f clear %s %s" % [x.id, x.seen, x.span, x.coverage, x.sharp, x.clear, x.issue]))])

func shot_pause() -> void:
	_begin()
	await _wait(0.3)
	main._pause()

func shot_edit_perf() -> void:
	var ed := await _edit_round(5, 11, 80.0)
	await _press_key(KEY_3)
	for c in main._ui.get_children():
		if c is PerfOverlay:
			c.visible = true
	for i in 40:
		ed._adjust("saturation", i * 2.0)
		await _wait(0.2)

func shot_perf() -> void:
	_begin()
	for c in main._ui.get_children():
		if c is PerfOverlay:
			c.visible = true
	await _wait(3.0)

func shot_roll() -> void:
	_begin()
	await _play_round(3)
	main.camera.set_raised(false, true)
	main.roll.open(main.round_state)
	await _wait(0.4)

func shot_sequence() -> void: # raising the camera, then the shutter, as separate frames
	_begin()
	await _stand(-22, 24, _subject("gazebo").global_position)
	main.camera.set_raised(true, true)
	for i in 4:
		await _save("sequence_%d" % (i + 1))
		await _wait(0.06)
	await _wait(0.5)
	main.shoot()
	for i in 4:
		await _wait(0.03)
		await _save("sequence_%d" % (i + 5))

func shot_urgent() -> void:
	_begin()
	await _play_round(2)
	main.director.ends_at = main.director.now + 3.6
	await _wait(0.5)


## Walks the objective list with the same shutter the player uses.
func _play_round(count: int) -> void:
	Engine.time_scale = 5.0 # the camera still settles fully; only the waiting is shorter
	for i in count:
		main.director.ends_at = main.director.now + 600.0 # finding an angle takes as long as it takes
		var o := main.round_state.objectives[i]
		var s: PhotoSubject
		var best := INF
		for c in main._all:
			if o.accepts(c.kind) and c.position.distance_to(main.player.position) < best:
				best = c.position.distance_to(main.player.position)
				s = c
		var reach := s.size_radius() * 2.2 + 2.2
		for turn in 6:
			var a := turn * 0.4 * (1 if turn % 2 == 0 else -1) + PI * 0.5
			var p := s.position + Vector3(cos(a), 0, sin(a)) * reach
			if main.park.data.height_at(p.x, p.z) < -0.4:
				p = s.position + Vector3(cos(a), 0, sin(a)) * reach * 1.6
			await _stand(p.x, p.z, s.position, clampf(6.0 / s.size_radius(), 1.0, 5.0) if s.moves or s.size_radius() < 1.0 else 1.2)
			await _aim(s)
			main._look()
			if main.finder_view.wanted and main.finder_view.hint == "":
				break
		main.director.ends_at = main.director.now + main.director.config.photo_seconds - 6.0 - i * 4.5
		await main.shoot()
		await _wait(0.45)
	Engine.time_scale = 1.0

func shot_controls() -> void:
	main.pause.open(false)
	main.pause._controls._show_group("editing")
	main.pause._controls.visible = true
	await _wait(0.3)

func shot_presets_compare() -> void: # one photo under each preset, for judging the looks
	var ed := await _edit_round(5, 11, 25.0)
	await _press_key(KEY_3)
	for i in 4:
		if i > 0:
			await _press_key(KEY_6 + i - 1)
		await _wait(0.4)
		await _save("look_%d" % i)

## Real photographs for tests/score_test.gd: good ones from three rounds, then deliberate mistakes.
## Writes the small copies and everything the rules know about them to `out`, plus large ones to look at.
func shot_samples() -> void:
	var rows: Array[Dictionary] = []
	for seed_value: int in [7, 11, 21, 33]:
		_begin(seed_value)
		await _play_round(5)
		for i in 5:
			var p := main.round_state.objectives[i].photo
			if p:
				_keep_sample(rows, "good", p, main.round_state.objectives[i])
	# name, subject, where to stand, how far to turn away, zoom, focus error
	for v: Array in [
			["edge", "gazebo", Vector2(-22, 24), Vector2(0.17, 0.0), 1.2, 1.0], ["third", "gazebo", Vector2(-22, 24), Vector2(0.07, -0.02), 1.0, 1.0],
			["blurred", "bench", Vector2.ZERO, Vector2.ZERO, 2.5, 0.12], ["far", "fountain", Vector2(30, 20), Vector2.ZERO, 1.0, 1.0],
			["sky", "", Vector2(0, 30), Vector2(0.0, 0.9), 1.0, 1.0], ["ground", "", Vector2(0, 30), Vector2(0.0, -1.1), 1.0, 1.0],
			["forest", "", Vector2(-45, -30), Vector2(0.4, 0.0), 1.0, 1.0], ["cut", "lookout", Vector2.ZERO, Vector2(0.24, 0.1), 1.4, 1.0]]:
		_begin(7)
		var s := _subject(v[1]) if v[1] else null
		var at: Vector2 = v[2]
		if at == Vector2.ZERO:
			at = Vector2(s.global_position.x, s.global_position.z + s.size_radius() * 2.2 + 2.2)
		var target := s.global_position if s else Vector3(at.x, main.park.data.height_at(at.x, at.y) + PlayerController.STAND_EYE, at.y - 10.0)
		await _stand(at.x, at.y, target, v[4])
		main.player.yaw += v[3].x
		main.player.pitch += v[3].y
		await _wait(0.5)
		var photo := Photo.new()
		photo.pose = main.camera.pose()
		if s:
			photo.pose.focus = photo.pose.xform.origin.distance_to(s.global_position) * float(v[5])
		photo.sightings = main._finder.look(photo.pose, main._all)
		await main._develop(photo, photo.pose)
		main.round_state.file(photo, main.park.data)
		_keep_sample(rows, v[0], photo, main.round_state.objectives[photo.objective] if photo.objective >= 0 else null)
	FileAccess.open(out.path_join("photos.json"), FileAccess.WRITE).store_string(JSON.stringify(rows, "\t"))


func _keep_sample(rows: Array[Dictionary], tag: String, p: Photo, o: Objective) -> void:
	var id := "%02d-%s-%s" % [rows.size(), tag, o.icon if o else "none"]
	p.small.save_png(out.path_join(id + ".png"))
	p.image.save_jpg(out.path_join("large-" + id + ".jpg"), 0.9)
	var seen := []
	for s in p.sightings:
		seen.append({"kind": s.kind, "label": s.label, "issue": s.issue, "sharp": s.sharp, "clear": s.clear, "rect": [s.rect.position.x, s.rect.position.y, s.rect.size.x, s.rect.size.y]})
	rows.append({"id": id, "objective": o.title if o else "", "kind": o.kind if o else "", "rule": o.rule if o else 0, "subject": p.sightings.find(p.subject), "mirror": [p.mirror.x, p.mirror.y], "sightings": seen})


# --- online ---------------------------------------------------------------------------------

## A match with four other windows, started by tools/shots_online.sh. They play by themselves.
func shot_online() -> void:
	var on := main.online
	var lobby := on.lobby
	main.unattended = true
	main.open_online()
	await _wait(0.4)
	lobby._name.text = "Ana"
	await _save("online-enter")
	lobby._go("")
	while on.net.room.is_empty():
		await get_tree().process_frame
	FileAccess.open(out.path_join("code"), FileAccess.WRITE).store_string(on.net.room.code)
	while on.net.room.players.size() < 5:
		await get_tree().process_frame
	await _wait(2.5)
	lobby._theme_button.pressed.emit()
	await _wait(0.4)
	await _save("online-choose-theme")
	main.themes.choose("golden_hour")
	while on.net.room.wish == "":
		await get_tree().process_frame
	await _wait(0.3)
	await _save("online-lobby")
	lobby._ready_button.pressed.emit()
	while main.director.phase != MatchDirector.Phase.THEME:
		await get_tree().process_frame
	await _wait(1.6)
	await _save("online-theme")
	while main.director.phase != MatchDirector.Phase.PHOTOGRAPHY:
		await get_tree().process_frame
	await _wait(0.9)
	await _save("online-others")
	main.camera.set_raised(true)
	main.camera.targeting = true
	await _wait(0.4)
	for i in 90:
		var near: RemotePlayer
		for p: RemotePlayer in on._others.values():
			if p.visible and (near == null or p.position.distance_to(main.player.position) < near.position.distance_to(main.player.position)):
				near = p
		_turn_to(near.chest())
		await get_tree().process_frame
	await _save("online-aim")
	on.flash_player()
	await _wait(0.5)
	await _save("online-hit")
	main.camera.set_raised(false)
	while not main.interference.visible and main.director.left() > 60.0:
		await get_tree().process_frame
	for i in 3:
		await _save("online-flashed-%d" % (i + 1))
		await _wait(1.2)
	var spot := PowerUps.SPOTS[1] # the others may have taken what lay there
	main.power_ups.carried.assign(["golden_lens"])
	main.power_ups.running["subject_compass"] = main.director.now + 15.0
	main.power_ups.changed.emit()
	await _stand(-27.0, 27.0, Vector3(spot.x, main.park.data.height_at(spot.x, spot.y), spot.y))
	await _save("online-power-ups")
	await _photograph_all()
	while not main.editor.visible:
		await get_tree().process_frame
	_edit_all()
	await _wait(1.0)
	main.submit()
	while main.director.phase != MatchDirector.Phase.REVIEW or main.results.revealing():
		await get_tree().process_frame
	await _wait(0.6)
	await _save("online-waiting")
	while not on.ranking.has("list"):
		await get_tree().process_frame
	on.open_board()
	await _wait(3.0)
	await _save("online-ranking")
	on.board.to_photos.emit() # the way to the judges
	await _wait(0.4)
	var place := 0
	while main.results._photos[place] == null:
		place += 1
	main.results.select(place)
	await _wait(0.4)
	await _save("online-entry-offer")
	main.results._enter_button.pressed.emit()
	await _wait(0.4)
	await _save("online-entry-question")
	main.results._question._yes.pressed.emit()
	while main.results.asking():
		await get_tree().process_frame
	await _wait(0.4)
	await _save("online-entry-done")
	main.pause.open(false)
	await _wait(0.4)
	await _save("online-entry-settings")
	main.pause.visible = false
	on.leave()


## Walks from subject to subject, no faster than anybody can, until every objective has its photo.
func _photograph_all() -> void:
	var ends := main.director.now + main.director.left() - 4.0 # the clock starts again for editing
	for o in main.round_state.objectives:
		for s in main._all:
			if o.accepts(s.kind) and not o.done() and main.director.now < ends:
				var away := Vector3(7.0 if s.half.length() < 1.5 else 15.0, 0, 0)
				var from := main.player.position
				await _stand(s.global_position.x + away.x, s.global_position.z, s.global_position)
				await _wait(minf(from.distance_to(main.player.position) / 12.0, ends - main.director.now)) # the server refuses photos from people who jump across the park
				for i in 12:
					var at := s.global_position + away.rotated(Vector3.UP, TAU * i / 12.0)
					if main.park.data.height_at(at.x, at.z) > 0.15:
						await _stand(at.x, at.z, s.global_position, 2.0)
						if main._finder.look(main.camera.pose(), main._all).any(func(x: Dictionary) -> bool: return o.judge(x, main.camera.pose(), main.park.data) == ""):
							await main.shoot()
							break
	main.camera.set_raised(false)


func _edit_all() -> void:
	var ed := main.editor.session
	for i in 5:
		if ed.photos[i]:
			ed.edits[i].set_look(Settings.presets[i % 3].look)


## A whole ranked match. Started by tools/shots_ranked.mjs, whose database knows this code already.
func shot_ranked() -> void:
	var on := main.online
	var lobby := on.lobby
	main.unattended = true
	Settings.rank_code = "ab".repeat(16)
	main.open_online()
	while not lobby._ranked.visible:
		await get_tree().process_frame
	lobby._name.text = "Ana"
	await _wait(0.4)
	await _save("ranked-enter")
	lobby._ranked_button.pressed.emit()
	while int(lobby._seen.get("waited", 0)) < 12:
		await get_tree().process_frame
	await _save("ranked-looking")
	while on.net.room.is_empty():
		await get_tree().process_frame
	await _wait(2.5)
	await _save("ranked-room")
	while main.director.phase != MatchDirector.Phase.PHOTOGRAPHY:
		await get_tree().process_frame
	await _wait(0.9)
	main._pause()
	await _wait(0.4)
	await _save("ranked-leaving")
	main._resume()
	await _photograph_all()
	while not main.editor.visible:
		await get_tree().process_frame
	_edit_all()
	await _wait(1.0)
	main.submit()
	while main.director.phase != MatchDirector.Phase.REVIEW or main.results.revealing() or on.rank_news.is_empty():
		await get_tree().process_frame
	on.open_board()
	await _wait(2.0)
	await _save("ranked-result")
	on.leave()


## The room of a private match, with the buttons for bots. Started by tools/shots_bots.sh.
func shot_bots_lobby() -> void:
	var on := main.online
	var lobby := on.lobby
	main.unattended = true
	main.open_online()
	await _wait(0.4)
	lobby._name.text = "Ana"
	lobby._go("")
	while on.net.room.is_empty():
		await get_tree().process_frame
	await _wait(0.6)
	await _save("bots-private")
	for tier: String in ["casual", "skilled", "expert"]:
		lobby.add_bot.emit(tier)
		await _wait(0.5)
	await _save("bots-invited")
	on.leave()
	await _wait(0.5)


## A quick match for one person: nobody comes, so bots do. At real speed.
func shot_bots() -> void:
	var on := main.online
	var lobby := on.lobby
	main.unattended = true
	main.open_online()
	lobby._name.text = "Ana"
	lobby._go("*")
	while on.net.room.is_empty():
		await get_tree().process_frame
	await _wait(1.0)
	await _save("bots-searching")
	while on.net.room.players.size() < 2:
		await get_tree().process_frame
	await _wait(1.0)
	await _save("bots-joined")
	while main.director.phase != MatchDirector.Phase.PHOTOGRAPHY:
		await get_tree().process_frame
	await _wait(1.2)
	for i in 4: # what the bots do, seen from a few steps behind them
		var who: RemotePlayer = on._others.values()[i % on._others.size()]
		var until := main.director.now + 4.0
		while main.director.now < until:
			var behind := who.position + (main.player.position - who.position).normalized() * 4.0
			main.player.place(Vector3(behind.x, main.park.data.height_at(behind.x, behind.z), behind.z), main.player.yaw)
			_turn_to(who.chest())
			await get_tree().process_frame
		await _save("bots-park-%d" % (i + 1))
	await _wait(3.0)
	await _photograph_all()
	while not main.editor.visible:
		await get_tree().process_frame
	_edit_all()
	await _wait(12.0) # the photos of the bots are developed now
	main.submit()
	while main.director.phase != MatchDirector.Phase.REVIEW or main.results.revealing() or not on.ranking.has("list"):
		await get_tree().process_frame
	on.open_board()
	await _wait(3.0)
	await _save("bots-ranking")
	on.leave()


func _turn_to(p: Vector3) -> void:
	var d := p - main.camera.global_position
	main.player.yaw = atan2(-d.x, -d.z)
	main.player.pitch = atan2(d.y, Vector2(d.x, d.z).length())


## Both sides of a disruption. The messages are the real ones, sent by hand because this window plays
## alone; with other players: tools/shots_online.sh.
func shot_disrupt() -> void:
	_contest_round("duck")
	var s := main.subject("duck_1")
	await _stand(s.global_position.x - 3.0, s.global_position.z + 7.0, s.global_position + Vector3(0, 0.6, 0), 1.6)
	var now := main.director.since_start()
	main.online._on_message({"t": "flashed", "by": 1, "slot": 0, "until": now + 2.0, "safe": now + 8.0, "ready": now + 8.0})
	await _wait(0.9)
	await _save("disrupted-camera")
	Settings.soft_flash = true
	await _wait(0.1)
	await _save("disrupted-softer")
	Settings.soft_flash = false
	main.camera.set_raised(false, true)
	await _wait(0.1)
	await _save("disrupted-walking")
	await _wait(maxf(now + 2.2 - main.director.since_start(), 0.0))
	await _save("disrupted-restored")
	now = main.director.since_start()
	main.online._on_message({"t": "flashed", "by": 0, "slot": 1, "until": now + 2.0, "safe": now + 8.0, "ready": now + 8.0})
	main.camera.set_raised(true, true)
	main.camera.targeting = true
	await _wait(3.0)
	await _save("disrupt-cooldown")
	main.online.playing = false


func _contest_round(kind: String) -> void:
	main._resume()
	main.start_round(7, MatchConfig.named(), main.director.now, [kind, "fountain"] as Array[String], 0)
	main.director.enter(MatchDirector.Phase.PHOTOGRAPHY, main.director.config.photo_seconds)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main._had_mouse = false # or the menu opens when another window gets the mouse
	main.online.playing = true
	main.online.net.slot = 0
	main.online._names = {0: "Me", 1: "Lily"}


## An animal that another player has taken: ring, dial, viewfinder, the moment it is free again.
## The server's message is the real one, sent by hand because this window plays alone.
func shot_contest() -> void:
	var kind := "deer" if "--deer" in OS.get_cmdline_user_args() else "duck"
	_contest_round(kind)
	var s := main.subject("deer_1" if kind == "deer" else "duck_1")
	var from := s.global_position + (Vector3(5, 0, -5) if kind == "deer" else Vector3(-3.0, 0, 7))
	await _stand(from.x, from.z, s.global_position + Vector3(0, 0.6, 0))
	var now := main.director.since_start()
	main.online._on_message({"t": "taken", "id": s.id, "by": 1, "n": 1, "at": now, "until": now + 12.0})
	await _wait(1.6)
	await _save(kind + "-taken")
	main.camera.set_raised(true, true)
	main.camera.zoom_goal = 1.6
	for i in 30:
		_turn_to(s.global_position)
		await get_tree().process_frame
	await _save(kind + "-viewfinder")
	main.may_take(main.photo_here())
	await _wait(0.1)
	await _save(kind + "-refused")
	main.camera.set_raised(false, true)
	await _wait(maxf(now + 11.3 - main.director.since_start(), 0.0))
	await _save(kind + "-recovering")
	await _wait(maxf(now + 12.45 - main.director.since_start(), 0.0))
	await _save(kind + "-free")
	main.online.playing = false


# --- themes ---------------------------------------------------------------------------------

## The picture of every theme, taken in the park with the game's own camera, unedited.
##   tools/shots.sh assets/themes 960x540 theme_pictures
func shot_theme_pictures() -> void:
	_begin(7)
	main.wildlife.hold(23.0)
	var sun := Vector3(main.park.data.sun_dir.x, 0, main.park.data.sun_dir.z).normalized()
	var deer: PhotoSubject = main._all.filter(func(s: PhotoSubject) -> bool: return s.kind == "deer")[1]
	var duck: PhotoSubject = main._all.filter(func(s: PhotoSubject) -> bool: return s.kind == "duck")[1]
	var pink := _subject("flower_pink").global_position
	var gazebo := _subject("gazebo").global_position
	var tower := _subject("lookout").global_position
	for v: Array in [ # name, where to stand, height of the eye, what to look at, zoom
			["quiet_moments", Vector3(-6, 0, 22), 0.95, duck.global_position, 2.4],
			["golden_hour", gazebo - sun * 15.3, 0.92, gazebo + Vector3(0, 1.5, 0), 1.0],
			["between_the_trees", deer.global_position + Vector3(9.0, 0, 0).rotated(Vector3.UP, TAU * 2.0 / 3.0), 1.3, deer.global_position + Vector3(0, 0.2, 0), 1.6],
			["little_discoveries", pink + Vector3(1.9, 0, 0).rotated(Vector3.UP, PI + 1.0), 0.75, pink, 2.0],
			["the_other_side", tower - sun * 14.0, 0.92, tower + Vector3(0, 1.5, 0), 1.0]]:
		var pose := Framing.Pose.new()
		var eye: Vector3 = v[1]
		eye.y = maxf(main.park.data.height_at(eye.x, eye.z), 0.0 if v[0] == "quiet_moments" else -0.3) + v[2]
		pose.xform = Transform3D(Basis.IDENTITY, eye).looking_at(v[3])
		pose.zoom = v[4]
		pose.focus = eye.distance_to(v[3])
		var image := await main.capture.expose(pose)
		image.save_webp(out.path_join(v[0] + ".webp"), true, 0.88)
	main.wildlife.release()


## In the middle of the flowers, looking down, as the tip of The Other Side says.
func shot_theme_from_above() -> void:
	main.start_round(7, MatchConfig.named(), main.director.now, [], 0, MatchTheme.named("the_other_side"), false)
	main.director.enter(MatchDirector.Phase.PHOTOGRAPHY, 60.0)
	main.player.active = true
	var o := Objective.new()
	o.kind = "flower_pink"
	o.rule = Objective.Rule.FROM_ABOVE
	o.title = "Pink flowers from above"
	main.round_state.objectives[0] = o
	var bed := _subject("flower_pink").global_position
	await _stand(bed.x + 0.6, bed.z, bed + Vector3(-0.5, 0, 0), 1.0)
	await _wait(0.8)


# --- startup, menu and loading ---------------------------------------------------------------

func shot_menu_startup() -> void:
	await get_tree().create_timer(0.25).timeout # the menu while it opens


## A map file that is gone: the real error screen.
func shot_menu_failed() -> void:
	var map := MapInfo.named("")
	map.files = "res://assets/parks/missing/"
	main.title.choose("solo")
	main.themes.choose("golden_hour")
	await get_tree().create_timer(0.6).timeout


func shot_menu() -> void:
	main.title.skip()
	await get_tree().create_timer(0.4).timeout


func shot_menu_play() -> void:
	main.title.open_page("play")
	await get_tree().create_timer(0.3).timeout


func shot_menu_competitions() -> void:
	main.title.open_page("competitions")
	await get_tree().create_timer(0.3).timeout


func shot_menu_themes() -> void:
	main.title.skip()
	main.title.choose("solo")
	await get_tree().create_timer(0.3).timeout


## The theme before a round alone, for every theme: the real round, started like a player would.
func shot_menu_intro() -> void:
	seed(4)
	for t in MatchTheme.playable():
		main.title.choose("solo")
		main.themes.choose(t.id)
		while not main.intro.visible or main.loading.visible:
			await get_tree().process_frame
		await get_tree().create_timer(0.5).timeout
		await _save("theme-" + t.id)
		main.go_title()
	main.play_theme("golden_hour")
	main.director.go()
	await _wait(3.6)


func shot_menu_goodbye() -> void:
	main.title.choose("quit", true)
	await get_tree().create_timer(0.3).timeout


func shot_menu_gallery_empty() -> void:
	main.gallery.open()
	await get_tree().create_timer(0.3).timeout


## The real loading of the park, saved while it happens. Saving a picture takes a moment, so this
## run is slower than a normal one.
func shot_menu_loading() -> void:
	main.gallery.visible = false
	Settings.reduced_effects = true # without the fade even the first moment can be photographed
	main.title.choose("solo")
	main.themes.choose("golden_hour")
	var wanted := [0.0, 0.35, 0.6, 0.9]
	while main.loading.busy:
		await get_tree().process_frame
		if not wanted.is_empty() and main.loading._shown >= wanted[0] and main.loading.modulate.a >= 0.99:
			wanted.pop_front()
			await _save("loading-%d" % (4 - wanted.size()))
	Settings.reduced_effects = false
	await get_tree().create_timer(0.12).timeout
	await _save("loading-5-into-the-park")
	await get_tree().create_timer(0.6).timeout


## A round with real photos ends up in the album.
func shot_menu_gallery() -> void:
	for v: Array in [["dock", -3.4, 29.2], ["gazebo", -22.0, 24.0], ["bridge", 2.0, -28.0], ["fountain", 51.0, 6.0]]:
		if not main.map_ready:
			await main.enter_map(func() -> void: main.start_round(7))
		_begin()
		await _stand(v[1], v[2], _subject(v[0]).global_position, 1.2)
		var p := main.photo_here()
		await main._develop(p, p.pose)
		p.edit.set_look(Presets.defaults()[0].look)
		Album.keep(p.image, p.edit, {"objective": "Photograph the " + v[0], "score": 0})
	main.go_title()
	main.gallery.open()
	await get_tree().create_timer(0.5).timeout


## Every posture side by side, as others see it.
func shot_postures() -> void:
	_begin()
	main.hud.visible = false
	main.player.place(Vector3(62, main.park.data.height_at(62, 12), 12), 0.35)
	main.camera.stowed = true
	await _wait(0.3)
	var data := main.park.data
	var eye := main.player.global_position
	var ahead := Basis(Vector3.UP, main.player.yaw) * Vector3.FORWARD
	var right := ahead.cross(Vector3.UP)
	var F := RemotePlayer
	var cases := [["idle", 0.0, 0, 0.0], ["walk", Gait.WALK, 0, 0.0], ["jog", Gait.JOG, 0, 0.0], ["sprint", Gait.SPRINT, 0, 0.0], ["jump", Gait.JOG, F.AIR, 0.0], ["crouch", 1.5, F.LOW, 0.0], ["slide", 9.0, F.LOW | F.SLIDE, 0.0], ["camera", 0.0, F.RAISED, 0.0]]
	var who := []
	for i in cases.size():
		var c: Array = cases[i]
		var r := F.new(i, c[0], load(EvergreenPark.DIR + "light.res"))
		main.world.add_child(r)
		r.visible = true
		var spot := eye + ahead * 5.0 + right * (i - 3.5) * 1.12
		spot.y = data.height_at(spot.x, spot.z)
		var yaw := main.player.yaw - PI * 0.5 # from the side
		for n in 50 + i * 7:
			r.animate({"at": spot, "yaw": yaw, "pitch": 0.0, "flags": c[2], "speed": c[1], "going": right * c[1]}, 1 / 60.0)
		for name_of: String in r.body:
			r._mat.set_shader_parameter(name_of, r.body[name_of])
		r._mat.set_shader_parameter("stride", fposmod(0.04, 1.0))
		r._tag.position.y = 2.05 - r.body.low * 0.46
		who.append(r)
	main.player.pitch = -0.08
	await _wait(0.2)
	for r: RemotePlayer in who:
		r.visible = true
