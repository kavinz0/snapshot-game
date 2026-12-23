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
	var hit := -1
	var hint := ""
	for pass_index in 2:
		for s in photo.sightings:
			for i in objectives.size():
				var o := objectives[i]
				if o.done() != (pass_index == 1) or not o.accepts(s.kind):
					continue
				var missing := o.judge(s, photo.pose, is_water)
				if missing == "":
					hit = i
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
	objectives[hit].photo = photo
	return {"objective": hit, "message": objectives[hit].title, "retake": retake}


## The five photos that go on to editing. A missed objective takes the best unused shot, which
## can still score for quality but never for the objective.
func selection() -> Array[Photo]:
	var spare: Array[Photo] = photos.filter(func(p: Photo) -> bool: return p.objective < 0)
	var out: Array[Photo] = []
	for o in objectives:
		if o.done():
			out.append(o.photo)
		else:
			out.append(spare.pop_back() if not spare.is_empty() else null)
	return out
