class_name DeleteLine
extends HBoxContainer
## A line in the settings that deletes something on the server. Asks first.

signal really

var text := UiKit.label("", 16, 480)
var button := UiKit.button("", false, 15)

var _sure := false


func _init() -> void:
	add_theme_constant_override("separation", 14)
	custom_minimum_size.y = 32
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(text)
	button.pressed.connect(func() -> void:
		if _sure:
			button.text = "Deleting…"
			button.disabled = true
			really.emit()
		else:
			_sure = true
			button.text = "Really delete all?")
	add_child(button)


func offer(what: String, there: bool) -> void:
	text.text = what
	visible = there
	_ask()


## What came of it; `last` when there is nothing left to delete.
func tell(what: String, last: bool) -> void:
	_ask()
	button.visible = not last
	text.text = what


func _ask() -> void:
	_sure = false
	button.text = "Delete all"
	button.visible = true
	button.disabled = false
