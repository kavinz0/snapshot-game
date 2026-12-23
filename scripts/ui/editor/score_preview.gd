class_name ScorePreview
extends PanelContainer
## A rough rating of the open photo while it is being edited: stars and the one thing that would
## help most. Coarse on purpose, so the eye does the work and not the meter. It measures a quarter
## of the points the real scoring uses, a little each frame, and never delays a slider.

const BUDGET := 900 ## microseconds a frame
const POINTS := 720
const HELPS := ["lighting", "color", "technical", "creative"]

var _stars := StarRow.new(15)
var _tip: Label
var _photo: Photo
var _objective: Objective
var _edit: PhotoEdit
var _was: PhotoReader
var _now: PhotoReader
var _next: PhotoEdit


func _init() -> void:
	add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.INK, 0.86), 9, 11, 6, Color(1, 1, 1, 0.18)))
	mouse_filter = MOUSE_FILTER_IGNORE
	var line := UiKit.row(10)
	add_child(line)
	line.add_child(_stars)
	_tip = UiKit.label("", 13, 560)
	line.add_child(_tip)


## Call after every change. Only the latest edit is measured.
func rate(photo: Photo, objective: Objective, edit: PhotoEdit) -> void:
	visible = photo != null and photo.small != null
	if not visible:
		return
	if photo != _photo:
		_photo = photo
		_was = null
		_now = null
		_edit = null
	_objective = objective
	if _edit == null or not _edit.equals(edit):
		_next = edit.copy()


func busy() -> bool:
	return visible and (_next != null or _now != null)


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or not busy():
		return
	var until := Time.get_ticks_usec() + BUDGET
	while Time.get_ticks_usec() < until:
		if _now == null:
			if _next == null:
				return
			var box := PhotoScore.Frame.place(_photo.subject, _next) if not _photo.subject.is_empty() else Rect2()
			if _was == null or _edit == null or not _edit.frame().is_equal_approx(_next.frame()) or _edit.angle != _next.angle:
				var plain := _next.copy()
				plain.look = {}
				_was = PhotoReader.new(_photo.small, plain, box, POINTS)
			_edit = _next
			_next = null
			_now = PhotoReader.new(_photo.small, _edit, box, POINTS)
		elif not _was.done:
			_was.step(1)
		elif _now.step(1):
			_show()
			_now = null


func _show() -> void:
	var s := PhotoScore.judge(_photo, _objective, _now, _was, 0.0, _edit)
	_stars.value = PhotoScore.stars(s.before_half)
	var worst := {}
	for l in s.lines:
		if (l.category in HELPS or l.name == "Level") and l.name not in ["Focus", "Better than before"] and (worst.is_empty() or l.of - l.got > worst.of - worst.got):
			worst = l
	_tip.text = worst.note if worst.of - worst.got > 0.9 else "Looks good. Leave it like this"
	if s.objective_lost(_photo, _objective):
		_tip.text = s.reason("objective")
	reset_size()
