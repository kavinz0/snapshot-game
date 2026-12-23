class_name Objective
extends RefCounted
## One thing to photograph. `rule` adds a condition on top of showing the subject.

enum Rule { SHOW, REFLECTION, CLOSE_UP, PAIR }

const RULES := {"show": Rule.SHOW, "reflection": Rule.REFLECTION, "close_up": Rule.CLOSE_UP, "pair": Rule.PAIR}
const CLOSE_UP_SPAN := 0.42
const REFLECTION_RANGE := 1.9 ## a reflection needs water between you and the subject
const PAIR_RANGE := 2.2 ## animals rarely stand together, so two of them may be further away

var id := ""
var kind := ""
var rule := Rule.SHOW
var title := ""
var icon := "camera"
var zone := ""
var difficulty := 1
var min_size := 0.0 ## how much of the frame it must fill, set by the match's difficulty
var shared := false ## everybody in the match has it
var contested := false ## and a photo for it takes the subject from the others for a while
var photo: Photo


func copy() -> Objective:
	var o := Objective.new()
	for p: String in ["id", "shared", "contested", "kind", "rule", "title", "icon", "zone", "difficulty", "min_size"]:
		o.set(p, get(p))
	return o


func done() -> bool:
	return photo != null


## "" when a sighting satisfies this objective, otherwise what is still missing. `seen` is all that
## the photo shows, for objectives that ask for more than one subject.
func judge(sighting: Dictionary, pose: Framing.Pose, is_water: Callable, seen: Array = []) -> String:
	if not accepts(sighting.kind):
		return "Wrong subject"
	if sighting.issue != "":
		return sighting.issue
	var range_m := _range(sighting)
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
		Rule.PAIR:
			if seen.filter(func(s: Dictionary) -> bool: return accepts(s.kind) and s.issue == "" and s.depth <= _range(s)).size() < 2:
				return "Get two of them into the frame"
	return ""


func _range(sighting: Dictionary) -> float:
	return sighting.subject.photo_range() * {Rule.REFLECTION: REFLECTION_RANGE, Rule.PAIR: PAIR_RANGE}.get(rule, 1.0)


func accepts(subject_kind: String) -> bool:
	return subject_kind == kind or (kind == "flower" and subject_kind.begins_with("flower_"))
