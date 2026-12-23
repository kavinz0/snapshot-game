class_name EditSession
extends RefCounted
## The rules of one editing phase: five photos, their edits, copy and paste, undo, and the lock at
## the end. Knows nothing about the screen, so tests and later the server can drive it directly.

signal edited ## any photo's edit changed
signal selection_changed
signal locked_now

const HISTORY := 200

var photos: Array[Photo] = []
var edits: Array[PhotoEdit] = []
var opened: Array[bool] = []
var confirmed: Array[bool] = []
var selected := 0
var clipboard := {}
var copied := false
var locked := false
var time_left := 0.0 ## when it was submitted
var linked := false ## preset workshop: one look drives every photo
var touched: Array[int] = [] ## photos the last change reached, so the screen redraws only those

var _history: Array[Dictionary] = []
var _at := 0
var _open_tag := "" ## a drag or a run of key presses is one step to undo


func _init(from: Array[Photo] = []) -> void:
	photos = from
	for p in photos:
		var e := PhotoEdit.new()
		if p and not p.look.is_empty():
			e.set_look(PhotoEdit.clean_look(p.look))
		edits.append(e)
		opened.append(false)
		confirmed.append(false)
	for i in photos.size():
		if photos[i] != null:
			selected = i
			break
	if not photos.is_empty():
		opened[selected] = true


## The same phase with other photos, when one of them turned out not to count.
static func carry_on(with: Array[Photo], from: EditSession) -> EditSession:
	var out := EditSession.new(with)
	for i in with.size():
		var was := from.photos.find(with[i]) if with[i] else -1
		if was >= 0:
			out.edits[i] = from.edits[was]
			out.opened[i] = from.opened[was]
			out.confirmed[i] = from.confirmed[was]
			if was == from.selected:
				out.selected = i
	return out


func current() -> PhotoEdit:
	return edits[selected]


func can_edit() -> bool:
	return not locked and photos[selected] != null


func select(i: int) -> void:
	if i < 0 or i >= photos.size() or i == selected or locked:
		return
	seal()
	selected = i
	opened[i] = true
	selection_changed.emit()


# --- changes --------------------------------------------------------------------------------

func _targets() -> Array[int]:
	if linked:
		return every_photo()
	return [selected] as Array[int]


func every_photo() -> Array[int]:
	var out: Array[int] = []
	for i in photos.size():
		if photos[i] != null:
			out.append(i)
	return out


## Applies `change` to some edits as one step. Steps with the same tag join up until seal().
func _step(label: String, targets: Array[int], tag: String, change: Callable) -> bool:
	if locked:
		return false
	targets = targets.filter(func(i: int) -> bool: return photos[i] != null)
	var before: Array[PhotoEdit] = []
	var moved := false
	for i in targets:
		before.append(edits[i].copy())
		change.call(edits[i])
		moved = moved or not edits[i].equals(before[-1])
	if not moved:
		return false
	var after: Array[PhotoEdit] = []
	for i in targets:
		after.append(edits[i].copy())
		confirmed[i] = false
	if tag != "" and tag == _open_tag and _at == _history.size() and _at > 0:
		_history[-1].after = after
	else:
		_history.resize(_at)
		_history.append({"label": label, "targets": targets, "before": before, "after": after})
		if _history.size() > HISTORY:
			_history.pop_front()
		_at = _history.size()
	_open_tag = tag
	touched = targets
	edited.emit()
	return true


## Ends the current drag or run of key presses, so the next change is its own step.
func seal() -> void:
	_open_tag = ""


func adjust(id: String, to: float) -> bool:
	return _step(PhotoEdit.ADJUSTMENTS[id].label, _targets(), "adjust:%s:%d" % [id, selected], func(e: PhotoEdit) -> void: e.adjust(id, to))


func apply_look(look: Dictionary, label: String, to_all := false) -> bool:
	seal()
	if to_all and not locked: # one look for everything is a plan, not something forgotten
		opened.fill(true)
	return _step(label, every_photo() if to_all else _targets(), "", func(e: PhotoEdit) -> void: e.set_look(look))


func shape(label: String, change: Callable) -> bool:
	return _step(label, [selected] as Array[int], "shape:%s:%d" % [label, selected], change)


func reset() -> bool:
	seal()
	return _step("Reset", _targets(), "", func(e: PhotoEdit) -> void: e.become(PhotoEdit.new()))


## Crop and rotation stay behind: they belong to one picture, not to a style.
func copy() -> bool:
	if not can_edit():
		return false
	clipboard = current().look.duplicate()
	copied = true
	return true


func paste(to_all := false) -> bool:
	return copied and apply_look(clipboard, "Paste", to_all)


func can_undo() -> bool:
	return not locked and _at > 0


func can_redo() -> bool:
	return not locked and _at < _history.size()


## Undoes one step and shows the photo it belongs to. Returns the step's name, or "".
func undo() -> String:
	if not can_undo():
		return ""
	_at -= 1
	return _travel(_history[_at], "before")


func redo() -> String:
	if not can_redo():
		return ""
	_at += 1
	return _travel(_history[_at - 1], "after")


func _travel(step: Dictionary, side: String) -> String:
	seal()
	for k in step.targets.size():
		edits[step.targets[k]].become(step[side][k])
	if selected not in step.targets:
		select(step.targets[0])
	touched = step.targets
	edited.emit()
	return step.label


# --- finishing ------------------------------------------------------------------------------

## Marks this photo as done and moves to the next one that is not. False when all are done.
func confirm() -> bool:
	if locked:
		return false
	confirmed[selected] = true
	seal()
	for k in range(1, photos.size()):
		var i := (selected + k) % photos.size()
		if photos[i] != null and not confirmed[i]:
			select(i)
			return true
	touched = []
	edited.emit()
	return false


func not_opened() -> int:
	return every_photo().filter(func(i: int) -> bool: return not opened[i]).size()


## Locks everything for good. Nothing can change an edit after this.
func submit(left: float) -> void:
	if locked:
		return
	seal()
	locked = true
	time_left = maxf(left, 0.0)
	for i in every_photo():
		photos[i].edit = edits[i]
	locked_now.emit()
