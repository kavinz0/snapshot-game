class_name Surface
extends RefCounted
## What somebody stands on, for the sound of their steps. The ground is baked into ParkData; whatever
## was built on it is known by its name.

const ALL := ["grass", "dirt", "gravel", "wood", "concrete", "stone", "sand", "wet"]
const TAKES := 2 ## recordings of each, so that two steps never sound the same
const BUILT := {"dock": "wood", "gazebo": "wood", "lookout": "wood", "bench": "wood", "log_seat": "wood", "playground": "wood",
	"fountain": "concrete", "lamp": "concrete", "bridge": "stone", "stones": "stone"}
const RAISED := 0.12 ## metres above the ground: that is no longer the ground
const WADING := 0.06


static func at(data: ParkData, feet: Vector3) -> String:
	var ground := data.height_at(feet.x, feet.z)
	if feet.y - ground > RAISED:
		var best := "stone" # a boulder, if nothing was built here
		for l: Dictionary in data.landmarks:
			var p: Vector3 = (l.xform as Transform3D).affine_inverse() * feet
			for b: Dictionary in l.boxes:
				if BUILT.has(l.id) and absf(p.x - b.at.x) < b.size.x * 0.5 + 0.3 and absf(p.z - b.at.z) < b.size.z * 0.5 + 0.3:
					best = BUILT[l.id]
		return best
	return "wet" if ground < ParkData.WATER_Y - WADING else ALL[data.ground_at(feet.x, feet.z)]
