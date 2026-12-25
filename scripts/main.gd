class_name Main
extends Node
## Wires the systems together: park, player, camera, round and screens. Rules live in the
## systems; this file only decides who talks to whom.

const SHUTTER_GAP := 0.34
const LOOK_EVERY := 0.09

var park: EvergreenPark
var wildlife: Wildlife
var player: PlayerController
var camera: HandheldCamera
var capture: PhotoCapture
var director: MatchDirector
var online: OnlineMatch
var power_ups: PowerUps
var interference: Interference
var _jammed := false
var round_state: PhotoRound
var sets := [] ## what each place in an online match has to photograph
var marks: SubjectMarks
var _refused := {} ## subjects this player has tried to photograph while they were out of reach
var contest := Contest.new(MatchConfig.named()) ## what other players have put out of reach

var hud: Hud
var finder_view: Viewfinder
var title: TitleScreen
var pause: PauseMenu
var entries := Entries.new()
var ranks := Ranks.new()
var editor: EditScreen
var results: ResultsScreen
var roll: PhotoRollView
var gallery: GalleryScreen
var themes: ThemeChooser
var intro: ThemeIntro ## the theme of a match, before its countdown
var loading: LoadingScreen
var startup: StartupScreen
var online_layer: Control
var ready_to_play := false ## the menu can be used
var map_ready := false ## the park stands, with everything a round needs
var straight_in := false ## tests and tools: load the park at once
var challenge_day := "" ## this round counts for the challenge of that day
var _then := Callable()
var _front: CanvasLayer ## in front of the park: menu, lobby, pause, loading
var headless_bot := false ## tests run without a renderer, so nothing is drawn or captured
var unattended := false ## a script plays, so losing the mouse or the window does not pause

var world: Node3D
var _ui: CanvasLayer
var _count: Label
var _finder: SubjectFinder
var _all: Array[PhotoSubject] = []
var _next_look := 0.0
var _next_shot := 0.0
var _exposing := false
var _title_angle := 0.0
var _had_mouse := false
var _scoring: RoundScore
var _samples: Array[Photo] = [] ## taken once, for the preset workshop


func _ready() -> void:
	director = MatchDirector.new()
	director.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(director)
	director.phase_changed.connect(_on_phase)
	director.second_passed.connect(_on_second)
	_ui = CanvasLayer.new()
	add_child(_ui)
	_front = CanvasLayer.new()
	_front.layer = 2
	add_child(_front)
	get_viewport().disable_3d = true
	startup = StartupScreen.new()
	_front.add_child(startup)
	await get_tree().process_frame # the first picture stands before any work begins

	var start := StepLoader.new()
	start.moved.connect(_on_start_moved.bind(weakref(start))) # held strongly, it would never leave the memory
	start.add_files("Loading assets", StepLoader.files_in("res://assets/icons") + Backdrop.files(MapInfo.named("")))
	for weight: int in [440, 460, 480, 500, 520, 560, 600, 650, 700]:
		start.add("Loading assets", UiKit.font.bind(weight))
	for clip: String in ["ambience", "zoom_tick", "toggle"]:
		start.add("Loading assets", Sfx.prepare.bind(clip))
	start.add("Loading assets", _build_front)
	if not await start.run():
		startup.fail(start.problem)
		return
	startup.leave()
	var code := LobbyScreen.invited_to()
	if straight_in:
		title.skip()
		await enter_map(go_title)
	elif code != "":
		title.skip()
		open_online(code)
	elif PerfTest.requested():
		if not OS.has_feature("web"): # loading waits for drawn frames, too
			add_child(load("res://scripts/dev/hidden_window.gd").new())
		title.skip()
		enter_map(func() -> void: add_child(PerfTest.new(self)))
	elif RedrawTest.requested():
		title.skip()
		enter_map(func() -> void: add_child(RedrawTest.new(self)))
	else:
		go_title()
		title.reveal()
	ready_to_play = true


func _on_start_moved(loader: WeakRef) -> void:
	startup.progress((loader.get_ref() as StepLoader).share())


