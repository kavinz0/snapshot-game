class_name BotEditingBrain
extends RefCounted
## Edits photos in the real editor. The bot looks at the picture as it is and follows rules of thumb
## that any photographer knows: too dark, so brighter; flat, so more contrast. It never asks for the
## points of a photo. Lower tiers judge less exactly, know fewer sliders and need more time for each.

## What a good picture looks like: how to measure it, what is right, which slider helps, and how far
## the slider moves (in its own units) for a difference of 1. "most" is as far as it goes before a
## careful person would say that it looks overdone; beginners go further (see "bold").
const THUMB := [
	{"see": "light", "right": [0.46, 0.55], "slider": "exposure", "by": 5.0, "most": 0.85},
	{"see": "clipped", "right": [0.0, 0.01], "slider": "highlights", "by": -900.0, "most": 0.65},
	{"see": "subject_light", "right": [0.50, 0.63], "slider": "shadows", "by": 150.0, "most": 0.65},
	{"see": "range", "right": [0.70, 0.88], "slider": "contrast", "by": 110.0, "most": 0.48},
	{"see": "colour", "right": [0.23, 0.34], "slider": "saturation", "by": 160.0, "most": 0.42},
	{"see": "warmth", "right": [-0.05, 0.27], "slider": "temperature", "by": -130.0, "most": 0.5},
]
const EYE := 700 ## points of the picture that it takes in, fewer than the judges measure

var _session: EditSession
var _like: Dictionary
var _rng: RandomNumberGenerator
var _wait := 0.0
var _order: Array[int] = []
var _todo: Array[Dictionary] = []
var _pass := 0
var _reader: PhotoReader
var _spare := 0.0


func _init(session: EditSession, like: BotPersonality, rng: RandomNumberGenerator) -> void:
	_session = session
	_like = like.edit
	_rng = rng
	_order = session.every_photo()
	_wait = _pause() # first a look at all of them
	_spare = rng.randf_range(_like.spare[0], _like.spare[1])
	if rng.randf() < _like.preset and not _order.is_empty():
		var looks := Presets.defaults()
		var look: Dictionary = looks[rng.randi() % looks.size()]
		_todo.append({"look": look.look, "name": look.name})
		_like = _like.duplicate()
		_like.passes = 0


func _pause() -> float:
	return _rng.randf_range(_like.action[0], _like.action[1])


## Goes on for `delta` seconds. True when something changed; at the end it submits. In a `hurry` it
## sends in what it has, but earns no more for the time than if it had gone on as planned.
func step(delta: float, left: float, hurry := false) -> bool:
	_wait -= delta
	if _reader:
		_reader.step(6) # looking takes a few frames
	if hurry and _wait > 1.5:
		_wait = 1.5
	if hurry and _wait <= 0.0:
		_session.submit(minf(left, _spare))
		return true
	if _wait > 0.0 and left > 1.5:
		return false
	if left <= _spare or left < 1.5 or (_order.is_empty() and _todo.is_empty()):
		_session.submit(left)
		return true
	if not _todo.is_empty():
		_wait = _pause()
		return _do(_todo.pop_front())
	if _reader == null:
		_session.select(_order[0])
		var p := _session.photos[_order[0]]
		var e := _session.edits[_order[0]]
		_reader = PhotoReader.new(p.small, e, PhotoScore.Frame.place(p.subject, e) if not p.subject.is_empty() else Rect2(), EYE)
		return false
	if not _reader.done:
		return false
	_judge()
	_reader = null
	_pass += 1
	if _pass >= int(_like.passes):
		_pass = 0
		_order.pop_front()
	return false


func _do(what: Dictionary) -> bool:
	if what.has("look"):
		return _session.apply_look(what.look, what.name, true)
	if what.has("crop"):
		return _session.shape("Crop", func(e: PhotoEdit) -> void: e.set_crop(what.crop))
	return _session.adjust(what.slider, what.to)


## Compares what it sees with what it likes, and plans the few moves that matter most.
func _judge() -> void:
	var e := _session.current()
	var seen := {"light": _reader.light, "clipped": _reader.clipped, "subject_light": _reader.subject_light, "range": _reader.bright_end - _reader.dark_end, "colour": _reader.colour, "warmth": _reader.warmth}
	var moves: Array[Dictionary] = []
	for t: Dictionary in THUMB:
		var off: float = _off(seen[t.see] * (1.0 + _rng.randfn(0.0, _like.eye) * 0.5), t.right)
		if absf(off) < 0.008:
			continue
		var most: float = t.most * PhotoEdit.ADJUSTMENTS[t.slider].span * _like.bold
		var to: float = clampf(e.value(t.slider) + off * t.by * _rng.randf_range(1.0 - _like.eye, 1.0 + _like.eye), -most, most)
		moves.append({"slider": t.slider, "to": to, "much": absf(off * t.by) / PhotoEdit.ADJUSTMENTS[t.slider].span})
	moves.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.much > b.much)
	_todo.append_array(moves.slice(0, int(_like.sliders)))
	if _pass == 0 and _rng.randf() < _like.crop:
		var crop := _better_crop()
		if crop.has_area():
			_todo.append({"crop": crop})


## How much is missing to what is right; 0 inside of it.
static func _off(x: float, right: Array) -> float:
	return right[0] - x if x < right[0] else (right[1] - x if x > right[1] else 0.0)


## A tighter frame around a subject that is small, with the subject on a third.
func _better_crop() -> Rect2:
	var p := _session.photos[_session.selected]
	if p.subject.is_empty() or p.mirror.x >= 0.0:
		return Rect2()
	var box := PhotoScore.Frame.place(p.subject, PhotoEdit.new())
	var span := maxf(box.size.x, box.size.y)
	if span > 0.42 or span <= 0.01:
		return Rect2()
	var size := clampf(span / 0.5, 0.62, 1.0)
	var c := box.get_center()
	var third := 1.0 / 3.0 if c.x < 0.5 else 2.0 / 3.0
	var at := Vector2(clampf(c.x - size * third, 0.0, 1.0 - size), clampf(c.y - size * 0.5, 0.0, 1.0 - size))
	return Rect2(at, Vector2.ONE * size)
