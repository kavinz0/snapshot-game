extends Node
## Renders photos through the real develop shader and measures the pixels, so "the slider works"
## is a fact about the picture. Needs a GPU:  tools/gd.sh 40 res://tests/shader_test.tscn

const W := 960
const H := 540

var _failed := 0
var _view := SubViewport.new()
var _photo_view := PhotoView.new()
var _photo := Photo.new()


func check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failed += 1


func _ready() -> void:
	add_child(preload("res://scripts/dev/hidden_window.gd").new())
	Settings.use_scratch()
	_view.size = Vector2i(W, H)
	_view.transparent_bg = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_photo_view.cover = false
	_photo_view.corner = 0.0
	_photo_view.size = Vector2(W, H)
	_view.add_child(_photo_view)
	_photo.number = 3
	_photo.image = _picture()
	_photo.image.generate_mipmaps()
	_photo.texture = ImageTexture.create_from_image(_photo.image)
	await _run()
	print("[shader] %d failed" % _failed)
	get_tree().quit(1 if _failed else 0)


## Left third dark, middle grey, right bright, with colour, fine texture, and a marker per corner.
func _picture() -> Image:
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	for y in H:
		for x in W:
			var l := [0.12, 0.48, 0.86][x * 3 / W] as float
			var fine := 0.03 if (x / 3 + y / 3) % 2 == 0 else -0.03
			img.set_pixel(x, y, Color(l * 1.08 + fine, l + fine, l * 0.86 + fine))
	for m: Array in [[0, 0, Color.RED], [W - 60, 0, Color.GREEN], [0, H - 60, Color.BLUE], [W - 60, H - 60, Color.YELLOW]]:
		img.fill_rect(Rect2i(m[0], m[1], 60, 60), m[2])
	return img


func _develop(e: PhotoEdit, size := Vector2i(W, H)) -> Image:
	_view.size = size
	_photo_view.size = size
	_photo_view.show_photo(_photo, e)
	for i in 2:
		await RenderingServer.frame_post_draw
	var img := _view.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


func _with(id: String, v: float) -> PhotoEdit:
	var e := PhotoEdit.new()
	e.adjust(id, v)
	return e


## Averages over a part of the picture (0 dark, 1 grey, 2 bright): brightness, spread, warmth...
func _measure(img: Image, third: int, middle := true) -> Dictionary:
	var sum := Vector3.ZERO
	var l2 := 0.0
	var n := 0
	var chroma := 0.0
	var detail := 0.0
	for y in range(200 if middle else 70, 340 if middle else 130, 1):
		for x in range(third * W / 3 + 100, third * W / 3 + 220, 1):
			var c := img.get_pixel(x, y)
			var r := img.get_pixel(x + 3, y)
			sum += Vector3(c.r, c.g, c.b)
			l2 += c.get_luminance() * c.get_luminance()
			chroma += maxf(maxf(c.r, c.g), c.b) - minf(minf(c.r, c.g), c.b)
			detail += absf(c.g - r.g)
			n += 1
	sum /= n
	var l := sum.dot(Vector3(0.2126, 0.7152, 0.0722))
	return {"l": l, "warm": sum.x - sum.z, "green": sum.y - (sum.x + sum.z) * 0.5, "chroma": chroma / n, "detail": detail / n, "spread": sqrt(maxf(l2 / n - l * l, 0.0))}


