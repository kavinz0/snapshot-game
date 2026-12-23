class_name PhotoScore
extends RefCounted
## Judges one finished photo out of 100. Every point belongs to a named line with a reason, so
## the results screen can explain it. No randomness, no graphics card, no human judge: the same
## photo and the same edit always earn the same points.

const MISSED_SHARE := 0.5 ## a photo that does not show what was asked for keeps this much
const CATEGORIES := [
	["composition", "Composition", 25],
	["lighting", "Lighting", 20],
	["color", "Color grading", 20],
	["technical", "Technical quality", 15],
	["creative", "Creative editing", 10],
	["objective", "Objective", 10],
]
## How far a slider goes before it starts to look overdone, on its own -1..1 scale (exposure in
## stops). Costs nothing up to here, then more and more. Small moves are free, but they add up: a
## photo that needs every slider was not a good photo.
const COMFORT := {"exposure": 0.9, "contrast": 0.5, "highlights": 0.7, "shadows": 0.7, "saturation": 0.45, "temperature": 0.55, "tint": 0.35, "sharpness": 0.6, "vignette": 0.45, "grain": 0.35}
const WHITE_EDGES := 0.2 ## a bright vignette looks like a mistake sooner than a dark one
const EASY_LOAD := 2.2 ## how many full comfortable moves one photo can carry

var lines: Array[Dictionary] = [] ## {category, name, got, of, note}
var points := {} ## category id -> whole points
var before_half := 0 ## the six categories added up
var total := 0 ## what counts
var exact := 0.0 ## unrounded, only to separate equal totals
var shown := false ## does the finished photo show what was asked for?

var _over := 0.0
var _load := 0.0
var _most := 0.0
var _loudest := ""


## `now` reads the finished picture, `was` the same photo before any edit. `apart` is how far the
## colours of this edit are from the rest of the set, see RoundScore.
static func judge(photo: Photo, objective: Objective, now: PhotoReader, was: PhotoReader, apart := 0.0) -> PhotoScore:
	var s := PhotoScore.new()
	var f := Frame.new(photo, objective)
	s.shown = objective != null and objective.photo == photo and f.kept > 0.5 and f.mirror_kept
	s._composition(f, now, photo.edit)
	s._lighting(now)
	s._color(now, photo.edit, apart)
	s._strain(photo.edit)
	s._technical(f, now, photo.edit)
	s._creative(now, was, photo.edit)
	s._objective(photo, objective, f)
	s._add_up()
	return s


## 0..5, half steps. What a photo editor would rate it.
static func stars(of_100: float) -> float:
	return clampf(snappedf((of_100 - 35.0) / 11.0, 0.5), 0.0, 5.0)


## Where the subject sits in the finished picture, after crop and rotation.
class Frame:
	var found := false
	var box := Rect2(0, 0, 1, 1)
	var share := 0.0 ## how much of the subject is inside
	var kept := 0.0 ## how much of what the camera saw of it is still there after the crop
	var span := 0.0
	var clear := 0.0
	var sharp := 0.0
	var label := "subject"
	var rival := 0.0 ## the strongest other thing, compared with the subject
	var rival_label := ""
	var mirror_kept := true

	func _init(photo: Photo, objective: Objective) -> void:
		if photo.subject.is_empty():
			return
		var s := photo.subject
		found = true
		label = (s.label as String).to_lower()
		clear = s.clear
		sharp = s.sharp
		box = place(s, photo.edit)
		share = inside(box)
		var part := photo.edit.frame().size
		kept = share * box.get_area() * part.x * part.y / maxf(seen_area(s), 0.000001)
		span = size_of(box)
		if objective and objective.photo == photo and objective.rule == Objective.Rule.REFLECTION:
			var m := photo.edit.finished(photo.mirror)
			mirror_kept = Rect2(0, 0, 1, 1).has_point(m)
			if mirror_kept: # the subject and its reflection are one motif
				box = box.expand(m)
		var mine := weight(box, span)
		for other in photo.sightings:
			if other.kind != s.kind and other.issue == "":
				var b := place(other, photo.edit)
				var pull := weight(b, size_of(b)) * inside(b) / maxf(mine, 0.001)
				if pull > rival:
					rival = pull
					rival_label = (other.label as String).to_lower()

	static func place(s: Dictionary, edit: PhotoEdit) -> Rect2: # -1..1, y up -> shares of the finished picture
		var r: Rect2 = s.rect
		var c := r.get_center()
		var size := r.size * 0.5 / edit.frame().size
		return Rect2(edit.finished(Vector2(c.x * 0.5 + 0.5, 0.5 - c.y * 0.5)) - size * 0.5, size)

	static func seen_area(s: Dictionary) -> float:
		return (s.rect as Rect2).intersection(Rect2(-1, -1, 2, 2)).get_area() / 4.0

	static func inside(b: Rect2) -> float:
		return b.intersection(Rect2(0, 0, 1, 1)).get_area() / maxf(b.get_area(), 0.000001)

	static func size_of(b: Rect2) -> float:
		var seen := b.intersection(Rect2(0, 0, 1, 1)).size
		return maxf(seen.x, seen.y)

	static func weight(b: Rect2, s: float) -> float:
		return s * (1.4 - minf(b.get_center().distance_to(Vector2(0.5, 0.5)) * 1.4, 1.0))


