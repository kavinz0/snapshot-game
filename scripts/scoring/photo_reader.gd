class_name PhotoReader
extends RefCounted
## Measures the finished picture: how bright, how colourful, where the detail sits. It repeats the
## sums of shaders/develop.gdshader on the processor, on a small copy of the photo, so the same
## photo and edit always give the same numbers and a server without a graphics card can check them.
## tests/shader_test.gd compares the two, so they cannot drift apart unnoticed.

const SMALL := Vector2i(128, 72) ## the copy that is measured, and all a server needs
const CELLS := 2880 ## points measured across the finished picture, whatever its shape
const BINS := 64

var light := 0.0 ## average brightness, 0..1
var dark_end := 0.0 ## 5% of the picture is darker than this
var bright_end := 0.0 ## 5% is brighter
var clipped := 0.0 ## share so bright that no detail is left
var crushed := 0.0 ## share lost in plain black
var warmth := 0.0 ## red minus blue
var green := 0.0 ## green minus the average of red and blue
var colour := 0.0 ## average strength of colour
var harsh := 0.0 ## share where colour has hit its limit and lost its detail
var variety := 0.0 ## how much colour differs across the picture
var weight := Vector2(0.5, 0.5) ## where the eye is pulled: the centre of all detail
var calm := 0.0 ## how quiet the picture is around the subject
var subject_light := 0.0
var stands_out := 0.0 ## how different the subject is from what surrounds it
var done := false

var _pixels: PackedByteArray
var _turn := Vector2.RIGHT
var _frame := Rect2(0, 0, 1, 1)
var _box: Rect2
var _ring: Rect2
var _cols := 0
var _rows := 0
var _row := 0
var _v := {}
var _above := PackedFloat32Array()
var _bins := PackedInt32Array()
var _sum := PackedFloat64Array()


## The small copy, taken once when the photo is developed.
static func shrink(image: Image) -> Image:
	var s := image.duplicate() as Image
	if not s.has_mipmaps():
		s.generate_mipmaps()
	s.resize(SMALL.x, SMALL.y, Image.INTERPOLATE_TRILINEAR)
	s.clear_mipmaps()
	return s


## `subject` is its box in the finished picture, in shares of the picture.
func _init(small: Image, edit: PhotoEdit, subject := Rect2(), cells := CELLS) -> void:
	_pixels = small.get_data()
	_turn = Vector2.from_angle(-deg_to_rad(edit.angle))
	_frame = edit.frame()
	for id: String in PhotoEdit.ADJUSTMENTS:
		_v[id] = edit.value(id) / PhotoEdit.ADJUSTMENTS[id].span
	var shape := edit.shape()
	_cols = roundi(sqrt(cells * shape))
	_rows = roundi(sqrt(cells / shape))
	_box = subject.intersection(Rect2(0, 0, 1, 1))
	_ring = subject.grow_individual(maxf(subject.size.x * 0.3, 0.05), maxf(subject.size.y * 0.3, 0.05), maxf(subject.size.x * 0.3, 0.05), maxf(subject.size.y * 0.3, 0.05))
	_above.resize(_cols)
	_bins.resize(BINS)
	_sum.resize(24)


static func read(small: Image, edit: PhotoEdit, subject := Rect2()) -> PhotoReader:
	var r := PhotoReader.new(small, edit, subject)
	r.step(9999)
	return r


func rows_left() -> int:
	return _rows - _row


