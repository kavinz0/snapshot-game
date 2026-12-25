class_name Ranks
extends Node
## What the server knows about this player in ranked play. Only the server works ranks out; without
## an answer from it the game does not mention ranked play at all. See documentation/RANKED.md.

signal changed
signal gone(why: String) ## "" when everything about this player was deleted

var url := "http" + NetClient.default_url().trim_prefix("ws")
var profile := {"offered": false} ## {offered, season: {number, ends}, placements, player, matches, seasons}

var _asked := 0


func _init() -> void:
	process_mode = PROCESS_MODE_ALWAYS


func look() -> void:
	_asked += 1
	var mine := _asked
	NetClient.ask(self, url, {"rank": Settings.rank_code}, func(status: int, m: Dictionary) -> void:
		if mine == _asked: # only the newest answer counts
			profile = m if status == 200 and m.get("offered") is bool else {"offered": false}
			changed.emit())


func forget() -> void:
	NetClient.ask(self, url, {"forget_rank": Settings.rank_code}, func(status: int, m: Dictionary) -> void:
		if status == 200:
			Settings.forget_rank()
			look()
		gone.emit("" if status == 200 else str(m.get("why", "not now"))))