# --- composition ----------------------------------------------------------------------------

func _composition(f: Frame, now: PhotoReader, edit: PhotoEdit) -> void:
	if not f.found:
		_line("composition", "Placement", 7, 0.0, "There is no clear subject")
		_line("composition", "Size in the frame", 6, 0.0, "There is no clear subject")
		_line("composition", "Whole and unblocked", 5, 0.0, "There is no clear subject")
	else:
		# Centred, on a third, or anywhere along the lines between: all of them are good.
		var c := f.box.intersection(Rect2(0, 0, 1, 1)).get_center() - Vector2(0.5, 0.5)
		var ring := maxf(absf(c.x), absf(c.y))
		var off := minf(ring, absf(ring - 1.0 / 6.0)) if ring < 1.0 / 6.0 else ring - 1.0 / 6.0
		var placed := fall(off, 0.055, 0.27)
		var middle := ring < 1.0 / 12.0
		if middle: # the middle suits big subjects; a small one has more room on a third
			placed *= lerpf(0.65, 1.0, rise(f.span, 0.35, 0.65))
		_line("composition", "Placement", 7, placed, "The %s is too close to the edge" % f.label if ring > 1.0 / 6.0 else ("The %s is small and centered. Try it on a third" % f.label if middle else "The %s is just off a strong spot" % f.label), "The %s fills the center well" % f.label if middle else "The %s is on a strong line" % f.label)
		_line("composition", "Size in the frame", 6, band(f.span, 0.08, 0.40, 0.94, 1.25), "The %s is small in the frame" % f.label if f.span < 0.5 else "The %s is too tight in the frame" % f.label, "The %s has the right size" % f.label)
		var whole := rise(f.share, 0.45, 0.97)
		var clear := rise(f.clear, 0.1, 0.8)
		_line("composition", "Whole and unblocked", 5, whole * clear, "Something covers part of the %s" % f.label if clear < whole else "Part of the %s is cut off" % f.label, "All of the %s is visible" % f.label)
	_line("composition", "Stands out", 3, 0.0 if not f.found else (0.7 if now.stands_out < 0.0 else maxf(rise(now.stands_out, 0.02, 0.21), 0.6 * now.calm)), "The %s blends into the background" % f.label, "The %s stands out" % f.label)
	_line("composition", "Balance", 2, fall(now.weight.distance_to(Vector2(0.5, 0.5)), 0.09, 0.24), "All the detail is on one side", "The picture is balanced")
	_line("composition", "Level", 2, fall(absf(edit.angle), 2.0, 9.0), "The horizon is tilted", "The horizon is level")


# --- light ----------------------------------------------------------------------------------

func _lighting(now: PhotoReader) -> void:
	for l in light_lines(now):
		_line("lighting", l[0], l[1], l[2], l[3], l[4])