## Menu, gallery, settings and loading screen. They need no map.
func _build_front() -> void:
	title = TitleScreen.new()
	title.play.connect(func() -> void: themes.open(Settings.recent_themes, play_theme))
	title.play_online.connect(open_online)
	title.play_challenge.connect(func() -> void: enter_map(func() -> void:
		start_round(Challenge.seed_for(Challenge.today()), MatchConfig.named(), director.now, [], 0, MatchTheme.of_day(Challenge.today()))
		challenge_day = Challenge.today()))
	title.open_presets.connect(func() -> void: enter_map(_open_workshop))
	title.open_gallery.connect(func() -> void: gallery.open())
	title.open_settings.connect(func() -> void: pause.open(false))
	title.quit.connect(func() -> void: get_tree().quit())
	title.visibility_changed.connect(func() -> void:
		if map_ready and director.phase == MatchDirector.Phase.TITLE:
			_show_world(not title.visible)) # behind the lobby, but not behind the menu's own picture
	_front.add_child(title)
	gallery = GalleryScreen.new()
	gallery.closed.connect(func() -> void: title.back_in_front())
	gallery.play.connect(func() -> void:
		gallery.visible = false
		title.play.emit())
	_front.add_child(gallery)
	online_layer = Control.new() # the lobby and the ranking come here, below the pause menu
	online_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	online_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.add_child(online_layer)
	themes = ThemeChooser.new()
	themes.closed.connect(func() -> void:
		if title.visible:
			title.back_in_front())
	_front.add_child(themes)
	intro = ThemeIntro.new()
	intro.start.connect(func() -> void: director.go())
	intro.back.connect(func() -> void:
		if online.playing:
			_pause()
		else:
			go_title())
	_front.add_child(intro)
	pause = PauseMenu.new()
	pause.visible = false
	pause.resume.connect(_resume)
	pause.restart.connect(func() -> void:
		_resume()
		_again(true))
	pause.quit_to_title.connect(func() -> void:
		_resume()
		online.leave()
		go_title())
	_front.add_child(pause)
	add_child(entries)
	pause.forget_entries.connect(entries.forget)
	entries.gone.connect(pause.entries_gone)
	add_child(ranks)
	pause.forget_rank.connect(ranks.forget)
	ranks.gone.connect(pause.rank_gone)
	loading = LoadingScreen.new()
	loading.back.connect(func() -> void:
		loading.leave()
		go_title())
	loading.retry.connect(func() -> void: enter_map(_then))
	_front.add_child(loading)
	_front.add_child(PerfOverlay.new())
	_front.move_child(startup, -1)


## The one way into the park. Loads it if it is not there yet, then calls `then`.
func enter_map(then: Callable) -> void:
	if loading.busy:
		return
	if map_ready:
		then.call()
		return
	_then = then
	var map := MapInfo.named("")
	var l := StepLoader.new()
	loading.open(map, l)
	title.visible = false
	l.add_files("Loading the scenery", StepLoader.files_in(map.files))
	if map.files != "" and not ResourceLoader.exists(map.files.path_join("park.res")):
		l.add_files("Loading the scenery", [map.files.path_join("park.res")]) # so an empty folder is noticed
	l.add_files("Loading the scenery", [map.scene])
	for clip: String in Sfx.names():
		l.add("Loading the sounds", Sfx.prepare.bind(clip))
	var next := (load(map.scene) as PackedScene).instantiate() as EvergreenPark
	next.by_steps = true
	l.add("Preparing the light", func() -> void:
		world = Node3D.new()
		world.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(world)
		world.add_child(next)
		park = next)
	for s: Array in next.steps():
		l.add(s[0], s[1])
	l.add("Placing the animals", func() -> void:
		wildlife = Wildlife.new()
		world.add_child(wildlife)
		wildlife.populate(park))
	l.add("Preparing the camera", _build_world)
	l.add("Preparing the camera", _build_ui)
	if not headless_bot:
		l.add("Drawing the first pictures", _warm_up)
	if not await l.run():
		if park == null:
			next.free()
		_drop_map()
		loading.fail(l.problem)
		return
	map_ready = true
	go_title() # clears what the warm-up has drawn
	then.call()
	loading.leave()


