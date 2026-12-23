class_name Challenge
extends RefCounted
## One set of objectives a day, the same for everybody. The day itself is the seed, so no server is
## needed. Results stay on this device; there is no ranking to pretend with.


static func today() -> String:
	return Time.get_date_string_from_system(true) # the same day all over the world


static func seed_for(day: String) -> int:
	return ("snapshot " + day).hash()


## This player's best result of that day, -1 without one.
static func best(day: String) -> int:
	return Settings.challenge_best if Settings.challenge_day == day else -1


static func record(day: String, total: int) -> void:
	Settings.challenge_best = maxi(best(day), total)
	Settings.challenge_day = day
	Settings.save()