static func light_lines(r: PhotoReader) -> Array:
	return [
		["Exposure", 6, band(r.light, 0.20, 0.46, 0.56, 0.76), "The photo is too dark" if r.light < 0.45 else "The photo is too bright", "The exposure is right"],
		["Highlights", 4, fall(r.clipped, 0.004, 0.07), "Bright areas are burnt out", "The bright areas keep their detail"],
		["Shadows", 3, fall(r.crushed, 0.003, 0.08), "Dark areas are lost in black", "The dark areas keep their detail"],
		["Range", 3, band(r.bright_end - r.dark_end, 0.26, 0.72, 0.88, 1.0), "The photo looks flat" if r.bright_end - r.dark_end < 0.7 else "The contrast is too harsh", "It has a full range from dark to bright"],
		["Light on the subject", 4, band(r.subject_light, 0.16, 0.50, 0.63, 0.85), "The subject is in the dark" if r.subject_light < 0.5 else "The subject is washed out", "The subject is well lit"],
	]


# --- colour ---------------------------------------------------------------------------------

func _color(now: PhotoReader, edit: PhotoEdit, apart: float) -> void:
	for l in color_lines(now, edit):
		_line("color", l[0], l[1], l[2], l[3], l[4])
	_line("color", "Matches your set", 3, fall(apart, 0.045, 0.16), "It looks different from your other photos", "It matches your other photos")


static func color_lines(now: PhotoReader, edit: PhotoEdit) -> Array:
	# The park's own light is the reference: a warmer or cooler mood is welcome, a dyed photo is not.
	var warm := edit.value("temperature") / 100.0
	var tint := edit.value("tint") / 100.0
	return [
		["Temperature", 5, fall(absf(warm), 0.45, 1.25) * band(now.warmth, -0.30, -0.06, 0.28, 0.62), "The colors are too warm" if warm > 0.4 or (warm > -0.4 and now.warmth > 0.0) else "The colors are too cold", "The colors feel natural"],
		["Tint", 4, fall(absf(tint), 0.25, 0.85), "There is a green cast" if tint < 0.0 else "There is a pink cast", "There is no color cast"],
		["Saturation", 5, band(now.colour, 0.05, 0.22, 0.35, 0.60), "The colors are weak" if now.colour < 0.25 else "The colors are too strong", "The colors are rich but not loud"],
		["Clean color", 3, fall(now.harsh, 0.04, 0.18), "Strong colors have lost their detail", "The colors keep their detail"],
	]


# --- technique ------------------------------------------------------------------------------

## How far past their comfortable range the settings are, all together.
func _strain(edit: PhotoEdit) -> void:
	for id: String in edit.look:
		var limit: float = WHITE_EDGES if id == "vignette" and edit.value(id) < 0.0 else COMFORT[id]
		var amount: float = absf(edit.value(id)) / PhotoEdit.ADJUSTMENTS[id].span
		_load += amount / limit
		_over += maxf(amount - limit, 0.0)
		if amount - limit > _most:
			_most = amount - limit
			_loudest = PhotoEdit.ADJUSTMENTS[id].label


func _technical(f: Frame, now: PhotoReader, edit: PhotoEdit) -> void:
	_line("technical", "Focus", 6, rise(f.sharp, 0.1, 0.8) if f.found else 0.0, ("The %s is out of focus" if f.sharp < 0.4 else "The %s is slightly soft") % f.label if f.found else "There is nothing in focus to look at", "The %s is in sharp focus" % f.label)
	var size := edit.frame().size # a crop enlarges what is left, and enlarging shows
	_line("technical", "Resolution", 3, rise(sqrt(size.x * size.y), 0.28, 0.70), "The crop leaves too few pixels", "There is plenty of detail")
	var crisp := edit.value("sharpness") / 100.0
	var grain := edit.value("grain") / 100.0
	var halo := fall(crisp, 0.55, 1.05)
	var noise := fall(grain, 0.30, 0.85)
	var banding := fall(now.harsh + now.clipped + now.crushed, 0.07, 0.27)
	var worn := fall(_over, 0.2, 1.4)
	var worst := minf(minf(halo, noise), minf(banding, worn))
	_line("technical", "No defects", 6, halo * noise * banding * worn, "It is sharpened too much" if worst == halo else ("The grain is too heavy" if worst == noise else "The edit has destroyed detail"), "There are no defects")


# --- editing --------------------------------------------------------------------------------

