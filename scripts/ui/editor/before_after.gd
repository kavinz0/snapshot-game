class_name BeforeAfter
extends PanelContainer
## The Before / After switch on a photo.

signal changed(original: bool)

var original := false: set = _set_original
var _halves: Array[Button] = []


func _init() -> void:
	add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.INK, 0.86), 10, 3, 3, Color(1, 1, 1, 0.22)))
	var two := UiKit.row(0)
	add_child(two)
	for text in ["Before", "After"]:
		var b := Button.new()
		b.text = text
		b.focus_mode = FOCUS_NONE
		b.custom_minimum_size = Vector2(76, 30)
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.add_theme_font_override("font", UiKit.font(600))
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(func() -> void: changed.emit(text == "Before"))
		two.add_child(b)
		_halves.append(b)
	_set_original(false)


func _set_original(on: bool) -> void:
	if on == original and is_inside_tree():
		return
	original = on
	for i in 2:
		var lit := (i == 0) == on
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			_halves[i].add_theme_stylebox_override(state, UiKit.flat(Color.WHITE if lit else (Color(1, 1, 1, 0.12) if state == "hover" else Color.TRANSPARENT), 7))
		for c in ["font_color", "font_hover_color", "font_pressed_color"]:
			_halves[i].add_theme_color_override(c, UiKit.INK if lit else UiKit.TEXT)