## After a failed attempt nothing half built may stay.
func _drop_map() -> void:
	for n: Node in [world, online] + _ui.get_children() + online_layer.get_children():
		if n:
			n.queue_free()
	world = null
	online = null
	park = null
	map_ready = false
	get_viewport().disable_3d = true


func _build_world() -> void:
	player = PlayerController.new()
	player.park = park.data
	player.stepped.connect(func(surface: String, force: float) -> void: Sfx.step(surface, force))
	world.add_child(player)
	player.place(park.data.spawn, park.data.spawn_yaw)
	camera = HandheldCamera.new()
	world.add_child(camera)
	camera.attach(player)
	_all.assign(park.subjects)
	_all.append_array(wildlife.critters)
	_finder = SubjectFinder.new(player.get_world_3d())
	camera.finder = _finder
	camera.subjects = _all
	capture = PhotoCapture.new()
	world.add_child(capture)
	power_ups = PowerUps.new(self)
	world.add_child(power_ups)
	online = OnlineMatch.new(self)
	add_child(online)


func _build_ui() -> void:
	marks = SubjectMarks.new(self, world)
	_ui.add_child(marks)
	finder_view = Viewfinder.new()
	finder_view.camera = camera
	interference = Interference.new(finder_view)
	_ui.add_child(interference)
	_ui.add_child(finder_view) # above the static, so the recovery dial can be read
	hud = Hud.new()
	hud.camera = camera
	_ui.add_child(hud)
	power_ups.changed.connect(func() -> void: hud.show_power_ups(power_ups))
	roll = PhotoRollView.new()
	_ui.add_child(roll)
	_count = UiKit.label("", 150, 780)
	_count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	_count.add_theme_constant_override("shadow_offset_y", 4)
	_ui.add_child(_count)
	editor = EditScreen.new()
	editor.submit_pressed.connect(submit)
	editor.pause_wanted.connect(_pause)
	editor.workshop_closed.connect(func() -> void:
		editor.close()
		go_title())
	_ui.add_child(editor)
	results = ResultsScreen.new()
	results.again.connect(_again)
	results.quit_to_title.connect(func() -> void:
		online.leave()
		go_title())
	results.to_ranking.connect(func() -> void: online.open_board())
	_ui.add_child(results)
	online.build(online_layer)


## Draws every material and the capture pass once behind the loading cover, because WebGL
## compiles shaders on first use and that would otherwise stall the first photo.
func _warm_up() -> void:
	_show_world(true)
	var ring := SubjectMarks.make_ring()
	world.add_child(ring)
	ring.global_position = player.global_position
	interference.start(60.0)
	for yaw: float in [0.0, 1.6, 3.1, 4.7]:
		player.yaw = yaw
		await RenderingServer.frame_post_draw
	player.yaw = park.data.spawn_yaw
	camera.raised = true
	camera.amount = 1.0
	await RenderingServer.frame_post_draw
	ring.queue_free()
	interference.stop()
	var photo := Photo.new()
	await _develop(photo, camera.pose())
	camera.raised = false
	camera.amount = 0.0
	editor.open(EditSession.new([photo, null, null, null, null] as Array[Photo]), ObjectiveGenerator.generate(1, park.data.spawn, _all))
	for i in 2:
		await RenderingServer.frame_post_draw
	editor.close()


# --- phases ---------------------------------------------------------------------------------

## The park is not drawn behind the editor and the review, so a slow device spends everything on
## the picture being edited.
func _show_world(on: bool) -> void:
	get_viewport().disable_3d = not on
	world.process_mode = Node.PROCESS_MODE_PAUSABLE if on else Node.PROCESS_MODE_DISABLED


func go_title() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	challenge_day = ""
	if not map_ready:
		title.visible = true
		return
	player.active = false
	camera.reset()
	_title_angle = 0.0
	director.enter(MatchDirector.Phase.TITLE)
	_show_world(not title.visible)


## A round alone, about the theme with this name or, without one, about any.
func play_theme(id: String) -> void:
	enter_map(func() -> void: start_round(randi(), MatchConfig.named(), director.now, [], 0, _theme(id)))


func _theme(id: String) -> MatchTheme:
	var t := MatchTheme.named(id)
	return t if t else MatchTheme.pick(Settings.recent_themes, RandomNumberGenerator.new())


