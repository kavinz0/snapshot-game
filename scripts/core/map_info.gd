class_name MapInfo
extends RefCounted
## What the menu and the loading screen say about a map. Everything comes from data/maps.json.

const FILE := "res://data/maps.json"

static var _maps := {}
static var _tips: Array = []
static var _last_tip := ""

var id := ""
var title := ""
var line := ""
var environment := ""
var time := ""
var weather := ""
var tips: Array = []
var files := "" ## the folder with everything this map needs
var scene := ""
var picture := "" ## without its ending; the picture's map of water and leaves lies beside it
var open: bool: ## the map exists
	get: return scene != ""


static func _read() -> void:
	if not _maps.is_empty():
		return
	var all: Dictionary = (load(FILE) as JSON).data
	_tips = all.tips
	for key: String in all.maps:
		var m := MapInfo.new()
		m.id = key
		for p: String in all.maps[key]:
			m.set(p, all.maps[key][p])
		_maps[key] = m


static func ids() -> Array:
	_read()
	return _maps.keys()


## An unknown name gives the first map, so an old link never breaks.
static func named(key: String) -> MapInfo:
	_read()
	return _maps.get(key, _maps.values()[0])


## A photography tip, this map's own ones included, and never the last one again.
func next_tip() -> String:
	var all := (_tips + tips).filter(func(t: String) -> bool: return t != _last_tip)
	_last_tip = all.pick_random()
	return _last_tip
