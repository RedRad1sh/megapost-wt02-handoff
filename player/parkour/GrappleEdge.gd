extends RefCounted
## Resolve a real static lip from the camera, then prove the courier can stand beyond it.
const Ledge := preload("res://player/parkour/LedgeGeometry.gd")
const RANGE := 32.0
const FLOOR_Y := 0.82
const HEAVE_APEX := 0.64
const HARNESS_HEIGHT := 0.72
const AIM_DOT := 0.9952
const FALL_AIM_DOT := 0.9816 # 11 degrees, only in a fall.
const AIMS := [Vector2.ZERO, Vector2(0.0, 0.045), Vector2(0.0, -0.045), Vector2(-0.050, 0.0), Vector2(0.050, 0.0)]
const FALL_AIMS := [Vector2(0, 0.105), Vector2(0, -0.105), Vector2(0, 0.175), Vector2(0, -0.175),
	Vector2(-0.11, 0), Vector2(0.11, 0), Vector2(-0.08, 0.10), Vector2(0.08, 0.10), Vector2(-0.08, -0.10), Vector2(0.08, -0.10)]

static func ray(body: CharacterBody3D, from: Vector3, to: Vector3, inside := false) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, body.collision_mask, [body.get_rid()])
	query.hit_from_inside = inside
	return body.get_world_3d().direct_space_state.intersect_ray(query)

static func _solid(hit: Dictionary) -> bool:
	var collider = hit.get("collider")
	return collider is StaticBody3D and not collider is AnimatableBody3D \
		and not collider.is_queued_for_deletion() and not collider.get_meta(&"no_grapple", false) \
		and Ledge.mark(hit) == 0

static func _same(a: Dictionary, b: Dictionary) -> bool:
	return not a.is_empty() and not b.is_empty() and a.rid == b.rid and a.shape == b.shape

static func _from_face(body: CharacterBody3D, face: Dictionary, step_up: float) -> Dictionary:
	if not _solid(face) or absf(float(face.normal.y)) > 0.26:
		return {}
	var n: Vector3 = (face.normal as Vector3).slide(Vector3.UP).normalized()
	var p: Vector3 = face.position
	var inset := p - n * 0.18
	var top := ray(body, inset + Vector3.UP * step_up, inset - Vector3.UP * 0.22)
	if not _same(face, top) or float(top.normal.y) < FLOOR_Y:
		return {}
	var lip := Vector3(p.x, top.position.y, p.z)
	var edge := {"lip": lip, "normal": n, "rid": face.rid, "shape": face.shape}
	if not exists_now(body, edge):
		return {}
	var tangent := Vector3.UP.cross(n)
	for width: float in [-0.19, 0.19]:
		var side := lip + tangent * width - Vector3.UP * 0.085
		if not _same(face, ray(body, side + n * 0.16, side - n * 0.10, true)):
			return {}
	return edge

static func _from_top(body: CharacterBody3D, top: Dictionary, eye: Vector3, reach: float) -> Dictionary:
	var p: Vector3 = top.position
	var out := (eye - p).slide(Vector3.UP).normalized()
	if out.is_zero_approx():
		return {}
	var at := p - Vector3.UP * 0.11
	var face := ray(body, at + out * reach, at - out * 0.07, true)
	if not _same(top, face):
		return {}
	return _from_face(body, face, 0.52)

static func exists_now(body: CharacterBody3D, edge: Dictionary) -> bool:
	var lip: Vector3 = edge.lip
	var n: Vector3 = edge.normal
	var at := lip - Vector3.UP * 0.085
	var hit := ray(body, at + n * 0.15, at - n * 0.10, true)
	if not _solid(hit) or hit.rid != edge.rid or hit.shape != edge.shape or (hit.normal as Vector3).dot(n) < 0.90:
		return false
	var over := lip + Vector3.UP * 0.09
	return ray(body, over + n * 0.15, over - n * 0.12, true).is_empty()

static func visible_line(body: CharacterBody3D, eye: Vector3, edge: Dictionary) -> bool:
	return ray(body, eye, latch_point(edge), true).is_empty()

static func latch_point(edge: Dictionary) -> Vector3:
	return edge.lip + edge.normal * 0.035 + Vector3.UP * 0.018

static func harness(body: CharacterBody3D) -> Vector3:
	return body.global_position + Vector3.UP * HARNESS_HEIGHT

static func supported(body: CharacterBody3D, at: Vector3, normal: Vector3, radius: float) -> bool:
	var side := Vector3.UP.cross(normal)
	for spread: Vector3 in [Vector3.ZERO, side * radius, -side * radius, normal * radius, -normal * radius]:
		var origin := at + spread
		var hit := ray(body, origin + Vector3.UP * 0.15, origin - Vector3.UP * 0.12)
		if not _solid(hit) or float(hit.normal.y) < FLOOR_Y or absf(float(hit.position.y) - at.y) > 0.075:
			return false
	return true