## Another round: the same one, whose theme needs no second reading, or a new one with a theme of
## its own. A repeated challenge stays the challenge.
func _again(same: bool) -> void:
	var day := challenge_day if same else ""
	start_round(round_state.seed_value if same else randi(), MatchConfig.named(), director.now, [], 0, round_state.theme if same else _theme(""), not same)
	challenge_day = day


## `at` is when the countdown starts, on the director's clock. Online that is the server's moment.
## `shared` are the objectives that the server drew for everybody, `place` is this player's. With a
## theme the objectives come from its list, and with `reading` it is shown first.
func start_round(seed_value: int, config := MatchConfig.named(), at := director.now, shared: Array[String] = [], place := 0, theme: MatchTheme = null, reading := true) -> void:
	challenge_day = ""
	round_state = PhotoRound.new()
	round_state.seed_value = seed_value
	round_state.theme = theme
	if theme:
		Settings.played_theme(theme.id)
	_show_world(true)
	wildlife.use(config)
	wildlife.clock = 0.0
	wildlife.settle() # objectives depend on where animals start, so all devices look at the same moment
	sets = ObjectiveGenerator.sets(seed_value, park.data.spawn, _all, config, shared, theme) if not shared.is_empty() else []
	round_state.objectives = ObjectiveGenerator.generate(seed_value, park.data.spawn, _all, config, theme) if sets.is_empty() else sets[place]
	contest = Contest.new(config)
	_refused.clear()
	marks.clear()
	player.active = false
	player.place(park.data.spawn, park.data.spawn_yaw)
	camera.reset()
	power_ups.start(seed_value, config)
	hud.show_objectives(round_state.objectives, theme.title if theme else "")
	hud.update_round(round_state)
	hud.clear_photo()
	hud.set_time(config.photo_seconds, config.photo_seconds)
	Sfx.start_ambience()
	director.start_round(config, at, theme != null and reading and at >= director.now) # who comes back late has no time to read


func _on_phase(phase: MatchDirector.Phase) -> void:
	title.visible = phase == MatchDirector.Phase.TITLE
	camera.stowed = title.visible
	results.visible = phase == MatchDirector.Phase.REVIEW
	results.match_button("", true)
	if pause.visible and phase not in [MatchDirector.Phase.THEME, MatchDirector.Phase.COUNTDOWN, MatchDirector.Phase.PHOTOGRAPHY] and online.playing:
		pause.visible = false # the match went on without this menu
	if phase not in [MatchDirector.Phase.EDITING, MatchDirector.Phase.SUBMITTED]:
		editor.close()
	hud.visible = phase in [MatchDirector.Phase.COUNTDOWN, MatchDirector.Phase.PHOTOGRAPHY]
	finder_view.modulate.a = 1.0 if hud.visible else 0.0
	_count.visible = phase == MatchDirector.Phase.COUNTDOWN
	intro.visible = false
	roll.visible = false
	if phase not in [MatchDirector.Phase.COUNTDOWN, MatchDirector.Phase.PHOTOGRAPHY]:
		power_ups.clear()
		interference.stop()
		_jammed = false
	match phase:
		MatchDirector.Phase.THEME:
			_show_world(false)
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			intro.open(round_state.theme, round_state.objectives, director.config, not online.playing)
		MatchDirector.Phase.COUNTDOWN:
			_show_world(true)
			if not pause.visible:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if unattended else Input.MOUSE_MODE_CAPTURED
			_had_mouse = false
		MatchDirector.Phase.PHOTOGRAPHY:
			player.active = not pause.visible
			Sfx.play("go", -5.0)
		MatchDirector.Phase.EDITING:
			player.active = false
			camera.set_raised(false, true)
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			Sfx.play("time_up", -4.0)
			_begin_editing()
		MatchDirector.Phase.SUBMITTED:
			if not editor.visible: # the window was hidden all along, so the editor never opened
				_open_editor()
			if not editor.session.locked: # time ran out: nothing is lost
				editor.session.submit(0.0)
			editor.show_submitted()
			_scoring = RoundScore.new(round_state.selection(), round_state.objectives, editor.session.time_left)
		MatchDirector.Phase.REVIEW:
			_scoring.step(100000) # whatever a slow device has not counted yet
			results.open(round_state, _scoring, editor.session.time_left, player.distance_run, Settings.record_round(_scoring.total))
			if challenge_day != "":
				Challenge.record(challenge_day, _scoring.total)
			_keep_photos()


