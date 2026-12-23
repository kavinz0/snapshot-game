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
var round_state: PhotoRound

var hud: Hud
var finder_view: Viewfinder
var title: TitleScreen
var pause: PauseMenu
var sheet: ContactSheet
var roll: PhotoRollView
var ready_to_play := false
var headless_bot := false ## tests run without a renderer, so nothing is drawn or captured

var _world: Node3D
var _ui: CanvasLayer
var _count: Label
var _finder: SubjectFinder
var _all: Array[PhotoSubject] = []
var _next_look := 0.0
var _next_shot := 0.0
var _exposing := false
var _title_angle := 0.0
var _had_mouse := false


func _ready() -> void:
	var loading := UiKit.label("Loading the park", 18, 560, UiKit.MUTED)
	loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui = CanvasLayer.new()
	add_child(_ui)
	var cover := ColorRect.new()
	cover.color = UiKit.INK
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.add_child(loading)
	_ui.add_child(cover)
	for i in 2:
		await get_tree().process_frame

	_build_world()
	_build_ui()
	_ui.move_child(cover, -1)
	if not headless_bot:
		await _warm_up()
	cover.queue_free()
	ready_to_play = true
	_go_title()
	if PerfTest.requested():
		add_child(PerfTest.new(self))


func _build_world() -> void:
	_world = Node3D.new()
	_world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world)
	park = load("res://scenes/environment/evergreen_park.tscn").instantiate()
	_world.add_child(park)
	wildlife = Wildlife.new()
	_world.add_child(wildlife)
	wildlife.populate(park)
	player = PlayerController.new()
	_world.add_child(player)
	player.place(park.data.spawn, park.data.spawn_yaw)
	camera = HandheldCamera.new()
	_world.add_child(camera)
	camera.attach(player)
	_all.assign(park.subjects)
	_all.append_array(wildlife.critters)
	_finder = SubjectFinder.new(player.get_world_3d())
	camera.finder = _finder
	camera.subjects = _all
	capture = PhotoCapture.new()
	_world.add_child(capture)
	director = MatchDirector.new()
	director.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(director)
	director.phase_changed.connect(_on_phase)
	director.second_passed.connect(_on_second)


func _build_ui() -> void:
	finder_view = Viewfinder.new()
	finder_view.camera = camera
	_ui.add_child(finder_view)
	hud = Hud.new()
	hud.camera = camera
	_ui.add_child(hud)
	roll = PhotoRollView.new()
	_ui.add_child(roll)
	_count = UiKit.label("", 150, 780)
	_count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	_count.add_theme_constant_override("shadow_offset_y", 4)
	_ui.add_child(_count)
	sheet = ContactSheet.new()
	sheet.again.connect(func(same: bool) -> void: start_round(round_state.seed_value if same else randi()))
	sheet.quit_to_title.connect(_go_title)
	_ui.add_child(sheet)
	title = TitleScreen.new()
	title.play.connect(func() -> void: start_round(randi()))
	title.open_settings.connect(func() -> void: pause.open(false))
	_ui.add_child(title)
	pause = PauseMenu.new()
	pause.visible = false
	pause.resume.connect(_resume)
	pause.restart.connect(func() -> void:
		_resume()
		start_round(round_state.seed_value))
	pause.quit_to_title.connect(func() -> void:
		_resume()
		_go_title())
	_ui.add_child(pause)
	_ui.add_child(PerfOverlay.new())


## Draws every material and the capture pass once behind the loading cover, because WebGL
## compiles shaders on first use and that would otherwise stall the first photo.
func _warm_up() -> void:
	for yaw: float in [0.0, 1.6, 3.1, 4.7]:
		player.yaw = yaw
		await RenderingServer.frame_post_draw
	player.yaw = park.data.spawn_yaw
	camera.raised = true
	camera.amount = 1.0
	await RenderingServer.frame_post_draw
	await capture.expose(camera.pose())
	camera.raised = false
	camera.amount = 0.0
	await get_tree().process_frame


# --- phases ---------------------------------------------------------------------------------

func _go_title() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.active = false
	camera.reset()
	_title_angle = 0.0
	director.enter(MatchDirector.Phase.TITLE)


func start_round(seed_value: int) -> void:
	round_state = PhotoRound.new()
	round_state.seed_value = seed_value
	round_state.objectives = ObjectiveGenerator.generate(seed_value, park.data.spawn, _all)
	wildlife.clock = 0.0
	player.active = false
	player.place(park.data.spawn, park.data.spawn_yaw)
	camera.reset()
	hud.show_objectives(round_state.objectives)
	hud.update_round(round_state)
	hud.clear_photo()
	hud.set_time(RoundRules.PHOTO_SECONDS)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_had_mouse = false
	Sfx.start_ambience()
	director.start_round()


