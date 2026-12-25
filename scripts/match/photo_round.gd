class_name PhotoRound
extends RefCounted
## State of one player's photography phase: objectives, camera uses and the shots taken.

var seed_value := 0
var theme: MatchTheme ## null in a round without one
var objectives: Array[Objective] = []
var uses_left := RoundRules.CAMERA_USES
var photos: Array[Photo] = []

var _last_number := 0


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


## What a photo would complete, without changing anything. Open objectives come first; a second photo
## of a finished one would replace it. `free` says whether a contested subject may be taken now.
## Returns {objective, sighting, retake, message, claim, busy}: `claim` is the contested subject this
## photo would take from the others, `busy` the one that would have counted if it were not out of reach.
func aim(photo: Photo, place: ParkData, free: Callable) -> Dictionary:
	var hint := ""
	for retake: bool in [false, true]:
		var busy := ""
		for s in photo.sightings:
			for i in objectives.size():
				var o := objectives[i]
				if o.done() != retake or not o.accepts(s.kind):
					continue
				var missing := o.judge(s, photo.pose, place, photo.sightings)
				if o.contested and s.issue == "" and (missing == "" or not retake) and not free.call(s.id):
					busy = s.id if busy == "" else busy # in plain sight, so the player is after it
				elif missing == "":
					return {"objective": i, "sighting": s, "retake": retake, "message": o.title, "claim": s.id if o.contested else "", "busy": ""}
				elif hint == "" and not retake:
					hint = missing
		if busy != "":
			return {"objective": -1, "sighting": {}, "retake": false, "message": "Out of reach right now", "claim": "", "busy": busy}
	return {"objective": -1, "sighting": {}, "retake": false, "message": hint if hint != "" else "No objective in this photo", "claim": "", "busy": ""}


## Files a photo. For a contested objective only the subject counts that the photo has claimed.
## Returns {objective, message, retake}.
func file(photo: Photo, place: ParkData) -> Dictionary:
	_last_number += 1
	photo.number = _last_number
	return file_again(photo, place)


## Files a photo that has its number already, from the device that ran this bot before.
func file_again(photo: Photo, place: ParkData) -> Dictionary:
	_last_number = maxi(_last_number, photo.number)
	photos.append(photo)
	return _file(photo, place)


## Numbers up to this one have been used.
func skip_to(number: int) -> void:
	_last_number = maxi(_last_number, number)


func _file(photo: Photo, place: ParkData) -> Dictionary:
	photo.subject = {}
	photo.objective = -1
	for s in photo.sightings: # without an objective, the photo is about whatever shows best
		if photo.subject.is_empty() or (photo.subject.issue != "" and s.issue == ""):
			photo.subject = s
	var hit := aim(photo, place, func(id: String) -> bool: return id == photo.claim)
	if hit.objective < 0:
		return hit
	var o := objectives[hit.objective]
	if hit.retake:
		o.photo.objective = -1
	photo.objective = hit.objective
	photo.subject = hit.sighting
	if o.rule == Objective.Rule.REFLECTION:
		var at: Vector3 = photo.subject.subject.global_position
		var m := Framing.project(photo.pose, Vector3(at.x, -at.y, at.z))
		photo.mirror = Vector2(m.x * 0.5 + 0.5, 0.5 - m.y * 0.5)
	o.photo = photo
	return hit


## Somebody else was faster: the photo disappears as if it had never been taken. The others are
## filed again in their order, exactly as every other browser will do when it counts the points.
func undo(number: int, place: ParkData) -> Photo:
	var gone: Photo
	for p in photos:
		if p.number == number:
			gone = p
	if gone == null:
		return null
	photos.erase(gone)
	uses_left += 1
	for o in objectives:
		o.photo = null
	for p in photos:
		_file(p, place)
	return gone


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