func _run() -> void:
	var plain := await _develop(PhotoEdit.new())
	var worst := 0
	var a := plain.get_data()
	var b := _photo.image.duplicate() as Image
	b.clear_mipmaps()
	b.convert(Image.FORMAT_RGBA8)
	var c := b.get_data()
	for i in a.size():
		worst = maxi(worst, absi(a[i] - c[i]))
	check(worst == 0, "untouched photo comes back identical (largest difference %d of 255)" % worst)

	# Every slider: what it changes, in the right direction, growing all the way along.
	var plan := {
		"exposure": [[-2.0, -1.0, 0.0, 1.0, 2.0], func(i: Image) -> float: return _measure(i, 1).l],
		"contrast": [[-100, -50, 0, 50, 100], func(i: Image) -> float: return _measure(i, 2).l - _measure(i, 0).l],
		"highlights": [[-100, -50, 0, 50, 100], func(i: Image) -> float: return _measure(i, 2).l],
		"shadows": [[-100, -50, 0, 50, 100], func(i: Image) -> float: return _measure(i, 0).l],
		"saturation": [[-100, -50, 0, 50, 100], func(i: Image) -> float: return _measure(i, 1).chroma],
		"temperature": [[-100, -50, 0, 50, 100], func(i: Image) -> float: return _measure(i, 1).warm],
		"tint": [[-100, -50, 0, 50, 100], func(i: Image) -> float: return -_measure(i, 1).green],
		"sharpness": [[0, 25, 50, 75, 100], func(i: Image) -> float: return _measure(i, 1).detail],
		"vignette": [[-100, -50, 0, 50, 100], func(i: Image) -> float: return -_measure(i, 0, false).l],
		"grain": [[0, 25, 50, 75, 100], func(i: Image) -> float: return _measure(i, 1).spread],
	}
	for id: String in plan:
		var got := []
		for v: float in plan[id][0]:
			got.append(plan[id][1].call(await _develop(_with(id, v))))
		var rising := true
		for i in range(1, got.size()):
			rising = rising and got[i] > got[i - 1] + 0.002
		check(rising, "%s changes the picture all along its track: %s" % [id, " ".join(got.map(func(g: float) -> String: return "%.3f" % g))])

	var base := [_measure(plain, 0), _measure(plain, 1), _measure(plain, 2)]
	var m := await _develop(_with("shadows", 100))
	check(absf(_measure(m, 2).l - base[2].l) < 0.004, "shadows leave bright areas alone")
	m = await _develop(_with("highlights", -100))
	check(absf(_measure(m, 0).l - base[0].l) < 0.004, "highlights leave dark areas alone")
	m = await _develop(_with("saturation", -100))
	check(_measure(m, 1).chroma < 0.004, "no saturation is black and white")
	m = await _develop(_with("temperature", 60))
	check(absf(_measure(m, 1).l - base[1].l) < 0.03, "temperature changes colour, not brightness (%.3f to %.3f)" % [base[1].l, _measure(m, 1).l])
	m = await _develop(_with("grain", 60))
	check(absf(_measure(m, 1).l - base[1].l) < 0.01, "grain does not brighten the photo")
	var again := await _develop(_with("grain", 60))
	check(m.get_data() == again.get_data(), "grain is the same every time, so a score cannot flicker")

	# Crop and rotation, found by the coloured corners.
	var e := PhotoEdit.new()
	e.set_crop(Rect2(0, 0, 0.5, 0.5))
	m = await _develop(e)
	check(m.get_pixel(40, 40).is_equal_approx(Color.RED) and m.get_pixel(W - 40, 40).g < 0.9 and not m.get_pixel(W - 40, H - 40).is_equal_approx(Color.YELLOW), "cropping to the top left keeps only the red corner")
	e = PhotoEdit.new()
	e.set_angle(20.0)
	m = await _develop(e)
	var clear := 0
	for p: Vector2i in [Vector2i(0, 0), Vector2i(W - 1, 0), Vector2i(0, H - 1), Vector2i(W - 1, H - 1)]:
		clear += 1 if m.get_pixelv(p).a < 0.99 else 0
	check(clear == 0, "a rotated photo has no empty corners")

	# Scoring repeats the shader's sums on the processor. Both must see the same picture.
	var plans := {"plain": {}, "bright": {"exposure": 0.7, "highlights": -40}, "dark": {"exposure": -0.8, "shadows": 60}, "punchy": {"contrast": 60, "saturation": 50}, "flat": {"contrast": -60, "saturation": -40}, "warm": {"temperature": 60, "tint": 20}, "cold": {"temperature": -70, "tint": -30}, "edges": {"vignette": 70}, "white edges": {"vignette": -60}}
	for title: String in plans:
		e = PhotoEdit.new()
		e.set_look(plans[title])
		e.set_angle(6.0 if title in ["warm", "punchy"] else 0.0)
		if title in ["cold", "bright"]:
			e.set_crop(Rect2(0.15, 0.2, 0.7, 0.7))
		var counted := PhotoReader.read(PhotoReader.shrink(_photo.image), e)
		var drawn := await _develop(e)
		drawn.convert(Image.FORMAT_RGB8)
		var seen := PhotoReader.read(PhotoReader.shrink(drawn), PhotoEdit.new())
		var gap := maxf(absf(counted.warmth - seen.warmth), maxf(absf(counted.green - seen.green), absf(counted.colour - seen.colour)))
		gap = maxf(gap, maxf(absf(counted.clipped - seen.clipped), absf(counted.crushed - seen.crushed)) * 0.5)
		if not plans[title].has("vignette"): # light is read before the vignette on purpose
			gap = maxf(gap, maxf(absf(counted.light - seen.light), absf(counted.bright_end - counted.dark_end - seen.bright_end + seen.dark_end) * 0.6))
		check(gap < 0.02, "scoring sees the %s photo as the shader draws it (largest gap %.3f)" % [title, gap])

	# The filmstrip must look like the preview.
	for d: Dictionary in Presets.DEFAULTS:
		e = PhotoEdit.new()
		e.set_look(d.look)
		var large := await _develop(e)
		var small := await _develop(e, Vector2i(112, 63))
		large.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
		small.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
		var x := large.get_pixel(0, 0)
		var y := small.get_pixel(0, 0)
		var off := maxf(maxf(absf(x.r - y.r), absf(x.g - y.g)), absf(x.b - y.b))
		check(off < 0.03, "%s looks the same small and large (difference %.3f)" % [d.name, off])
