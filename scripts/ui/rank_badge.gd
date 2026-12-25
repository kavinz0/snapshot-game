class_name RankBadge
extends Control
## The sign of a rank: a six-sided aperture in the colour of the tier, with a mark for each division.

var points := -1: ## -1 for somebody without a rank
	set(v):
		points = v
		queue_redraw()


func _init(size_px := 48.0, rank := -1) -> void:
	custom_minimum_size = Vector2(size_px, size_px)
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE
	points = rank


static func _six(middle: Vector2, radius: float, turn := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 7:
		out.append(middle + Vector2.UP.rotated(turn + TAU * i / 6.0) * radius)
	return out


func _draw() -> void:
	var r := minf(size.x, size.y) * 0.5
	var c := size * 0.5
	var color := Rank.color(points)
	draw_colored_polygon(_six(c, r).slice(0, 6), color.darkened(0.72))
	var outside := _six(c, r * 0.94)
	draw_polyline(outside, color, maxf(r * 0.10, 1.5), true)
	var hole := _six(c, r * 0.36, 0.42)
	for i in 6: # the blades: from each corner past the opening
		draw_colored_polygon(PackedVector2Array([outside[i].lerp(c, 0.14), outside[i + 1].lerp(c, 0.14), hole[i + 1], hole[i]]), color.darkened(0.12 + 0.085 * i))
		draw_line(outside[i].lerp(c, 0.12), hole[i], color.darkened(0.72), maxf(r * 0.05, 1.0), true)
	if points < 0:
		return
	var marks: int = {"III": 1, "II": 2, "I": 3, "": 0}[Rank.of(points).division]
	for i in marks:
		draw_circle(c + Vector2((i - (marks - 1) * 0.5) * r * 0.21, 0), r * 0.085, color.lightened(0.45), true, -1.0, true)
	if marks == 0: # Apex: a bright pupil
		draw_circle(c, r * 0.17, color.lightened(0.55), true, -1.0, true)
