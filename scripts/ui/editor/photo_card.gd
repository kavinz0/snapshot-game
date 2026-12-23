class_name PhotoCard
extends BaseButton
## A small developed photo you can press: filmstrip, quick presets, inventory and review.

var caption := "": set = _set_caption
var badge := "": set = _set_badge ## the key that selects it
var chosen := false: set = _set_chosen
var done := false: set = _set_done
var view := PhotoView.new()

var _label: Label
var _badge: Label
var _tick: PanelContainer
var _missed: VBoxContainer
var _footer: Control
var _press := 0.0
const INSET := 5.0
const CAPTION := 22.0


func _init(height := 100.0) -> void:
	custom_minimum_size = Vector2(0, height)
	focus_mode = FOCUS_NONE
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	view.corner = 7.0
	add_child(view)
	_missed = UiKit.column(4)
	_missed.alignment = BoxContainer.ALIGNMENT_CENTER
	var cross := UiKit.icon("missed", 22, UiKit.MUTED)
	cross.size_flags_horizontal = SIZE_SHRINK_CENTER
	_missed.add_child(cross)
	var word := UiKit.label("Missed", 13, 560, UiKit.MUTED)
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_missed.add_child(word)
	add_child(_missed)
	_label = UiKit.label("", 13, 600)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.clip_text = true
	_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_label)
	_badge = UiKit.label("", 11, 680)
	_badge.add_theme_stylebox_override("normal", UiKit.box(Color(0.05, 0.06, 0.07, 0.72), 5, 6, 1, Color.TRANSPARENT, 0))
	_badge.visible = false
	add_child(_badge)
	_tick = UiKit.panel(UiKit.box(UiKit.GREEN, 9, 3, 3, Color.TRANSPARENT, 0))
	_tick.add_child(UiKit.icon("done", 12, UiKit.INK))
	_tick.visible = false
	add_child(_tick)
	button_down.connect(func() -> void: _press_to(1.0))
	button_up.connect(func() -> void: _press_to(0.0))
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _ready() -> void:
	resized.connect(_arrange)
	_arrange()


func show_photo(photo: Photo, edit: PhotoEdit) -> void:
	view.show_photo(photo, edit)
	view.visible = photo != null
	_missed.visible = photo == null


func _set_caption(text: String) -> void:
	caption = text
	_label.text = text
	tooltip_text = text
	_arrange()


## Puts something of its own below the photo instead of a caption.
func set_footer(what: Control) -> void:
	_footer = what
	add_child(what)
	_arrange()


func _set_badge(text: String) -> void:
	badge = text
	_badge.text = text
	_badge.visible = text != ""


func _set_chosen(on: bool) -> void:
	if chosen != on:
		chosen = on
		queue_redraw()


func _set_done(on: bool) -> void:
	done = on
	_tick.visible = on


func _press_to(amount: float) -> void: # answers on the way down, not on release
	var t := create_tween()
	t.tween_method(func(v: float) -> void:
		_press = v
		pivot_offset = size * 0.5
		scale = Vector2.ONE * (1.0 - v * 0.03), _press, amount, 0.07 if amount > 0.0 else 0.12)


func _arrange() -> void:
	var inner := Rect2(Vector2.ONE * INSET, size - Vector2.ONE * INSET * 2.0)
	var text_room := CAPTION if caption != "" or _footer else 0.0
	view.position = inner.position
	view.size = Vector2(inner.size.x, maxf(inner.size.y - text_room, 1.0))
	_missed.position = view.position
	_missed.size = view.size
	_label.position = Vector2(inner.position.x + 4, inner.end.y - text_room)
	_label.size = Vector2(inner.size.x - 8, text_room)
	if _footer:
		_footer.position = _label.position
		_footer.size = _label.size
	_badge.position = inner.position + Vector2(5, 5)
	_badge.reset_size()
	_tick.reset_size()
	_tick.position = Vector2(inner.end.x - _tick.size.x - 5, inner.position.y + 5)


func _draw() -> void:
	var line := Color(1, 1, 1, 0.42 if is_hovered() and not disabled else 0.20)
	draw_style_box(UiKit.box(UiKit.RAISED if caption != "" or _footer or _missed.visible else Color(0, 0, 0, 0), 11, 0, 0, UiKit.BLUE if chosen else line, 3 if chosen else 1), Rect2(Vector2.ZERO, size) if chosen else Rect2(Vector2.ONE * 3.0, size - Vector2.ONE * 6.0))