## The finished photos go into the player's own album, one at a time so the results stay smooth.
func _keep_photos() -> void:
	var photos := round_state.selection()
	var points := _scoring.scores
	var asked := round_state.objectives
	for i in photos.size():
		if photos[i] and photos[i].image:
			await get_tree().create_timer(0.4).timeout
			Album.keep(photos[i].image, photos[i].edit, {"objective": asked[i].title, "score": points[i].total if points[i] else 0})


func _begin_editing() -> void:
	while _exposing: # a photo taken in the last instant still counts
		await get_tree().process_frame
	if director.phase == MatchDirector.Phase.EDITING:
		_open_editor()


func _open_editor() -> void:
	_show_world(false)
	editor.open(EditSession.new(round_state.selection()), round_state.objectives, director.config)
	Sfx.start_music()


func open_online(code := "") -> void:
	ranks.look()
	enter_map(func() -> void:
		title.visible = false
		online.lobby.open({}, "", code)
		online.lobby.show_rank(ranks.profile))


## The player sends in their photos before the clock runs out.
func submit() -> void:
	if director.phase == MatchDirector.Phase.EDITING and not editor.session.locked:
		editor.session.submit(director.left())
		director.enter(MatchDirector.Phase.SUBMITTED, RoundRules.SUBMITTED_SECONDS)


## Five fixed views of the park to try presets on. None of them can walk away.
func _open_workshop() -> void:
	title.visible = false
	if _samples.is_empty():
		for v: Array in [[-22.0, 24.0, "gazebo", 1.0], [2.0, -28.0, "bridge", 1.0], [-3.4, 29.2, "dock", 1.0], [51.0, 6.0, "fountain", 1.0], [-50.0, 25.0, "stones", 1.0]]:
			var at := Vector3(v[0], park.data.height_at(v[0], v[1]) + PlayerController.STAND_EYE, v[1])
			var target := park.data.spawn
			for s in _all:
				if s.kind == v[2]:
					target = s.global_position
					break
			var pose := Framing.Pose.new()
			pose.xform = Transform3D(Basis.IDENTITY, at).looking_at(target, Vector3.UP)
			pose.zoom = v[3]
			pose.focus = at.distance_to(target)
			var photo := Photo.new()
			photo.number = _samples.size() + 1
			await _develop(photo, pose)
			_samples.append(photo)
	_show_world(false)
	editor.open_workshop(_samples)


func _on_second(left: int) -> void:
	if director.phase == MatchDirector.Phase.COUNTDOWN and left > 0:
		_count.text = str(left) if left <= 3 else "Ready?"
		if left <= 3:
			Sfx.play("count", -4.0)
	elif director.phase not in [MatchDirector.Phase.PHOTOGRAPHY, MatchDirector.Phase.EDITING]:
		return
	elif left in MatchConfig.notices(director.full()):
		Sfx.play("notice", -7.0)
		if director.phase == MatchDirector.Phase.PHOTOGRAPHY:
			hud.toast("1 minute left" if left == 60 else "%d seconds left" % left, true)
	elif left <= 10 and left > 0:
		Sfx.play("tick", -12.0 if left > 5 else -5.0, 1.0 if left > 5 else 1.0 + (5 - left) * 0.06)


# --- input ----------------------------------------------------------------------------------

func _playing() -> bool:
	return map_ready and director.phase in [MatchDirector.Phase.COUNTDOWN, MatchDirector.Phase.PHOTOGRAPHY] and not pause.visible


