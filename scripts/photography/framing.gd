class_name Framing
extends RefCounted
## Pure geometry for photographs. Used by the viewfinder, by capture, by the tests and later by
## the server to re-check a photo from nothing but the camera pose.

const PHOTO_SIZE := Vector2i(960, 540)
const ASPECT := 16.0 / 9.0
## The photo is the part of the view inside the viewfinder brackets. The rest stays visible so
## players can still walk and look around while framing.
const FRAME_SHARE := 0.62
const BASE_FOV := 62.0
const ZOOM_MIN := 1.0
const ZOOM_MAX := 6.0

const TREE_HEIGHT := 11.0
const TREE_WIDTH := 3.5 ## from the trunk to the end of the leaves
const TRUNK_HEIGHT := 4.0
const FRONT_SHARE := 0.6 ## a foreground is clearly nearer than the subject
const FRONT_RANGE := 10.0
const FRONT_SIZE := 0.03 ## of the photo, or nobody would notice it


class Pose:
	var xform := Transform3D.IDENTITY
	var zoom := 1.0
	var focus := 10.0
	var flash := false


static func view_fov(zoom: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(BASE_FOV) * 0.5) / zoom))


static func photo_fov(zoom: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(BASE_FOV) * 0.5) / zoom * FRAME_SHARE))


## Projects a world point into the photo: x, y in -1..1 (y up), z = distance along the lens.
static func project(pose: Pose, point: Vector3) -> Vector3:
	var local := pose.xform.affine_inverse() * point
	var depth := -local.z
	if depth < 0.05:
		return Vector3(INF, INF, depth)
	var t := tan(deg_to_rad(photo_fov(pose.zoom)) * 0.5)
	return Vector3(local.x / (depth * t * ASPECT), local.y / (depth * t), depth)


## Where and how large a box is in the photo.
## Returns {ok, rect (in -1..1 space), depth, coverage (share of the photo), inside (share of the box)}.
static func measure(pose: Pose, box: Transform3D, half: Vector3) -> Dictionary:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in 8:
		var corner := Vector3(half.x if i & 1 else -half.x, half.y if i & 2 else -half.y, half.z if i & 4 else -half.z)
		var p := project(pose, box * corner)
		if p.z < 0.05:
			return {"ok": false}
		lo = lo.min(Vector2(p.x, p.y))
		hi = hi.max(Vector2(p.x, p.y))
	var full := Rect2(lo, hi - lo)
	var seen := full.intersection(Rect2(-1, -1, 2, 2))
	if seen.size.x <= 0.0 or seen.size.y <= 0.0:
		return {"ok": false}
	return {
		"ok": true, "rect": full, "seen": seen,
		"depth": project(pose, box.origin).z,
		"coverage": seen.get_area() / 4.0,
		"inside": seen.get_area() / maxf(full.get_area(), 0.000001),
		"span": maxf(seen.size.x, seen.size.y) * 0.5,
	}


## Blur radius as a share of photo height. Longer lenses have thinner focus.
static func blur(depth: float, focus: float, zoom: float) -> float:
	return minf(absf(1.0 / maxf(depth, 0.3) - 1.0 / maxf(focus, 0.3)) * 0.030 * zoom, 0.022)


static func sharpness(depth: float, focus: float, zoom: float) -> float:
	return clampf(1.0 - blur(depth, focus, zoom) / 0.0065, 0.0, 1.0)


## The mirrored position of a point under still water, and whether the reflecting patch of
## water is really there and inside the photo.
static func reflection_visible(pose: Pose, point: Vector3, place: ParkData) -> bool:
	var eye := pose.xform.origin
	if eye.y <= 0.05 or point.y <= 0.0:
		return false
	var mirrored := Vector3(point.x, -point.y, point.z)
	var p := project(pose, mirrored)
	if p.z < 0.05 or absf(p.x) > 1.0 or absf(p.y) > 1.0:
		return false
	var t := eye.y / (eye.y - mirrored.y)
	var hit := eye.lerp(mirrored, t)
	return place.is_water(hit.x, hit.z)


## Degrees between the way to a point and the way to the sun, seen from above. 0: right in front of it.
static func beside_sun(pose: Pose, point: Vector3, place: ParkData) -> float:
	var to := point - pose.xform.origin
	return absf(rad_to_deg(Vector2(to.x, to.z).angle_to(Vector2(place.sun_dir.x, place.sun_dir.z))))


## Degrees from the lens up to a point, negative when it lies below.
static func rise(pose: Pose, point: Vector3) -> float:
	var to := point - pose.xform.origin
	return rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))


## Is there nothing but sky behind a point? Hills and trees count, the leaves of a single branch do not.
static func sky_behind(pose: Pose, point: Vector3, place: ParkData) -> bool:
	var eye := pose.xform.origin
	var flat := Vector2(point.x - eye.x, point.z - eye.z)
	var away := flat.length()
	var way := flat / maxf(away, 0.01)
	var slope := (point.y - eye.y) / maxf(away, 0.01)
	for t in place.trunks:
		var to := Vector2(t.x - eye.x, t.z - eye.z)
		var along := to.dot(way)
		if along > away and absf(to.cross(way)) < TREE_WIDTH and eye.y + slope * along < t.y + TREE_HEIGHT:
			return false
	for i in range(ceili(away / 4.0), 40):
		var at := Vector2(eye.x, eye.z) + way * i * 4.0
		var wood := TREE_HEIGHT if at.length() > place.play_radius else 0.0 # nobody gets there, so those trees are not listed
		if eye.y + slope * i * 4.0 < place.height_at(at.x, at.y) + wood:
			return false
	return true


## Does something stand close in front of a subject, inside the photo: a tree, a rock, or another
## subject such as flowers?
static func has_foreground(pose: Pose, depth: float, place: ParkData, others: Array) -> bool:
	var limit := minf(depth * FRONT_SHARE, FRONT_RANGE)
	for o: Dictionary in others:
		if o.depth > 0.6 and o.depth < limit and o.coverage > FRONT_SIZE and o.clear > 0.34:
			return true
	for t in place.trunks:
		if absf(t.x - pose.xform.origin.x) < limit and absf(t.z - pose.xform.origin.z) < limit:
			if _in_front(pose, t, t + Vector3(0, TRUNK_HEIGHT, 0), limit):
				return true
	for i in range(0, place.boulders.size(), 4):
		var rock := Vector3(place.boulders[i], place.boulders[i + 1], place.boulders[i + 2])
		if rock.distance_to(pose.xform.origin) < limit * 1.4 and _in_front(pose, rock, rock + Vector3(0, place.boulders[i + 3], 0), limit):
			return true
	return false


static func _in_front(pose: Pose, foot: Vector3, top: Vector3, limit: float) -> bool:
	var a := project(pose, foot)
	var b := project(pose, top)
	if a.z < 0.6 or b.z < 0.6 or (a.z + b.z) * 0.5 > limit:
		return false
	return maxf(a.y, b.y) > -0.85 and minf(a.y, b.y) < 1.0 and absf((a.x + b.x) * 0.5) < 1.0
