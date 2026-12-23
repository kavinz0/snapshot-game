class_name SubjectFinder
extends RefCounted
## Finds which subjects a camera pose really shows: in frame, big enough, not hidden.

const MIN_SPAN := 0.055   ## smallest accepted size, as a share of the frame
const MIN_COVERAGE := 0.003 ## stops a wide, flat sliver (far lilies) passing on width alone
const MIN_INSIDE := 0.55  ## how much of the subject must be inside the frame
const MIN_INSIDE_ANIMAL := 0.85 ## a butterfly cut in half is not a photo of a butterfly
const MAX_RANGE := 160.0
const OCCLUDERS := 1 | 2

var space: PhysicsDirectSpaceState3D


func _init(world: World3D) -> void:
	space = world.direct_space_state


## Every visible subject, most prominent first. `issue` is "" when it would count.
func look(pose: Framing.Pose, subjects: Array[PhotoSubject]) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for s in subjects:
		var to := s.global_position - pose.xform.origin
		if to.length_squared() > MAX_RANGE * MAX_RANGE or to.dot(-pose.xform.basis.z) < -s.size_radius():
			continue
		var m := Framing.measure(pose, s.global_transform, s.half)
		if not m.ok or m.inside < 0.2:
			continue
		var centered := 1.0 - minf(Vector2(m.seen.get_center()).length() / 1.42, 1.0)
		m.merge({"subject": s, "kind": s.kind, "id": s.id, "label": s.label, "issue": "", "weight": m.span * (0.4 + centered)})
		found.append(m)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.weight > b.weight)
	found = found.slice(0, 8)
	var out: Array[Dictionary] = []
	for m in found:
		m["sharp"] = Framing.sharpness(m.depth, pose.focus, pose.zoom)
		m["clear"] = _clear_share(pose.xform.origin, m.subject)
		if m.clear <= 0.0:
			continue
		if m.clear < 0.34:
			m.issue = "Something is in the way"
		elif m.span < MIN_SPAN or m.coverage < MIN_COVERAGE:
			m.issue = "Too small, zoom in or get closer"
		elif m.inside < (MIN_INSIDE_ANIMAL if m.subject.moves else MIN_INSIDE) and m.coverage < 0.30:
			m.issue = "Fit more of it in the frame"
		out.append(m)
	return out


func _clear_share(eye: Vector3, s: PhotoSubject) -> float:
	var clear := 0
	var points := [Vector3.ZERO, Vector3(0, 0.75, 0), Vector3(0.7, 0.2, 0), Vector3(-0.7, 0.2, 0), Vector3(0, 0.2, 0.7), Vector3(0, 0.2, -0.7)]
	for p: Vector3 in points:
		var target := s.global_transform * (p * s.half)
		var q := PhysicsRayQueryParameters3D.create(eye, target, OCCLUDERS)
		var hit := space.intersect_ray(q)
		# Landmarks block the ray with their own walls, so a hit on the subject's box is a clear view.
		if hit.is_empty() or _inside(s, hit.position):
			clear += 1
	return clear / 6.0


func _inside(s: PhotoSubject, world_point: Vector3) -> bool:
	var l := s.global_transform.affine_inverse() * world_point
	return absf(l.x) <= s.half.x + 0.5 and absf(l.y) <= s.half.y + 0.5 and absf(l.z) <= s.half.z + 0.5


## Distance to whatever is under the centre of the frame, for autofocus on scenery.
func distance_ahead(pose: Framing.Pose) -> float:
	var eye := pose.xform.origin
	var q := PhysicsRayQueryParameters3D.create(eye, eye - pose.xform.basis.z * 200.0, OCCLUDERS)
	var hit := space.intersect_ray(q)
	return 200.0 if hit.is_empty() else eye.distance_to(hit.position)
