class_name RoundRules
extends RefCounted
## The numbers every round shares, whatever its mode. Times and difficulty live in MatchConfig. Rules only; nothing here knows about nodes or the UI.

const SUBMITTED_SECONDS := 1.1 ## the "submitted" moment before the results
const CAMERA_USES := 10
const OBJECTIVES := 5
const TIME_BONUS := 10 ## the most that sending in early can earn, next to 500 for the photos


## A point for every second left, up to ten. Counts only as far as the objectives were met, so an
## empty round sent in at once earns nothing.
static func time_bonus(left: float, objectives_shown: int) -> int:
	return roundi(clampf(left, 0.0, TIME_BONUS) * clampi(objectives_shown, 0, OBJECTIVES) / OBJECTIVES)

