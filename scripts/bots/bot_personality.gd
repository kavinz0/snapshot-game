class_name BotPersonality
extends RefCounted
## What one bot is like: a tier (how well it judges) mixed with a style (what it cares about).
## Only numbers from data/bots.json; none of them is a rule of the game.

const FILE := "res://data/bots.json"

static var _data: Dictionary = {}

var tier := ""
var style := ""
var title := "" ## the name others see, next to the label "Bot"

var think := 0.3 ## seconds between two decisions
var hesitate := [0.5, 1.5] ## seconds to read the list and make up its mind
var reaction := [0.4, 0.8]
var patience := 2.0 ## seconds with a view that does not work
var mistakes := 0.0 ## how often it presses the shutter too early
var sight := 1.0 ## how small something may look and still be noticed
var knows := 1.0 ## share of the park's sights whose exact place it remembers
var rumour := 5.0 ## how far off, in metres, its idea of the others is
var route := "near"
var sprints := 0.8
var spots := 30 ## how many places it considers before it goes
var fill := [0.4, 0.7] ## how much of the frame a subject should take
var thirds := 0.0 ## how often it uses the rule of thirds
var light := 0.0 ## how much it cares where the sun is
var turn := 240.0 ## degrees a second
var aim_error := 0.1 ## share of the picture
var shake := 0.3
var sharp := 0.6 ## how sharp is sharp enough
var edit := {}
var likes := {} ## seconds of detour that something is worth: animal, ruled, shared; far: a share of the way


static func file() -> Dictionary:
	if _data.is_empty():
		_data = (load(FILE) as JSON).data
	return _data


static func tiers() -> Array:
	return file().tiers.keys()


static func styles() -> Array:
	return file().styles.keys()


static func make(tier_id: String, style_id: String, number := 0) -> BotPersonality:
	var b := BotPersonality.new()
	b.tier = tier_id if file().tiers.has(tier_id) else "casual"
	b.style = style_id if file().styles.has(style_id) else "explorer"
	b.title = file().names[posmod(number, file().names.size())]
	var t: Dictionary = file().tiers[b.tier]
	for key: String in t:
		if key in b:
			b.set(key, t[key])
	b.edit = t.edit.duplicate()
	var s: Dictionary = file().styles[b.style]
	for key: String in ["patience", "spots", "aim_error"]:
		b.set(key, b.get(key) * s.get(key, 1.0))
	b.reaction = [t.reaction[0] * s.get("reaction", 1.0), t.reaction[1] * s.get("reaction", 1.0)]
	b.sprints = minf(b.sprints * s.get("sprints", 1.0), 1.0)
	b.edit.sliders = int(t.edit.sliders) + int(s.get("sliders", 0))
	b.likes = {"animal": s.get("animal", 0.0), "ruled": s.get("ruled", 0.0), "shared": s.get("shared", 0.0), "far": s.get("far", 0.0)}
	return b
