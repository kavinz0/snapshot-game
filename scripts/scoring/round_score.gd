class_name RoundScore
extends RefCounted
## The result of one player's round: five photo scores and the time bonus. Works in small steps, so
## a slow device keeps drawing while it counts. Needs no screen, so a server can run it as it is.

const MOST := 510 ## five perfect photos and the full time bonus

var scores: Array[PhotoScore] = [] ## one per objective, null where there is no photo
var photo_points := 0
var bonus := 0
var total := 0
var exact := 0.0
var best := -1 ## index of the best photo
var done := false

var _photos: Array[Photo] = []
var _objectives: Array[Objective] = []
var _time_left := 0.0
var _now: Array[PhotoReader] = []
var _was: Array[PhotoReader] = []
var _queue: Array[PhotoReader] = []


func _init(photos: Array[Photo], objectives: Array[Objective], time_left: float) -> void:
	_photos = photos
	_objectives = objectives
	_time_left = time_left
	for i in photos.size():
		var p := photos[i]
		var now: PhotoReader = null
		var was: PhotoReader = null
		if p:
			var box := PhotoScore.Frame.place(p.subject, p.edit) if not p.subject.is_empty() else Rect2()
			now = PhotoReader.new(p.small, p.edit, box)
			_queue.append(now)
			was = now
			if not p.edit.untouched():
				# Same crop, no look: only the look is compared with the photo as it was.
				var plain := p.edit.copy()
				plain.look = {}
				was = PhotoReader.new(p.small, plain, box)
				_queue.append(was)
		_now.append(now)
		_was.append(was)


static func of(photos: Array[Photo], objectives: Array[Objective], time_left := 0.0) -> RoundScore:
	var r := RoundScore.new(photos, objectives, time_left)
	r.step(100000)
	return r


## Measures `rows` more rows of pixels. True when the scores are ready.
func step(rows: int) -> bool:
	while rows > 0 and not _queue.is_empty():
		var before := _queue[0].rows_left()
		if _queue[0].step(rows):
			_queue.pop_front()
		rows -= before
	if _queue.is_empty() and not done:
		_finish()
	return done


func _finish() -> void:
	var shown := 0
	for i in _photos.size():
		var s: PhotoScore = null
		if _photos[i]:
			s = PhotoScore.judge(_photos[i], _objectives[i], _now[i], _was[i], _apart(i))
			photo_points += s.total
			exact += s.exact
			shown += 1 if s.shown else 0
			if best < 0 or s.exact > scores[best].exact:
				best = i
		scores.append(s)
	bonus = RoundRules.time_bonus(_time_left, shown)
	total = photo_points + bonus
	exact += bonus
	done = true


## How far the colours of this edit moved compared with the average of the other photos.
func _apart(i: int) -> float:
	var sum := Vector3.ZERO
	var n := 0
	for k in _photos.size():
		if _photos[k] and k != i:
			sum += _moved(k)
			n += 1
	return _moved(i).distance_to(sum / n) if n > 0 else 0.0


func _moved(k: int) -> Vector3:
	return Vector3(_now[k].warmth - _was[k].warmth, (_now[k].green - _was[k].green) * 1.5, _now[k].colour - _was[k].colour)
