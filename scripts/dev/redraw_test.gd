class_name RedrawTest
extends CanvasLayer
## Does another device draw the same photo from its recipe? Draws the photos of data/redraw.json and
## compares them with what the first device drew. Development only.
##   native:  tools/gd.sh 50 -- redraw=<folder>     also saves the pictures
##            tools/gd.sh 50 -- redraw=<folder> write     makes this device the first one
##   browser: open the game with ?redraw; the answer is shown on the page
##   both, and compared pixel by pixel: node tools/redraw_test.mjs

const FILE := "res://data/redraw.json"
const TILES := Vector2i(32, 18)
## Fixed before anything was measured. A part is one of 32 x 18.
const LIMIT := {"average": 2.0, "part": 8.0, "points": 1.0}

## name, where the camera stands (x, z, height above ground or water), what it looks at (a subject
## or a point), zoom, seconds, flash
const VIEWS := [
	["bridge", 2.0, -28.0, 1.6, "bridge", 1.0, 20.0, false],
	["lake", -22.0, 24.0, 1.6, "gazebo", 1.0, 33.0, false],
	["duck", 5.0, 27.0, 1.2, "duck_0", 5.0, 41.5, false],
	["butterfly", 70.0, 4.0, 1.4, "butterfly_1", 2.5, 57.2, false],
	["deer", -48.0, -30.0, 1.6, "deer_0", 2.0, 63.0, false],
	["against the sun", -10.0, 40.0, 1.6, Vector3(0, 9, -60), 1.0, 78.0, false],
	["meadow", 36.0, 25.0, 0.9, Vector3(36, 0.6, 15), 1.0, 12.0, false],
	["far view", 66.0, 46.0, 1.6, Vector3(-20, 4, -20), 1.0, 85.0, false],
	["forest, flash", -45.0, -22.0, 1.6, Vector3(-52, 2, -32), 1.0, 90.0, true],
	["lake, edited", -22.0, 24.0, 1.6, "gazebo", 1.0, 33.0, false, {"exposure": 0.4, "contrast": 30.0, "saturation": 25.0, "shadows": 40.0, "vignette": 30.0}],
	["butterfly, grain", 70.0, 4.0, 1.4, "butterfly_1", 2.5, 57.2, false, {"sharpness": 60.0, "grain": 40.0, "temperature": -30.0}],
]

var main: Main
var report := {}
var _text := UiKit.label("", 16, 520)


func _init(m: Main) -> void:
	main = m


static func _option() -> String:
	if OS.has_feature("web"):
		return "redraw=" if JavaScriptBridge.eval("new URLSearchParams(location.search).has('redraw')", true) else ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("redraw="):
			return a
	return ""


static func requested() -> bool:
	return _option() != ""


func _ready() -> void:
	add_child(preload("res://scripts/dev/hidden_window.gd").new())
	layer = 50
	var back := ColorRect.new()
	back.color = Color(0.04, 0.05, 0.05)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	add_child(_text)
	_text.position = Vector2(40, 30)
	_text.text = "Drawing..."
	Graphics.dynamic_resolution = false
	Graphics.set_profile("performance")
	main._show_world(false)
	var first := "write" in OS.get_cmdline_user_args()
	var rows: Array = [] if first else JSON.parse_string(FileAccess.get_file_as_string(FILE)).photos
	if first:
		for v: Array in VIEWS:
			var r := recipe(main, v)
			if v.size() > 8:
				for id: String in v[8]:
					r.edit.adjust(id, v[8][id])
			rows.append({"name": v[0], "recipe": r.pack()})
	var lines := ["%s   %s" % [RenderingServer.get_video_adapter_name(), OS.get_name()], ""]
	var same := true
	report = {"device": lines[0], "limit": LIMIT, "photos": []}
	for row: Dictionary in rows:
		var before := Time.get_ticks_usec()
		var photo := Photo.new()
		var r := PhotoRecipe.read(row.recipe)
		photo.image = await main.redraw(r)
		var ms := (Time.get_ticks_usec() - before) / 1000.0
		photo.image.generate_mipmaps()
		photo.small = PhotoReader.shrink(photo.image)
		photo.texture = ImageTexture.create_from_image(photo.image)
		photo.edit = r.edit
		photo.number = 1
		main.wildlife.hold(r.at)
		photo.sightings = main.look_from(r.pose)
		main.wildlife.release()
		photo.subject = photo.sightings[0] if not photo.sightings.is_empty() else {}
		var points := RoundScore.of([photo] as Array[Photo], [Objective.new()] as Array[Objective]).scores[0].before_half
		var finished := await _finish(photo)
		var tiles := _tiles(finished)
		if first:
			row.points = points
			row.tiles = Marshalls.raw_to_base64(tiles)
		var d := _apart(tiles, Marshalls.base64_to_raw(row.tiles))
		var ok: bool = d.average <= LIMIT.average and d.part <= LIMIT.part and absf(points - row.points) <= LIMIT.points
		same = same and ok
		report.photos.append({"name": row.name, "average": d.average, "part": d.part, "points": points, "first_points": int(row.points), "ms": ms, "ok": ok})
		lines.append("%s   %-18s  average %.2f   worst part %.1f   points %d (%d)   %d ms" % ["same" if ok else "DIFFERENT", row.name, d.average, d.part, points, row.points, ms])
		_text.text = "\n".join(lines)
		_hand_over(row.name, finished)
	report.same = same
	lines.append_array(["", "This device draws the same photos." if same else "This device draws other photos."])
	_text.text = "\n".join(lines)
	print("[redraw] ", JSON.stringify(report))
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.redrawReport = %s" % JSON.stringify(report), true)
		return
	if first:
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		f.store_string(JSON.stringify({"about": "Written by scripts/dev/redraw_test.gd on %s. Recipes of photos and what they looked like there, as the average colour of 32 x 18 parts." % lines[0], "photos": rows}, "\t", true, true))
	get_tree().quit(0 if same else 1)


