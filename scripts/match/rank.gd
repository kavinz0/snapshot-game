class_name Rank
extends RefCounted
## Names, steps and colours of the ranks. A rank is one number, as on the server that works it out
## (web/match/rating.mjs): 0 is Bronze III with 0 RR, and every division has 100. This file only
## says what the number is called.

const FILE := "res://data/ranked.json"
const COLORS := {"bronze": Color("d0915f"), "silver": Color("c4ced9"), "gold": Color("ffcb52"), "platinum": Color("74e0cf"), "diamond": Color("86b8ff"), "elite": Color("bf95ff"), "apex": Color("ff7d92")}

static var _data := {}


static func file() -> Dictionary:
	if _data.is_empty():
		_data = (load(FILE) as JSON).data
	return _data


## {tier, division, rr, next}; next is the title of the next step, "" in the last tier.
static func of(points: int) -> Dictionary:
	var d := file()
	var each := int(d.division_points)
	var top: int = (d.tiers.size() - 1) * d.divisions.size()
	var step := mini(points / each, top)
	return {"tier": d.tiers[step / d.divisions.size()], "division": "" if step == top else d.divisions[step % d.divisions.size()], "rr": points - step * each, "next": "" if step == top else title((step + 1) * each)}


## "Gold II". Below 0 there is no rank yet.
static func title(points: int) -> String:
	if points < 0:
		return "Unranked"
	var r := of(points)
	return (str(r.tier).capitalize() + " " + r.division).strip_edges()


static func color(points: int) -> Color:
	return COLORS[of(points).tier] if points >= 0 else UiKit.MUTED


## What the server calls null is -1 here.
static func points_of(d: Dictionary, key := "points") -> int:
	return int(d[key]) if d.get(key) != null else -1


## "78 / 100 RR", in the last tier "345 RR"
static func progress(points: int) -> String:
	var r := of(points)
	return "%d / %d RR" % [r.rr, int(file().division_points)] if r.next != "" else "%d RR" % r.rr
