class_name MatchConfig
extends RefCounted
## How long a match is and how hard its objectives are. Every timer, countdown, sound cue and the
## match server take their numbers from data/match_modes.json through this class. Everyone in a
## match plays the same config, so a rank can change the challenge but never one player's chances.

const FILE := "res://data/match_modes.json"
const SECONDS_PER_SHOT := 1.7
const RUN_SPEED := 7.0 ## metres a second while weaving, below the sprint speed

static var _data: Dictionary = {}

var id := ""
var title := ""
var ranked := false
var open := false ## may players start it today?
var countdown := 3.0
var photo_seconds := 90.0
var edit_seconds := 120.0
var time_fragment := false ## the power-up that gives three more seconds; never in ranked play
var flash_seconds := 2.0 ## how long another player can lock this camera
var flash_safe := 6.0 ## how long nobody can do it again afterwards
var flash_rest := 8.0 ## how long the one who did it has to wait
var flash_reach := 30.0 ## metres

var shared: Array = ["animal", "landmark"] ## what kind of thing each shared objective is, one or two
var exhaust_seconds := 12.0 ## how long a photographed subject is out of reach for everybody
var recover_seconds := 1.5 ## the last part of it, when it visibly comes back
var exhaustible: Array = [] ## families of which the park has several, so one can be out of reach for a while

# Difficulty. Each number changes the match in one way and is the same for every player.
var route_min := 80.0 ## metres between subjects, shortest way round
var route_max := 200.0
var living_subjects := 2 ## how many of the five objectives can move
var complexity := 12 ## what the levels of the five objectives should add up to
var min_size := 0.0 ## how much of the frame a subject must fill, on top of the normal rule
var wildlife_speed := 1.0
var wildlife_predictability := 1.0 ## 1 keeps a steady pace, 0 speeds up and slows down a lot
var mood := "golden_hour"


static func file() -> Dictionary:
	if _data.is_empty():
		_data = (load(FILE) as JSON).data
	return _data


static func ids() -> Array:
	return file().modes.keys()


## The named mode. An unknown name gives the default, so an old link can never break a match.
static func named(mode: String = "", difficulty := "") -> MatchConfig:
	var all: Dictionary = file().modes
	var c := MatchConfig.new()
	c.id = mode if all.has(mode) else str(file().default)
	var m: Dictionary = all[c.id]
	c.title = m.title
	c.ranked = m.get("ranked", false)
	c.open = m.get("open", false)
	c.time_fragment = m.get("time_fragment", false) and not c.ranked
	c.flash_seconds = float(file().flash.seconds)
	c.flash_safe = float(file().flash.safe_seconds)
	c.flash_rest = float(file().flash.cooldown_seconds)
	c.flash_reach = float(file().flash.reach)
	c.shared = file().competition.shared
	c.exhaustible = file().competition.exhaustible
	c.exhaust_seconds = float(file().competition.exhaust_seconds)
	c.recover_seconds = float(file().competition.recover_seconds)
	c.countdown = float(file().countdown_seconds)
	c.photo_seconds = maxf(float(m.photo_seconds), 5.0)
	c.edit_seconds = maxf(float(m.edit_seconds), 5.0)
	var d: Dictionary = file().difficulties[difficulty if difficulty != "" else str(m.difficulty)]
	for key: String in d:
		c.set(key, d[key])
	return c


## The longest route that still leaves time for five photos, however short the match.
func route_limit() -> float:
	return minf(route_max, (photo_seconds - 5.0 * SECONDS_PER_SHOT) * RUN_SPEED * 0.8)


## How tense the clock should be: 0 calm, 1 building, 2 last ten seconds, 3 last five.
func tension(left: float) -> int:
	return 0 if left > builds_at() else (1 if left > 10.0 else (2 if left > 5.0 else 3))


## When editing starts to feel urgent: the last quarter, but never less than 15 s before the end.
func builds_at() -> float:
	return clampf(edit_seconds * 0.25, 15.0, 30.0)


## Whole seconds at which the players are told how much is left, before the last ten.
static func notices(total: float) -> Array[int]:
	var out: Array[int] = []
	for s in [60, 30]:
		if total >= s * 1.4:
			out.append(s)
	return out


## "1:30"
static func clock_text(left: float) -> String:
	var s := ceili(left)
	return "%d:%02d" % [s / 60, s % 60]