## The photo with its edit, as everybody sees it.
func _finish(photo: Photo) -> Image:
	var room := SubViewport.new()
	room.size = Framing.PHOTO_SIZE
	room.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(room)
	var view := PhotoView.new()
	view.cover = false
	view.corner = 0.0
	view.size = Framing.PHOTO_SIZE
	room.add_child(view)
	view.show_photo(photo, photo.edit)
	for i in 2:
		await RenderingServer.frame_post_draw
	var image := room.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	room.queue_free()
	return image


## For the comparison pixel by pixel.
func _hand_over(title: String, image: Image) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(window.redrawPictures ??= {})[%s] = '%s'" % [JSON.stringify(title), Marshalls.raw_to_base64(image.save_png_to_buffer())], true)
	else:
		var folder := _option().get_slice("=", 1)
		DirAccess.make_dir_recursive_absolute(folder)
		image.save_png(folder.path_join(title.replace(", ", "-").replace(" ", "-") + ".png"))


static func _tiles(image: Image) -> PackedByteArray:
	var p := image.get_data()
	var w := image.get_width() / TILES.x
	var h := image.get_height() / TILES.y
	var out := PackedByteArray()
	for ty in TILES.y:
		for tx in TILES.x:
			var sum := [0, 0, 0]
			for y in h:
				var i := ((ty * h + y) * image.get_width() + tx * w) * 3
				for x in w:
					sum[0] += p[i]
					sum[1] += p[i + 1]
					sum[2] += p[i + 2]
					i += 3
			for c: int in sum:
				out.append(roundi(c / float(w * h)))
	return out


static func _apart(a: PackedByteArray, b: PackedByteArray) -> Dictionary:
	var sum := 0.0
	var worst := 0.0
	for i in range(0, a.size(), 3):
		var d := (absi(a[i] - b[i]) + absi(a[i + 1] - b[i + 1]) + absi(a[i + 2] - b[i + 2])) / 3.0
		sum += d
		worst = maxf(worst, d)
	return {"average": sum / (a.size() / 3), "part": worst}


static func recipe(main: Main, v: Array) -> PhotoRecipe:
	var r := PhotoRecipe.new()
	r.mode = "casual"
	r.at = v[6]
	main.wildlife.use(MatchConfig.named(r.mode))
	main.wildlife.clock = r.at
	main.wildlife.settle()
	var at := Vector3(v[1], maxf(main.park.data.height_at(v[1], v[2]), 0.0) + v[3], v[2])
	var target := Vector3.ZERO
	if v[4] is Vector3:
		target = v[4]
	else:
		for s in main._all:
			if s.id == v[4] or s.kind == v[4]:
				target = s.global_position
				break
	r.pose = Framing.Pose.new()
	r.pose.xform = Transform3D(Basis.IDENTITY, at).looking_at(target, Vector3.UP)
	r.pose.zoom = v[5]
	r.pose.focus = at.distance_to(target)
	r.pose.flash = v[7]
	return r


## How far two pictures are apart, out of 255: on average, in the worst of 32 x 18 parts, and the
## strongest single pixel.
static func compare(a: Image, b: Image) -> Dictionary:
	var p := a.get_data()
	var q := b.get_data()
	if p == q:
		return {"average": 0.0, "part": 0.0, "worst": 0}
	var w := a.get_width()
	var parts := PackedInt64Array()
	parts.resize(32 * 18)
	var worst := 0
	var sum := 0
	for y in a.get_height():
		var row := y * 18 / a.get_height() * 32
		for x in w:
			var i := (y * w + x) * 3
			var d := absi(p[i] - q[i]) + absi(p[i + 1] - q[i + 1]) + absi(p[i + 2] - q[i + 2])
			if d > 0:
				sum += d
				parts[row + x * 32 / w] += d
				worst = maxi(worst, maxi(absi(p[i] - q[i]), maxi(absi(p[i + 1] - q[i + 1]), absi(p[i + 2] - q[i + 2]))))
	parts.sort()
	return {"average": sum / float(p.size()), "part": parts[-1] * 32.0 * 18.0 / p.size(), "worst": worst}
