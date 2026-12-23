class_name Objective
extends RefCounted
## One thing to photograph. `rule` adds a condition on top of showing the subject.

enum Rule { SHOW, REFLECTION, CLOSE_UP }

const CLOSE_UP_SPAN := 0.42
const REFLECTION_RANGE := 1.9 ## a reflection needs water between you and the subject

var kind := ""
var rule := Rule.SHOW
var title := ""
var icon := "camera"
var zone := ""
var difficulty := 1
var min_size := 0.0 ## how much of the frame it must fill, set by the match's difficulty
var photo: Photo


func copy() -> Objective:
	var o := Objective.new()
	for p: String in ["kind", "rule", "title", "icon", "zone", "difficulty", "min_size"]:
		o.set(p, get(p))
	return o


func done() -> bool:
	return photo != null


## "" when a sighting satisfies this objective, otherwise what is still missing.
func judge(sighting: Dictionary, pose: Framing.Pose, is_water: Callable) -> String:
	if not accepts(sighting.kind):
		return "Wrong subject"
	if sighting.issue != "":
		return sighting.issue
	var range_m: float = sighting.subject.photo_range() * (REFLECTION_RANGE if rule == Rule.REFLECTION else 1.0)
	if sighting.depth > range_m:
		return "Get %d m closer" % ceili(sighting.depth - range_m)
	if sighting.span < min_size:
		return "Closer: make it bigger in the frame"
	match rule:
		Rule.REFLECTION:
			var s: PhotoSubject = sighting.subject
			if not Framing.reflection_visible(pose, s.global_position, is_water):
				return "Include its reflection in the water"
		Rule.CLOSE_UP:
			if sighting.span < CLOSE_UP_SPAN:
				return "Closer: fill the frame"
	return ""


func accepts(subject_kind: String) -> bool:
	return subject_kind == kind or (kind == "flower" and subject_kind.begins_with("flower_"))