# Only test local clearance. None of these positions drives the body or winch.
static func can_heave(body: CharacterBody3D, edge: Dictionary, radius: float, at_contact := false) -> bool:
	var lip: Vector3 = edge.lip
	var n: Vector3 = edge.normal
	var floor: Vector3 = edge.floor
	var side := Vector3.UP.cross(n)
	var start := body.global_position if at_contact else lip + n * (radius + 0.13) - Vector3.UP * 0.90
	if at_contact:
		floor += side * (start - lip).dot(side)
		if not supported(body, floor, n, radius * 0.80):
			return false
	var y := maxf(lip.y + HEAVE_APEX, start.y)
	var over := Vector3(start.x, y, start.z)
	var inside := Vector3(floor.x, y, floor.z)
	return Ledge.clear(body, start, over) and Ledge.clear(body, over, inside) \
		and Ledge.clear(body, inside, floor + Vector3.UP * 0.07)

static func _complete(body: CharacterBody3D, edge: Dictionary, eye: Vector3, radius: float, floor_hint := Vector3.INF) -> Dictionary:
	if edge.is_empty():
		return {}
	var lip: Vector3 = edge.lip
	var normal: Vector3 = edge.normal
	if (body.global_position - lip).dot(normal) < radius * 0.66 or not visible_line(body, eye, edge) \
			or not visible_line(body, harness(body), edge):
		return {}
	var floor := floor_hint if floor_hint.is_finite() else lip - normal * (radius + 0.31)
	if not supported(body, floor, normal, radius * 0.80):
		if floor_hint.is_finite():
			return {}
		# A real guard edge is also usable when a deck underlies its far side.
		# A freestanding rail, shelf without room, or a deeper gap is not.
		var behind := lip - normal * (radius + 0.80)
		var deck := ray(body, behind + Vector3.UP * 0.15, behind - Vector3.UP * 1.22)
		if not _solid(deck) or float(deck.normal.y) < FLOOR_Y:
			return {}
		floor = deck.position
		if lip.y - floor.y < 0.16 or not supported(body, floor, normal, radius * 0.80):
			return {}
	edge["floor"] = floor
	return edge if can_heave(body, edge, radius) else {}

static func falling(body: CharacterBody3D) -> bool:
	return not body.is_on_floor() and body.velocity.y < -1.0

# Keep a shown target for one input tick, never a hidden or out-of-range target.
static func still_aimed(body: CharacterBody3D, view: Transform3D, edge: Dictionary) -> bool:
	if edge.is_empty():
		return false
	var line: Vector3 = edge.lip - view.origin
	var limit := FALL_AIM_DOT - 0.004 if falling(body) else AIM_DOT
	return line.length_squared() <= RANGE * RANGE and line.length_squared() >= 0.25 \
		and (-view.basis.z).dot(line.normalized()) >= limit

static func revalidate(body: CharacterBody3D, view: Transform3D, edge: Dictionary, radius: float) -> bool:
	if not still_aimed(body, view, edge) or not exists_now(body, edge):
		return false
	var normal: Vector3 = edge.normal
	return (body.global_position - (edge.lip as Vector3)).dot(normal) >= radius * 0.66 \
		and visible_line(body, view.origin, edge) and visible_line(body, harness(body), edge) \
		and supported(body, edge.floor, normal, radius * 0.80) and can_heave(body, edge, radius)

static func aimed(body: CharacterBody3D, view: Transform3D, radius: float, max_range := RANGE) -> Dictionary:
	var eye := view.origin
	var forward := -view.basis.z.normalized()
	var result: Dictionary = {}
	var assist := falling(body)
	var best := FALL_AIM_DOT if assist else AIM_DOT
	var offsets := AIMS + FALL_AIMS if assist else AIMS
	for offset: Vector2 in offsets:
		var direction := (forward + view.basis.x * offset.x + view.basis.y * offset.y).normalized()
		var hit := ray(body, eye, eye + direction * max_range, true)
		if not _solid(hit):
			continue
		var span := clampf(eye.distance_to(hit.position) * (0.17 if assist else 0.10), 0.42, 2.25 if assist else 1.40)
		var edge := _from_top(body, hit, eye, span) if float(hit.normal.y) >= FLOOR_Y else _from_face(body, hit, span)
		if edge.is_empty():
			continue
		var line: Vector3 = edge.lip - eye
		var score := forward.dot(line.normalized())
		if line.length() > max_range or line.length_squared() < 0.25 or score < best:
			continue
		edge = _complete(body, edge, eye, radius)
		if not edge.is_empty():
			result = edge
			best = score
			if score > 0.9995:
				break
	return result

# Quest/tutorial anchors remain hints, not permission to travel through geometry.
static func authored(body: CharacterBody3D, eye: Vector3, floor: Vector3, radius: float, max_range: float) -> Dictionary:
	var d := floor.distance_to(eye)
	if d > max_range:
		return {}
	var top := ray(body, floor + Vector3.UP * 0.18, floor - Vector3.UP * 0.12)
	if not _solid(top) or float(top.normal.y) < FLOOR_Y:
		return {}
	var edge := _from_top(body, top, eye, 3.8)
	return _complete(body, edge, eye, radius, floor)
