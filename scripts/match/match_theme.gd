class_name MatchTheme
extends RefCounted
## What a match is about. Everything comes from data/themes.json, which the match server reads too.
## A theme narrows the list of objectives; how five of them are drawn stays the same.

const FILE := "res://data/themes.json"

static var _all: Array[MatchTheme] = []
static var _again: Array = []
static var _parks := {}

var id := ""
var title := ""
var line := ""
var map := ""
var direction: Array = [] ## a few words each: what it is about
var concepts: Array = [] ## advice for whoever plays it
var subjects: Array = [] ## the kinds of things it asks for
var surroundings: Array = []
var picture := ""
var alt := "" ## what the picture shows, in words
var objectives: Array = []
var casual := false
var ranked := false
var needs := "" ## why nobody can play it yet


static func all() -> Array[MatchTheme]:
	if _all.is_empty():
		var file: Dictionary = (load(FILE) as JSON).data
		_again = file.again
		_parks = file.parks
		for key: String in file.themes:
			var t := MatchTheme.new()
			t.id = key
			for p: String in file.themes[key]:
				t.set(p, file.themes[key][p])
			_all.append(t)
	return _all


static func playable(for_ranked := false) -> Array[MatchTheme]:
	return all().filter(func(t: MatchTheme) -> bool: return t.ranked if for_ranked else t.casual)


## The version of a map. It rises with every change that makes a stored photo look different.
static func park(of_map := "evergreen") -> int:
	all()
	return int(_parks.get(of_map, 0))


## null for a name that does not exist, or no name.
static func named(key: String) -> MatchTheme:
	for t in all():
		if t.id == key:
			return t
	return null


## The objectives a match with this theme can ask for.
func pool() -> Array:
	return ObjectiveGenerator.catalog().filter(func(c: Dictionary) -> bool: return c.id in objectives)


## How likely this theme is compared with one that was not played lately. Never zero.
func weight(recent: Array) -> float:
	var i := recent.find(id)
	return 1.0 if i < 0 or i >= _again.size() else float(_again[i])


## `recent` names the themes played last, newest first.
static func pick(recent: Array, rng: RandomNumberGenerator) -> MatchTheme:
	var some := playable()
	return some[rng.rand_weighted(PackedFloat32Array(some.map(func(t: MatchTheme) -> float: return t.weight(recent))))]


static func remember(recent: Array, played: String) -> Array[String]:
	all()
	var out: Array[String] = [played]
	for r: String in recent:
		if r != played and out.size() < _again.size():
			out.append(r)
	return out


## A few themes to choose from, those that were not played lately first, otherwise in a new order
## each time.
static func suggest(recent: Array, count: int) -> Array[MatchTheme]:
	var some := playable()
	some.shuffle()
	some.sort_custom(func(a: MatchTheme, b: MatchTheme) -> bool: return a.weight(recent) > b.weight(recent))
	return some.slice(0, count)


## The daily challenge goes through the themes in turn, the same one for everybody.
static func of_day(day: String) -> MatchTheme:
	var some := playable()
	return some[posmod(Time.get_unix_time_from_datetime_string(day) / 86400, some.size())]