func _unhandled_input(event: InputEvent) -> void:
	if not _playing():
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseButton and event.pressed and not captured:
		# Browsers refuse to hide the mouse right after Esc, so any click asks again.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and (captured or OS.has_feature("web")):
		var rel: Vector2 = (event as InputEventMouseMotion).screen_relative
		if not camera.takes_mouse(rel):
			player.look(rel, lerpf(1.0, camera.zoom * 1.25, camera.amount))
		return
	if event.is_action_pressed("pause"):
		_pause()
	elif event.is_action_pressed("photo_roll"):
		roll.open(round_state)
		player.act(Gait.State.INTERACTING, INF)
	elif event.is_action_released("photo_roll"):
		roll.visible = false
		player.act(Gait.State.INTERACTING, 0.0)
	elif director.phase != MatchDirector.Phase.PHOTOGRAPHY:
		return
	elif event.is_action_pressed("shutter") and not event.is_echo():
		if camera.raised and camera.targeting:
			online.flash_player()
		elif camera.raised:
			shoot()
		else:
			hud.toast("Raise the camera first", false)
	elif event.is_action_pressed("use_1") and not event.is_echo():
		power_ups.use(0)
	elif event.is_action_pressed("use_2") and not event.is_echo():
		power_ups.use(1)
	elif event.is_action_pressed("target") and online.alone():
		hud.toast("Nobody else is here to disrupt", false)
	elif not camera.handle(event):
		return
	get_viewport().set_input_as_handled()


func _pause() -> void:
	var live := online.playing
	get_tree().paused = not live # nobody can stop the clock for the others
	player.active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.hold_music(not live)
	pause.open(true, live, live and online.is_ranked())


func _resume() -> void:
	pause.visible = false
	if title.visible:
		title.back_in_front()
	if not map_ready:
		return
	get_tree().paused = false
	Sfx.hold_music(false)
	player.active = director.phase == MatchDirector.Phase.PHOTOGRAPHY
	if director.phase in [MatchDirector.Phase.COUNTDOWN, MatchDirector.Phase.PHOTOGRAPHY]:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_had_mouse = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not unattended and director and _playing() and _had_mouse:
		_pause()


# --- photographs ----------------------------------------------------------------------------

## What a photo from here would show, for checking other players' photos.
func look_from(pose: Framing.Pose) -> Array[Dictionary]:
	return _finder.look(pose, _all)


## Nothing solid between two points?
func clear_line(from: Vector3, to: Vector3) -> bool:
	return player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 3, [player.get_rid()])).is_empty()


func _develop(photo: Photo, pose: Framing.Pose) -> void:
	photo.pose = pose
	wildlife.hold(photo.taken_at + director.config.countdown) # the picture is drawn a frame after the shutter
	photo.image = await capture.expose(pose)
	wildlife.release()
	photo.image.generate_mipmaps() # small versions for the filmstrip, without shimmer
	photo.small = PhotoReader.shrink(photo.image)
	photo.texture = ImageTexture.create_from_image(photo.image)


## Only the small copy that is judged, of a photo that was taken without drawing it: a bot's.
func develop_small(photo: Photo) -> void:
	if headless_bot:
		photo.small = _stand_in()
		return
	wildlife.hold(photo.taken_at + director.config.countdown)
	photo.small = PhotoReader.shrink(await capture.expose(photo.pose))
	wildlife.release()


## For tests without a renderer: not a photo, but something with light and detail in it.
func _stand_in() -> Image:
	var bytes := PackedByteArray()
	for y in PhotoReader.SMALL.y:
		for x in PhotoReader.SMALL.x:
			for c in 3:
				bytes.append(int(128.0 + 70.0 * sin(x * 0.21 + c) * cos(y * 0.17) + (x * 7 + y * 13) % 23))
	return Image.create_from_data(PhotoReader.SMALL.x, PhotoReader.SMALL.y, false, Image.FORMAT_RGB8, bytes)


## Draws somebody's photo again from its recipe, unedited. Not while a round is being photographed.
func redraw(recipe: PhotoRecipe) -> Image:
	wildlife.use(MatchConfig.named(recipe.mode))
	wildlife.hold(recipe.at)
	var image := await capture.expose(recipe.pose)
	wildlife.release()
	wildlife.use(director.config)
	return image


