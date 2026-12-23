class_name PhotoRecipe
extends RefCounted
## All it takes to draw a photo again on another device: where the camera was, when, which lens and
## which edit. About 300 bytes, with no name in it. The park itself is already on every device.

var mode := "" ## the match rules, because they set how fast the animals move
var at := 0.0 ## seconds since the countdown began, the clock of animals, leaves and water
var pose: Framing.Pose
var edit := PhotoEdit.new()


## The version of the park, in data/themes.json because the match server writes recipes too.
static func park() -> int:
	return MatchTheme.park()


static func of(photo: Photo, config: MatchConfig) -> PhotoRecipe:
	var r := PhotoRecipe.new()
	r.mode = config.id
	r.at = photo.taken_at + config.countdown
	r.pose = photo.pose
	r.edit = photo.edit
	return r


func pack() -> Dictionary:
	return {"park": park(), "mode": mode, "at": at, "pose": OnlineMatch.pack_pose(pose), "edit": OnlineMatch.pack_edit(edit)}


## null when it was made in another version of the park or cannot be read.
static func read(d: Dictionary) -> PhotoRecipe:
	if int(d.get("park", 0)) != park():
		return null
	var r := PhotoRecipe.new()
	r.mode = str(d.get("mode", ""))
	r.at = float(d.get("at", 0.0))
	r.pose = OnlineMatch.read_pose(str(d.get("pose", "")))
	r.edit = OnlineMatch.read_edit(d.get("edit", {}))
	return r if r.pose and is_finite(r.at) else null
