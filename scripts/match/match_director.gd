class_name MatchDirector
extends Node
## Runs the phases on one clock. Phases end at a moment in time, not after a number of frames, so
## a slow device never gets a longer round. In multiplayer the server will own `now`.

signal phase_changed(phase: Phase)
signal second_passed(left: int)

enum Phase { TITLE, COUNTDOWN, PHOTOGRAPHY, EDITING, SUBMITTED, REVIEW }

var phase := Phase.TITLE
var now := 0.0
var ends_at := INF

var _last_second := -1


func enter(next: Phase, seconds := INF) -> void:
	phase = next
	ends_at = now + seconds
	_last_second = -1
	phase_changed.emit(next)


func left() -> float:
	return maxf(ends_at - now, 0.0)


func start_round() -> void:
	enter(Phase.COUNTDOWN, RoundRules.COUNTDOWN_SECONDS)


func _process(delta: float) -> void:
	now += delta
	if ends_at == INF:
		return
	var s := ceili(left())
	if s != _last_second:
		_last_second = s
		second_passed.emit(s)
	if now >= ends_at:
		var late := now - ends_at
		match phase:
			Phase.COUNTDOWN: enter(Phase.PHOTOGRAPHY, RoundRules.PHOTO_SECONDS - late)
			Phase.PHOTOGRAPHY: enter(Phase.EDITING, RoundRules.EDIT_SECONDS - late)
			Phase.EDITING: enter(Phase.SUBMITTED, RoundRules.SUBMITTED_SECONDS)
			Phase.SUBMITTED: enter(Phase.REVIEW)