func _on_phase(phase: MatchDirector.Phase) -> void:
	title.visible = phase == MatchDirector.Phase.TITLE
	camera.stowed = title.visible
	sheet.visible = phase == MatchDirector.Phase.REVIEW
	hud.visible = phase in [MatchDirector.Phase.COUNTDOWN, MatchDirector.Phase.PHOTOGRAPHY]
	finder_view.modulate.a = 1.0 if hud.visible else 0.0
	_count.visible = phase == MatchDirector.Phase.COUNTDOWN
	roll.visible = false
	match phase:
		MatchDirector.Phase.PHOTOGRAPHY:
			player.active = true
			Sfx.play("go", -5.0)
		MatchDirector.Phase.REVIEW:
			player.active = false
			camera.set_raised(false, true)
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			Sfx.play("time_up", -4.0)
			sheet.open(round_state)


func _on_second(left: int) -> void:
	if director.phase == MatchDirector.Phase.COUNTDOWN and left > 0:
		_count.text = str(left)
		Sfx.play("count", -4.0)
	elif director.phase == MatchDirector.Phase.PHOTOGRAPHY and left <= 10 and left > 0:
		Sfx.play("tick", -12.0 if left > 5 else -5.0, 1.0 if left > 5 else 1.0 + (5 - left) * 0.06)


# --- input ----------------------------------------------------------------------------------

func _playing() -> bool:
	return ready_to_play and director.phase in [MatchDirector.Phase.COUNTDOWN, MatchDirector.Phase.PHOTOGRAPHY] and not get_tree().paused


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
	elif event.is_action_released("photo_roll"):
		roll.visible = false
	elif director.phase != MatchDirector.Phase.PHOTOGRAPHY:
		return
	elif event.is_action_pressed("shutter") and not event.is_echo():
		if camera.raised:
			shoot()
		else:
			hud.toast("Raise the camera first", false)
	elif not camera.handle(event):
		return
	get_viewport().set_input_as_handled()


func _pause() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pause.open(true)


func _resume() -> void:
	pause.visible = false
	get_tree().paused = false
	if director.phase in [MatchDirector.Phase.COUNTDOWN, MatchDirector.Phase.PHOTOGRAPHY]:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_had_mouse = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and director and _playing() and _had_mouse:
		_pause()


# --- photographs ----------------------------------------------------------------------------

func shoot() -> void:
	if _exposing or director.now < _next_shot:
		return
	if not round_state.use_camera():
		Sfx.play("empty")
		hud.toast("No camera uses left", false)
		return
	_exposing = true
	_next_shot = director.now + SHUTTER_GAP
	wildlife.settle()
	var photo := Photo.new()
	photo.pose = camera.pose()
	photo.taken_at = RoundRules.PHOTO_SECONDS - director.left()
	photo.sightings = _finder.look(photo.pose, _all)
	Sfx.play("shutter", -1.0)
	finder_view.close_shutter()
	hud.update_round(round_state)
	photo.image = await capture.expose(photo.pose)
	photo.texture = ImageTexture.create_from_image(photo.image)
	finder_view.open_shutter()
	camera.kick()
	_exposing = false
	var result := round_state.file(photo, park.data.is_water)
	hud.update_round(round_state)
	hud.set_photo(photo.texture)
	if result.objective >= 0:
		Sfx.play("objective", -4.0)
		hud.toast("Photo replaced" if result.retake else "Objective complete", true)
	else:
		Sfx.play("focus_miss", -6.0)
		hud.toast(result.message, false)


## What the viewfinder says about the subject in frame right now.
func _look() -> void:
	var pose := camera.pose()
	var seen := _finder.look(pose, _all)
	finder_view.sighting = {}
	finder_view.wanted = false
	finder_view.hint = ""
	for s in seen:
		for o in round_state.objectives:
			if not o.done() and o.accepts(s.kind):
				finder_view.sighting = s
				finder_view.wanted = true
				finder_view.hint = o.judge(s, pose, park.data.is_water)
				if finder_view.hint == "" and s.sharp < 0.35:
					finder_view.hint = "Out of focus, press R"
				return
	if not seen.is_empty() and seen[0].issue == "":
		finder_view.sighting = seen[0]


func _process(delta: float) -> void:
	if not ready_to_play:
		return
	match director.phase:
		MatchDirector.Phase.TITLE:
			_title_angle += delta
			player.yaw = park.data.spawn_yaw + sin(_title_angle * 0.09) * 0.10 - 0.02
			player.pitch = 0.015
		MatchDirector.Phase.PHOTOGRAPHY:
			hud.set_time(director.left())
			if camera.raised and director.now >= _next_look:
				_next_look = director.now + LOOK_EVERY
				_look()
			elif camera.raised and not finder_view.sighting.is_empty():
				# Between full looks, keep the marker on a moving subject.
				var s: PhotoSubject = finder_view.sighting.subject
				finder_view.sighting.merge(Framing.measure(camera.pose(), s.global_transform, s.half), true)
	# A browser releases the mouse on Esc without telling the game, so losing it means pause.
	if _playing():
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_had_mouse = true
		elif _had_mouse:
			_had_mouse = false
			_pause()
