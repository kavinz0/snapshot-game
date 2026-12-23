class_name PhotoRound
extends RefCounted
## State of one player's photography phase: objectives, camera uses and the shots taken.

var seed_value := 0
var objectives: Array[Objective] = []
var uses_left := RoundRules.CAMERA_USES
var photos: Array[Photo] = []


func use_camera() -> bool:
	if uses_left <= 0:
		return false
	uses_left -= 1
	return true


func completed() -> int:
	var n := 0
	for o in objectives:
		if o.done():
			n += 1
	return n


## Files a photo. Open objectives come first; a second photo of a finished one replaces it.
## Returns {objective, message, retake}.
func file(photo: Photo, is_water: Callable) -> Dictionary:
	photo.number = photos.size() + 1
	photos.append(photo)
	for s in photo.sightings: # without an objective, the photo is about whatever shows best
		if photo.subject.is_empty() or (photo.subject.issue != "" and s.issue == ""):
			photo.subject = s
	var hit := -1
	var hint := ""
	for pass_index in 2:
		for s in photo.sightings:
			for i in objectives.size():
				var o := objectives[i]
				if o.done() != (pass_index == 1) or not o.accepts(s.kind):
					continue
				var missing := o.judge(s, photo.pose, is_water, photo.sightings)
				if missing == "":
					hit = i
					photo.subject = s
					break
				if hint == "" and pass_index == 0:
					hint = missing
			if hit >= 0:
				break
		if hit >= 0:
			break
	if hit < 0:
		return {"objective": -1, "message": hint if hint != "" else "No objective in this photo", "retake": false}
	var retake := objectives[hit].done()
	if retake:
		objectives[hit].photo.objective = -1
	photo.objective = hit
	if objectives[hit].rule == Objective.Rule.REFLECTION:
		var at: Vector3 = photo.subject.subject.global_position
		var m := Framing.project(photo.pose, Vector3(at.x, -at.y, at.z))
		photo.mirror = Vector2(m.x * 0.5 + 0.5, 0.5 - m.y * 0.5)
	objectives[hit].photo = photo
	return {"objective": hit, "message": objectives[hit].title, "retake": retake}


## The five photos that go on to editing. A missed objective takes an unused shot, one that shows
## the right thing if there is any. It can still score for quality but never for the objective.
func selection() -> Array[Photo]:
	var spare: Array[Photo] = photos.filter(func(p: Photo) -> bool: return p.objective < 0)
	var out: Array[Photo] = []
	for o in objectives:
		if o.done():
			out.append(o.photo)
		else:
			var pick := spare.size() - 1
			for i in spare.size():
				if spare[i].sightings.any(func(s: Dictionary) -> bool: return o.accepts(s.kind)):
					pick = i
			out.append(spare.pop_at(pick) if pick >= 0 else null)
	return out
