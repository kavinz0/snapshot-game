class_name Contest
extends RefCounted
## Which subjects are out of reach because somebody has just photographed them for an objective that
## everybody shares. The match server decides; this file only remembers the moment it named, on the
## match clock, so every device shows the same and nothing can stay locked.

enum State { AVAILABLE, CAPTURED, EXHAUSTED, RECOVERING }

const CAPTURED_FOR := 0.6 ## seconds in which the capture itself is shown

var config: MatchConfig
var _taken := {} ## subject id -> {by, until}


func _init(c: MatchConfig) -> void:
	config = c


func clear() -> void:
	_taken.clear()


func hear(id: String, by: int, until: float) -> void:
	_taken[id] = {"by": by, "until": until}


func forget(id: String) -> void:
	_taken.erase(id)


## The server's whole list, for whoever has missed something.
func sync(all: Dictionary) -> void:
	_taken.clear()
	for id: String in all:
		hear(id, int(all[id].by), all[id].until)


func left(id: String, time: float) -> float:
	return maxf(_taken[id].until - time, 0.0) if _taken.has(id) else 0.0


func is_free(id: String, time: float) -> bool:
	return left(id, time) <= 0.0


## Who took it, or -1.
func by(id: String) -> int:
	return _taken[id].by if _taken.has(id) else -1


func state(id: String, time: float) -> State:
	var l := left(id, time)
	if l <= 0.0:
		return State.AVAILABLE
	if l <= config.recover_seconds:
		return State.RECOVERING
	return State.CAPTURED if l > config.exhaust_seconds - CAPTURED_FOR else State.EXHAUSTED


func busy(time: float) -> Array[String]:
	var out: Array[String] = []
	for id: String in _taken:
		if not is_free(id, time):
			out.append(id)
	return out
