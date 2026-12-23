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
static func reflection_visible(pose: Pose, point: Vector3, is_water: Callable) -> bool:
	var eye := pose.xform.origin
	if eye.y <= 0.05 or point.y <= 0.0:
		return false
	var mirrored := Vector3(point.x, -point.y, point.z)
	var p := project(pose, mirrored)
	if p.z < 0.05 or absf(p.x) > 1.0 or absf(p.y) > 1.0:
		return false
	var t := eye.y / (eye.y - mirrored.y)
	var hit := eye.lerp(mirrored, t)
	return is_water.call(hit.x, hit.z)
