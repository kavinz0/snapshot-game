class_name Presets
extends RefCounted
## The player's three quick presets. Everyone has exactly three slots and any look can be made by
## hand, so a preset saves time but never adds anything a slider cannot do.

const NAME_LENGTH := 12 ## what fits under a quick preset
const DEFAULTS := [
	{"name": "Golden Hour", "look": {"exposure": 0.1, "contrast": 12, "highlights": -20, "shadows": 18, "saturation": 12, "temperature": 34, "tint": 6, "sharpness": 12, "vignette": 16}},
	{"name": "Cool Tone", "look": {"contrast": 12, "highlights": -14, "shadows": 12, "saturation": -12, "temperature": -84, "tint": -6, "sharpness": 12, "vignette": 14}},
	{"name": "Vibrant", "look": {"exposure": 0.1, "contrast": 16, "highlights": -12, "shadows": 14, "saturation": 38, "temperature": 4, "sharpness": 20, "vignette": 6}},
]


static func defaults() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d: Dictionary in DEFAULTS:
		out.append({"name": d.name, "look": PhotoEdit.clean_look(d.look)})
	return out


## Reads saved presets. Anything missing or damaged falls back to the original in that slot.
static func clean(from: Variant) -> Array[Dictionary]:
	var out := defaults()
	if from is Array:
		for i in mini(from.size(), out.size()):
			if from[i] is Dictionary:
				if from[i].get("name") is String:
					out[i].name = clean_name(from[i].name, out[i].name)
				if from[i].get("look") is Dictionary:
					out[i].look = PhotoEdit.clean_look(from[i].look)
	return out


static func clean_name(text: String, fallback: String) -> String:
	var t := text.strip_escapes().strip_edges().left(NAME_LENGTH).strip_edges()
	return t if t != "" else fallback
