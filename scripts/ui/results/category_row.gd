class_name CategoryRow
extends BaseButton
## One of the six scoring categories: points, a bar, and the main reason. Pressing it lists every
## line behind the points.

const TALL := 50.0
const SHORT := 34.0
const LINE := 20.0

var _name: Label
var _points: Label
var _reason: Label
var _lines: VBoxContainer
var _score: PhotoScore
var _category := ""
var _of := 1
var _got := 0
var _share := 0.0
var _open := false


func _init(title: String, of: int) -> void:
	_of = of
	focus_mode = FOCUS_ALL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	custom_minimum_size.y = TALL
	_name = UiKit.label(title, 14, 600)
	_points = UiKit.label("", 14, 680)
	_points.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_reason = UiKit.label("", 13, 460, UiKit.MUTED)
	_reason.clip_text = true
	_reason.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_lines = UiKit.column(0)
	for c: Control in [_name, _points, _reason, _lines]:
		add_child(c)
	for s: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
		s.connect(queue_redraw)
	resized.connect(_arrange)


func show_score(score: PhotoScore, category: String) -> void:
	_score = score
	_category = category
	_got = score.points[category]
	_reason.text = score.reason(category)
	tooltip_text = "Show every line behind these points"


## Only an open row has its lines; building them for all six would cost a frame per photo.
func _list_lines() -> void:
	for c in _lines.get_children():
		_lines.remove_child(c)
		c.queue_free()
	if not _open or _score == null:
		return
	for l in _score.lines:
		if l.category != _category:
			continue
		var row := UiKit.row(8)
		row.custom_minimum_size.y = LINE
		var what := UiKit.label(l.name if l.got > l.of * 0.8 else l.note, 13, 460, UiKit.MUTED if l.got > l.of * 0.8 else UiKit.TEXT)
		what.size_flags_horizontal = SIZE_EXPAND_FILL
		what.clip_text = true
		what.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(what)
		row.add_child(UiKit.label("%s of %d" % [("%.1f" % l.got).trim_suffix(".0"), l.of], 13, 560, UiKit.MUTED))
		_lines.add_child(row)


## `share` runs from 0 to 1 while the points are counted up.
func fill(share: float) -> void:
	_share = share
	_points.text = "%d of %d" % [roundi(_got * share), _of]
	_reason.modulate.a = clampf(share * 3.0 - 2.0, 0.0, 1.0)
	queue_redraw()


func open(on: bool, any: bool) -> void:
	_open = on
	_list_lines()
	_reason.visible = not any
	_lines.visible = on
	custom_minimum_size.y = (SHORT + _lines.get_child_count() * LINE + 4.0) if on else (SHORT if any else TALL)
	queue_redraw()


func _arrange() -> void:
	_name.position = Vector2(8, 3)
	_name.size = Vector2(size.x * 0.6, 20)
	_points.position = Vector2(size.x * 0.6, 3)
	_points.size = Vector2(size.x * 0.4 - 8, 20)
	_reason.position = Vector2(8, 31)
	_reason.size = Vector2(size.x - 16, 18)
	_lines.position = Vector2(8, 32)
	_lines.size = Vector2(size.x - 16, 0)


func _draw() -> void:
	if is_hovered() or has_focus() or _open:
		draw_style_box(UiKit.box(Color(1, 1, 1, 0.05 if not is_hovered() else 0.08), 8, 0, 0, UiKit.TEXT if has_focus() else Color.TRANSPARENT, 2 if has_focus() else 0), Rect2(Vector2.ZERO, size))
	var bar := Rect2(8, 25, size.x - 16, 4)
	draw_style_box(UiKit.flat(Color(1, 1, 1, 0.14), 2), bar)
	var part := _got / float(_of)
	bar.size.x *= part * _share
	if bar.size.x >= 4.0:
		draw_style_box(UiKit.flat(UiKit.BLUE if part >= 0.6 else UiKit.AMBER, 2), bar)