func shoot() -> void:
	if _exposing or director.now < _next_shot:
		return
	_next_shot = director.now + SHUTTER_GAP
	var photo := photo_here()
	if not may_take(photo):
		return
	_exposing = true
	player.act(Gait.State.PHOTOGRAPHING, SHUTTER_GAP)
	Sfx.play("shutter", -1.0)
	finder_view.close_shutter()
	hud.update_round(round_state)
	await _develop(photo, photo.pose)
	finder_view.open_shutter()
	camera.kick()
	_exposing = false
	file_photo(photo)


## What a photo from here and now would show, before it is developed.
func photo_here() -> Photo:
	wildlife.clock = director.since_start()
	wildlife.settle()
	var photo := Photo.new()
	photo.pose = camera.pose()
	photo.taken_at = director.since_start() - director.config.countdown
	photo.look = PowerUps.PRISM.duplicate() if power_ups.is_on("prism_filter") else {}
	photo.sightings = _finder.look(photo.pose, _all)
	return photo


## Before the shutter: is there a camera use left, and is the subject within reach? A photo that
## is refused here costs nothing. One that is allowed has used the camera and names the subject it
## takes from the others.
func may_take(photo: Photo) -> bool:
	if online.jammed_left() > 0.0:
		Sfx.play("empty")
		hud.toast("Camera disrupted. Back in %d s" % ceili(online.jammed_left()), false)
		return false
	if round_state.uses_left <= 0:
		Sfx.play("empty")
		hud.toast("No camera uses left", false)
		return false
	var now := director.since_start()
	var a := round_state.aim(photo, park.data, func(id: String) -> bool: return contest.is_free(id, now))
	if a.busy != "":
		Sfx.play("empty")
		hud.toast(unavailable(a.busy), false)
		_refused[a.busy] = true
		return false
	photo.claim = a.claim
	photo.waiting = a.claim != "" and online.playing
	return round_state.use_camera()


func unavailable(id: String) -> String:
	var s := ceili(contest.left(id, director.since_start()))
	return "%s unavailable. Try again in %d second%s" % [_kind(id), s, "" if s == 1 else "s"]


func _kind(id: String) -> String:
	return id.get_slice("_", 0).capitalize()


func subject(id: String) -> PhotoSubject:
	for s in _all:
		if s.id == id:
			return s
	return null


## Another player has photographed a contested subject. Only whoever stands near hears of it.
func subject_taken(id: String, by: String) -> void:
	if _far_from(id) < SubjectMarks.DIAL_RANGE:
		Sfx.play("closed", -6.0)
		hud.toast("%s photographed this %s" % [by, _kind(id).to_lower()], false)


func subject_free(id: String) -> void:
	if _far_from(id) < SubjectMarks.DIAL_RANGE:
		Sfx.play("open", -6.0)
	if _refused.erase(id):
		hud.toast("%s available again" % _kind(id), true)


func _far_from(id: String) -> float:
	var s := subject(id)
	return s.global_position.distance_to(player.global_position) if s else INF


func file_photo(photo: Photo) -> void:
	var result := round_state.file(photo, park.data)
	online.photo_taken(photo)
	hud.update_round(round_state)
	if photo.texture:
		hud.set_photo(photo.texture)
	if photo.waiting:
		if not online.net.online:
			hud.toast("No connection. This photo is checked when it is back", false)
		return # the server answers within a moment, see photo_counts() and photo_lost()
	if result.objective >= 0:
		Sfx.play("objective", -4.0)
		hud.toast("Photo replaced" if result.retake else "Objective complete", true)
	else:
		Sfx.play("focus_miss", -6.0)
		hud.toast(result.message, false)


## The server has given the subject to this player.
func photo_counts(number: int) -> void:
	for p in round_state.photos:
		if p.number == number and p.waiting:
			p.waiting = false
			hud.update_round(round_state)
			if hud.visible:
				Sfx.play("shared", -4.0)
				hud.toast("Shared objective complete", true)


## Somebody else was faster: the photo is gone and its camera use is back.
func photo_lost(number: int, by: String) -> void:
	_give_back(number, "%s was faster. Your camera use is back" % by)


func photo_refused(number: int, why: String) -> void:
	var gone := _give_back(number, "That photo did not count (%s). Your camera use is back" % why)
	if gone and gone.claim != "" and contest.by(gone.claim) == online.net.slot:
		contest.forget(gone.claim)