## Measures a few rows. Slow devices spread one photo over several frames. True when finished.
func step(rows: int) -> bool:
	if done:
		return true
	var exposure: float = _v.exposure
	var contrast: float = _v.contrast
	var highlights: float = _v.highlights
	var shadows: float = _v.shadows
	var saturation: float = _v.saturation
	var vignette: float = _v.vignette
	var temperature: float = _v.temperature
	var tint: float = _v.tint
	var exposing := exposure != 0.0 or temperature != 0.0 or tint != 0.0
	var toning := shadows != 0.0 or highlights != 0.0 or contrast != 0.0
	var gain := pow(2.0, exposure)
	var roll := maxf(gain - 1.0, 0.0)
	var balance := Vector3(1.0 + 0.42 * temperature + 0.10 * tint, 1.0 + 0.04 * temperature - 0.20 * tint, 1.0 - 0.42 * temperature + 0.10 * tint)
	balance *= gain / (0.2126 * balance.x + 0.7152 * balance.y + 0.0722 * balance.z)
	var aspect := PhotoEdit.SOURCE_ASPECT
	var last := mini(_row + rows, _rows)
	while _row < last:
		var fy := (_row + 0.5) / _rows
		var py := _frame.position.y + fy * _frame.size.y - 0.5
		var left := 0.0
		for x in _cols:
			var fx := (x + 0.5) / _cols
			var px := (_frame.position.x + fx * _frame.size.x - 0.5) * aspect
			var sx := clampi(int(((_turn.x * px - _turn.y * py) / aspect + 0.5) * SMALL.x), 0, SMALL.x - 1)
			var sy := clampi(int((_turn.x * py + _turn.y * px + 0.5) * SMALL.y), 0, SMALL.y - 1)
			var at := (sy * SMALL.x + sx) * 3
			var r := _pixels[at] / 255.0
			var g := _pixels[at + 1] / 255.0
			var b := _pixels[at + 2] / 255.0
			var l := 0.0
			if exposing:
				r = pow(r, 2.2) * balance.x
				g = pow(g, 2.2) * balance.y
				b = pow(b, 2.2) * balance.z
				if roll > 0.0:
					r = lerpf(r, r / (1.0 + roll * r / gain), 0.6)
					g = lerpf(g, g / (1.0 + roll * g / gain), 0.6)
					b = lerpf(b, b / (1.0 + roll * b / gain), 0.6)
				r = pow(clampf(r, 0.0, 1.0), 0.4545454545)
				g = pow(clampf(g, 0.0, 1.0), 0.4545454545)
				b = pow(clampf(b, 0.0, 1.0), 0.4545454545)
			if toning:
				l = 0.2126 * r + 0.7152 * g + 0.0722 * b
				var low := clampf(l / 0.55, 0.0, 1.0)
				low = 1.0 - low * low * (3.0 - 2.0 * low)
				var high := clampf((l - 0.40) / 0.60, 0.0, 1.0)
				high = high * high * (3.0 - 2.0 * high)
				var lift := pow(2.0, shadows * 1.1 * low + highlights * 0.75 * high)
				r = minf(r * lift, 1.0)
				g = minf(g * lift, 1.0)
				b = minf(b * lift, 1.0)
				if contrast >= 0.0:
					r = lerpf(r, r * r * (3.0 - 2.0 * r), contrast * 1.15)
					g = lerpf(g, g * g * (3.0 - 2.0 * g), contrast * 1.15)
					b = lerpf(b, b * b * (3.0 - 2.0 * b), contrast * 1.15)
				else:
					r = lerpf(r, 0.42, -contrast * 0.55)
					g = lerpf(g, 0.42, -contrast * 0.55)
					b = lerpf(b, 0.42, -contrast * 0.55)
			if saturation != 0.0:
				l = 0.2126 * r + 0.7152 * g + 0.0722 * b
				var push := 1.0 + saturation * (1.15 - 0.6 * (maxf(maxf(r, g), b) - minf(minf(r, g), b)) if saturation > 0.0 else 1.0)
				r = clampf(l + (r - l) * push, 0.0, 1.0)
				g = clampf(l + (g - l) * push, 0.0, 1.0)
				b = clampf(l + (b - l) * push, 0.0, 1.0)
			# Light and range are read before the vignette, or white edges could pass for highlights.
			l = 0.2126 * r + 0.7152 * g + 0.0722 * b
			_bins[mini(int(l * BINS), BINS - 1)] += 1
			_sum[0] += l
			if vignette != 0.0:
				var qx := (fx - 0.5) * 1.90
				var qy := (fy - 0.5) * 1.80
				var edge := clampf((sqrt(qx * qx + qy * qy) - 0.35) / 1.10, 0.0, 1.0)
				edge = edge * edge * (3.0 - 2.0 * edge)
				if vignette > 0.0:
					var k := 1.0 - vignette * 0.95 * edge
					r *= k
					g *= k
					b *= k
				else:
					r = lerpf(r, 1.0, -vignette * 0.75 * edge)
					g = lerpf(g, 1.0, -vignette * 0.75 * edge)
					b = lerpf(b, 1.0, -vignette * 0.75 * edge)

			l = 0.2126 * r + 0.7152 * g + 0.0722 * b
			var most := maxf(maxf(r, g), b)
			var least := minf(minf(r, g), b)
			var warm := r - b
			var leaf := g - (r + b) * 0.5
			_sum[1] += warm
			_sum[2] += leaf
			_sum[3] += most - least
			_sum[4] += warm * warm
			_sum[5] += leaf * leaf
			if r + g + b - most - least > 0.98: # two of three channels are full: only colour is left
				_sum[6] += 1.0
			if most < 0.05:
				_sum[7] += 1.0
			if most - least > 0.55 and (least < 0.012 or most > 0.992):
				_sum[8] += 1.0
			var detail := (absf(l - left) if x > 0 else 0.0) + (absf(l - _above[x]) if _row > 0 else 0.0)
			left = l
			_above[x] = l
			var pull := minf(detail, 0.25)
			_sum[9] += pull
			_sum[10] += pull * fx
			_sum[11] += pull * fy
			var here := Vector2(fx, fy)
			if _box.has_point(here):
				_sum[12] += 1.0
				_sum[13] += l
				_sum[14] += warm
				_sum[15] += leaf
			else:
				_sum[20] += 1.0
				_sum[21] += pull
				if _ring.has_point(here):
					_sum[16] += 1.0
					_sum[17] += l
					_sum[18] += warm
					_sum[19] += leaf
		_row += 1
	if _row >= _rows:
		_finish()
	return done


func _finish() -> void:
	var n := float(_cols * _rows)
	light = _sum[0] / n
	warmth = _sum[1] / n
	green = _sum[2] / n
	colour = _sum[3] / n
	variety = sqrt(maxf(_sum[4] / n - warmth * warmth, 0.0) + maxf(_sum[5] / n - green * green, 0.0))
	clipped = _sum[6] / n
	crushed = _sum[7] / n
	harsh = _sum[8] / n
	if _sum[9] > 0.0:
		weight = Vector2(_sum[10], _sum[11]) / _sum[9]
	calm = 1.0 - smoothstep(0.03, 0.10, _sum[21] / maxf(_sum[20], 1.0))
	dark_end = _level(0.05 * n)
	bright_end = _level(0.95 * n)
	subject_light = _sum[13] / _sum[12] if _sum[12] > 0.0 else light
	if _sum[12] > 0.0 and _sum[16] > 8.0:
		var a := Vector3(_sum[13], _sum[14], _sum[15]) / _sum[12]
		var b := Vector3(_sum[17], _sum[18], _sum[19]) / _sum[16]
		stands_out = (a - b).length()
	else:
		stands_out = -1.0 # nothing around it to compare with
	done = true


func _level(count: float) -> float:
	var seen := 0
	for i in BINS:
		seen += _bins[i]
		if seen >= count:
			return (i + 0.5) / BINS
	return 1.0
