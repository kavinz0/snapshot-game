class_name StarRow
extends Control
## Zero to five stars in half steps, the way photographers rate their pictures.

const COUNT := 5

var value := 0.0: set = _set_value
var _star := 14.0
var _full := PackedVector2Array()
var _half := PackedVector2Array()


func _init(star := 14.0) -> void:
	_star = star
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_vertical = SIZE_SHRINK_CENTER
	custom_minimum_size = Vector2(star * COUNT + star * 0.18 * (COUNT - 1), star)
	for i in 10:
		var r := star * (0.5 if i % 2 == 0 else 0.215)
		var p := Vector2.from_angle(-PI * 0.5 + i * PI / 5.0) * r + Vector2(star, star * 1.04) * 0.5
		_full.append(p)
		if i >= 5 or i == 0: # the left side, closed along the middle
			_half.append(p)


func _set_value(v: float) -> void:
	v = clampf(snappedf(v, 0.5), 0.0, COUNT)
	if v != value:
		value = v
		queue_redraw()


func _draw() -> void:
	for i in COUNT:
		draw_set_transform(Vector2(i * _star * 1.18, 0))
		draw_colored_polygon(_full, UiKit.AMBER if value >= i + 1 else Color(1, 1, 1, 0.20))
		if value == i + 0.5:
			draw_colored_polygon(_half, UiKit.AMBER)