func _give_back(number: int, reason: String) -> Photo:
	var gone := round_state.undo(number, park.data)
	if gone == null:
		return null
	hud.update_round(round_state)
	if hud.visible:
		Sfx.play("focus_miss", -4.0)
		hud.toast(reason, false)
	if director.phase == MatchDirector.Phase.EDITING and editor.visible and editor.session:
		editor.open(EditSession.carry_on(round_state.selection(), editor.session), round_state.objectives, director.config)
	return gone


## What the viewfinder says about the subject in frame right now.
func _look() -> void:
	if camera.targeting:
		finder_view.sighting = online.aim() if online.charge() >= 1.0 else {}
		finder_view.hint = finder_view.sighting.get("why", "")
		finder_view.wanted = finder_view.hint == ""
		return
	var pose := camera.pose()
	var seen := _finder.look(pose, _all)
	finder_view.sighting = {}
	finder_view.wanted = false
	finder_view.hint = ""
	if camera.powered and camera.focus_mode == HandheldCamera.Focus.AUTO and not seen.is_empty() and seen[0].sharp < 0.8:
		camera.autofocus()
	var now := director.since_start()
	for s in seen: # the best one that would count; otherwise the most prominent one that is wanted
		for o in round_state.objectives:
			if o.done() or not o.accepts(s.kind):
				continue
			var busy: bool = o.contested and s.issue == "" and not contest.is_free(s.id, now)
			var hint := "Unavailable for %d s" % ceili(contest.left(s.id, now)) if busy else o.judge(s, pose, park.data, seen)
			if hint == "" or finder_view.sighting.is_empty():
				finder_view.sighting = s
				finder_view.wanted = not busy
				finder_view.hint = "Out of focus, press R" if hint == "" and s.sharp < 0.35 else hint
			if hint == "":
				return
	if not finder_view.sighting.is_empty():
		return
	if not seen.is_empty() and seen[0].issue == "":
		finder_view.sighting = seen[0]


func _process(delta: float) -> void:
	if not map_ready:
		return
	if online.lobby.visible:
		online.lobby.tick(online.net.server_time())
	if director.phase in [MatchDirector.Phase.COUNTDOWN, MatchDirector.Phase.PHOTOGRAPHY]:
		if not wildlife.held:
			wildlife.clock = director.since_start() # below zero before an online countdown begins
	match director.phase:
		MatchDirector.Phase.TITLE:
			_title_angle += delta
			player.yaw = park.data.spawn_yaw + sin(_title_angle * 0.09) * 0.10 - 0.02
			player.pitch = 0.015
		MatchDirector.Phase.THEME:
			intro.tick(director.left())
		MatchDirector.Phase.PHOTOGRAPHY:
			hud.set_time(director.left(), director.full())
			var jammed := online.jammed_left()
			hud.show_status(jammed, online.safe_left())
			finder_view.jammed = jammed / director.config.flash_seconds
			finder_view.charge = online.charge()
			finder_view.ready_in = online.rest_left()
			if _jammed and jammed <= 0.0:
				Sfx.play("ready", -5.0)
				hud.toast("Camera restored", true)
			_jammed = jammed > 0.0
			if camera.raised and director.now >= _next_look:
				_next_look = director.now + LOOK_EVERY
				_look()
			elif camera.raised and not camera.targeting and finder_view.sighting.has("subject"):
				# Between full looks, keep the marker on a moving subject.
				var s: PhotoSubject = finder_view.sighting.subject
				finder_view.sighting.merge(Framing.measure(camera.pose(), s.global_transform, s.half), true)
		MatchDirector.Phase.EDITING:
			if editor.visible and editor.session:
				editor.set_time(director.left())
		MatchDirector.Phase.SUBMITTED: # the photos are locked, so counting can begin
			var until := Time.get_ticks_usec() + 8000
			while Time.get_ticks_usec() < until and not _scoring.step(2):
				pass
	# A browser releases the mouse on Esc without telling the game, so losing it means pause.
	if _playing() and not unattended:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_had_mouse = true
		elif _had_mouse:
			_had_mouse = false
			_pause()
