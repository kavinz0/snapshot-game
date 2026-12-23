extends Node
## A photo drawn again from its recipe must be the photo that was taken, whatever the graphics
## profile, the moment or the place of the player. Needs a window:
##   tools/gd.sh 60 res://tests/redraw_test.tscn

const VIEWS := RedrawTest.VIEWS

var main: Main
var _failed := 0


func check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failed += 1


func _ready() -> void:
	add_child(preload("res://scripts/dev/hidden_window.gd").new())
	Settings.use_scratch()
	Graphics.dynamic_resolution = false
	main = load("res://scenes/main/main.tscn").instantiate()
	main.straight_in = true
	add_child(main)
	while not main.ready_to_play:
		await get_tree().process_frame
	main.set_process_unhandled_input(false)
	main.unattended = true
	_packing()
	await _twice()
	await _as_taken()
	print("[redraw] %d failed" % _failed)
	get_tree().quit(1 if _failed else 0)


func _packing() -> void:
	var r := RedrawTest.recipe(main, VIEWS[0])
	r.edit.adjust("exposure", 0.4)
	r.edit.set_angle(3.0)
	var text := JSON.stringify(r.pack(), "", true, true)
	var back := PhotoRecipe.read(JSON.parse_string(text))
	check(back.at == r.at and back.mode == r.mode and back.edit.value("exposure") == 0.4 and back.edit.angle == 3.0 and back.pose.xform.origin.distance_to(r.pose.xform.origin) < 0.0001, "a recipe survives the way over the network")
	check(text.length() < 400, "and is %d bytes long" % text.length())
	var other := r.pack()
	other.park = PhotoRecipe.park() + 1
	check(PhotoRecipe.read(other) == null and PhotoRecipe.read({}) == null and PhotoRecipe.read({"park": PhotoRecipe.park(), "pose": "AAAA"}) == null, "one from another version of the park, or a broken one, is refused")
	r.pose.zoom = Framing.ZOOM_MAX
	var moved := 0
	for i in 500:
		r.pose.xform = Transform3D(Basis.from_euler(Vector3(randf_range(-1.4, 1.4), randf_range(-PI, PI), 0)), Vector3(randf() * 90.0, randf() * 9.0, randf() * 90.0))
		moved += 1 if OnlineMatch.read_pose(OnlineMatch.pack_pose(r.pose)).xform != r.pose.xform else 0
	check(moved == 0, "every direction arrives exactly as it was (%d of 500 did not)" % moved)
	r.pose.xform.basis = Basis.from_scale(Vector3(1, 1, 3))
	check(OnlineMatch.read_pose(OnlineMatch.pack_pose(r.pose)).xform.basis.is_equal_approx(Basis.IDENTITY), "a stretched camera is straightened")
	check(is_equal_approx(OnlineMatch.read_pose(OnlineMatch.pack_pose(r.pose)).zoom, Framing.ZOOM_MAX), "the longest zoom arrives as it was")


## The same recipes on a fast and on a slow device, some seconds apart, with the player elsewhere.
func _twice() -> void:
	var first := {}
	for profile: String in ["quality", "performance"]:
		Graphics.set_profile(profile)
		main.player.place(main.park.data.spawn if profile == "quality" else Vector3(66, 12, 46), 1.0)
		await get_tree().create_timer(1.3).timeout
		for v: Array in VIEWS:
			var image := await main.redraw(PhotoRecipe.read(RedrawTest.recipe(main, v).pack()))
			if not first.has(v[0]):
				first[v[0]] = image
				continue
			var d := RedrawTest.compare(first[v[0]], image)
			check(d.worst <= 1, "%s: the same picture (average %.2f, worst part %.1f, strongest pixel %d of 255)" % [v[0], d.average, d.part, d.worst])


## A photo that is really taken in a round, with everything moving, against its recipe.
func _as_taken() -> void:
	Graphics.set_profile("performance")
	main.start_round(7)
	main.director.enter(MatchDirector.Phase.PHOTOGRAPHY, 600.0)
	main.player.place(Vector3(-7.0, main.park.data.height_at(-7.0, 22.0) + 0.05, 22.0), 0.3)
	main.camera.set_raised(true, true)
	for i in 2:
		main.camera.zoom_goal = 1.0 + i * 2.0
		await get_tree().create_timer(0.7).timeout
		Engine.max_fps = 12 # a slow device: much moves from one picture to the next
		for f in 3:
			await get_tree().process_frame
		await main.shoot()
		Engine.max_fps = 0
		var photo := main.round_state.photos[i]
		main.player.place(main.park.data.spawn, 1.0)
		var again := await main.redraw(PhotoRecipe.read(PhotoRecipe.of(photo, main.director.config).pack()))
		var d := RedrawTest.compare(photo.image, again)
		check(d.worst <= 1, "a photo from a slow device is the same picture again (average %.2f, worst part %.1f, strongest pixel %d of 255)" % [d.average, d.part, d.worst])
		main.player.place(Vector3(-7.0, main.park.data.height_at(-7.0, 22.0) + 0.05, 22.0), 0.3)