func _creative(now: PhotoReader, was: PhotoReader, edit: PhotoEdit) -> void:
	var plain := PhotoEdit.new()
	var before := quality(was, plain)
	var after := quality(now, edit)
	# A photo that was already good may stay as it is. One that was not has to get better.
	var better := after
	if after > before:
		better = lerpf(after, 1.0, minf((after - before) / maxf(1.0 - before, 0.02) * 2.0, 1.0))
	elif after < before:
		better = after - (before - after) * 2.0
	var held := fall(_over, 0.0, 0.75) * fall(_load, EASY_LOAD, EASY_LOAD * 2.5)
	_line("creative", "Better than before", 5, rise(better, 0.5, 0.97) * lerpf(0.4, 1.0, held), "The edit made it worse" if after < before - 0.005 else ("The edit goes further than the photo needs" if held < 0.7 else "An edit could improve this photo"), "The edit improves the photo" if after > before + 0.005 else "The photo works as it is")
	_line("creative", "Held back", 3, held, "%s is pushed too far" % _loudest if _loudest else "Too many settings are changed at once", "No setting is pushed too far")
	var v := func(id: String) -> float: return edit.value(id) / PhotoEdit.ADJUSTMENTS[id].span
	var fight := maxf(v.call("sharpness") * v.call("grain") * 2.0, 0.0) # crisp and grainy
	fight += maxf(-v.call("contrast") * v.call("saturation"), 0.0) # flat and loud, or harsh and pale
	fight += maxf(-v.call("exposure") * (v.call("highlights") + v.call("shadows")) * 0.5, 0.0) # brighter and darker at once
	fight += absf(v.call("temperature") * v.call("tint")) # two color casts
	var touch := lerpf(0.5, 1.0, rise(_load + (0.3 if edit.has_crop() else 0.0), 0.0, 0.3)) # a light touch is enough
	_line("creative", "One clear idea", 2, fall(fight, 0.12, 0.60) * touch, "Some settings work against each other" if fight > 0.2 else "It looks straight out of the camera", "The settings work together")


## How good light and colour are, 0..1. Used to compare a photo with itself before the edit.
static func quality(now: PhotoReader, edit: PhotoEdit) -> float:
	var got := 0.0
	var of := 0.0
	for l: Array in light_lines(now) + color_lines(now, edit):
		got += l[1] * l[2]
		of += l[1]
	return got / of


# --- the objective --------------------------------------------------------------------------

func _objective(photo: Photo, objective: Objective, f: Frame) -> void:
	if not shown:
		var why := "This photo does not show what was asked for"
		if objective and objective.photo == photo:
			why = "The crop removed the reflection" if not f.mirror_kept else "The crop removed the %s" % f.label
		_line("objective", "Shows the subject", 7, 0.0, why)
		_line("objective", "It is the main subject", 3, 0.0, why)
		return
	_line("objective", "Shows the subject", 7, 1.0, "", "It shows what was asked for")
	_line("objective", "It is the main subject", 3, fall(f.rival, 1.3, 3.5), "The %s takes the attention" % f.rival_label, "The %s is the main subject" % f.label)


# --- adding up ------------------------------------------------------------------------------

func _line(category: String, title: String, of: int, value: float, bad: String, good := "") -> void:
	value = clampf(value, 0.0, 1.0) if is_finite(value) else 0.0
	lines.append({"category": category, "name": title, "got": of * value, "of": of, "note": good if value >= 0.8 else bad})


func _add_up() -> void:
	for c: Array in CATEGORIES:
		var got := 0.0
		for l in lines:
			if l.category == c[0]:
				got += l.got
		points[c[0]] = roundi(got)
		before_half += points[c[0]]
		exact += got
	var share := 1.0 if shown else MISSED_SHARE
	total = roundi(before_half * share)
	exact *= share


## The line that says most about a category: what cost the most, or what went well.
func reason(category: String) -> String:
	var worst := {}
	for l in lines:
		if l.category == category and (worst.is_empty() or l.of - l.got > worst.of - worst.got + 0.001):
			worst = l
	if worst.of - worst.got < 0.8: # nothing really wrong: name the biggest success instead
		for l in lines:
			if l.category == category and l.got > worst.got:
				worst = l
	return worst.note


## 1 between b and c, fading to 0 at a and d.
static func band(x: float, a: float, b: float, c: float, d: float) -> float:
	return rise(x, a, b) * fall(x, c, d)


static func rise(x: float, a: float, b: float) -> float:
	return clampf((x - a) / (b - a), 0.0, 1.0)


static func fall(x: float, a: float, b: float) -> float:
	return 1.0 - rise(x, a, b)
