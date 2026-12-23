class_name RoundRules
extends RefCounted
## The numbers that define a round. Rules only; nothing here knows about nodes or the UI.

const PHOTO_SECONDS := 30.0
const COUNTDOWN_SECONDS := 3.0
const EDIT_SECONDS := 30.0
const SUBMITTED_SECONDS := 1.1 ## the "submitted" moment before the review
const CAMERA_USES := 10
const OBJECTIVES := 5


## How tense the editing screen should be: 0 calm, 1 building, 2 last ten seconds, 3 last five.
static func pressure(left: float) -> int:
	return 0 if left > 20.0 else (1 if left > 10.0 else (2 if left > 5.0 else 3))
