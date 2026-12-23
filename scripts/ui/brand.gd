class_name Brand
extends RefCounted
## The mark and the wordmark, the same on every screen.


static func mark(size: float) -> TextureRect:
	return UiKit.icon("viewfinder", size, Color.WHITE)


## Capitals with air between them.
static func wide(text: String, size: int, weight := 500, gap := 0.32, color := Color.WHITE) -> Label:
	var l := UiKit.label(text, size, weight, color)
	var f := (UiKit.font(weight) as FontVariation).duplicate() as FontVariation
	f.spacing_glyph = roundi(size * gap)
	l.add_theme_font_override("font", f)
	return l
