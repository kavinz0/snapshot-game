class_name MatchDirector
extends Node
## Runs the phases on one clock. Phases end at a moment in time, not after a number of frames, so
## a slow device never gets a longer round. Time a late frame takes comes off the next phase, and
## each phase is entered once and in order, however late. In multiplayer `follow` hands the clock
## to the server.

signal phase_changed(phase: Phase)
signal second_passed(left: int)

enum Phase { TITLE, COUNTDOWN, PHOTOGRAPHY, EDITING, SUBMITTED, REVIEW }

var phase := Phase.TITLE
var now := 0.0
var ends_at := INF
var config := MatchConfig.named()
var began := 0.0 ## when this round's countdown started
var extra := 0.0 ## seconds of photography this player added
var follow := Callable() ## returns the server's time while a match is online

var _last_second := -1


func enter(next: Phase, seconds := INF) -> void:
	phase = next
	ends_at = now + seconds
	_last_second = -1
	phase_changed.emit(next)


func left() -> float:
	return maxf(ends_at - now, 0.0)


## `at` is the moment the countdown starts. Online it is the same moment for everyone.
func start_round(c: MatchConfig, at := now) -> void:
	config = c
	began = at
	extra = 0.0
	enter(Phase.COUNTDOWN, at + c.countdown - now)


## Seconds since the countdown began: the one clock that animals and photos use.
func since_start() -> float:
	return now - began


## More photography for this player alone. It comes out of their editing, so the match ends for
## everybody at the same moment.
func extend(seconds: float) -> void:
	if phase == Phase.PHOTOGRAPHY:
		extra += seconds
		ends_at += seconds


## How long the phase that is running lasts in full.
func full() -> float:
	return config.photo_seconds if phase == Phase.PHOTOGRAPHY else config.edit_seconds


func _process(delta: float) -> void:
	now = maxf(now, follow.call()) if follow.is_valid() else now + delta # never backwards
	if ends_at == INF:
		return
	var s := ceili(left())
	if s != _last_second:
		_last_second = s
		second_passed.emit(s)
	if now >= ends_at:
		var late := now - ends_at
		match phase:
			Phase.COUNTDOWN: enter(Phase.PHOTOGRAPHY, config.photo_seconds - late)
			Phase.PHOTOGRAPHY: enter(Phase.EDITING, config.edit_seconds - late - extra)
			Phase.EDITING: enter(Phase.SUBMITTED, RoundRules.SUBMITTED_SECONDS)
			Phase.SUBMITTED: enter(Phase.REVIEW)
