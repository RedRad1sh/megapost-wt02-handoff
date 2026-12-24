extends RefCounted
## Only called during a grab, hang or transition. Authored grip tags belong to solid shapes.
const STANDOFF := 0.44
const HANG_HEIGHT := 1.75
const NO_GRIP := -1
const GRIP_ONLY := 1
const LANDING := 2
const CORNICE := 3
const CORNICE_STANDOFF := 0.61 # Leave space for panel setbacks and the previous lip.
const CLEARANCE := 0.12

static func mark(hit: Dictionary) -> int:
	var solid := hit.get("collider") as CollisionObject3D
	if not is_instance_valid(solid) or not hit.has("shape"): return 0
	var shape := solid.shape_owner_get_owner(solid.shape_find_owner(int(hit.shape))) as Node
	return int(shape.get_meta(&"facade_grip", 0)) if is_instance_valid(shape) else 0

static func edge_from_hit(m, wall: Dictionary, lo: float, hi: float) -> Dictionary:
	if wall.is_empty() or not wall.collider is StaticBody3D: return {}
	var n: Vector3 = wall.normal
	if absf(n.y) > 0.20: return {}
	n = n.slide(Vector3.UP).normalized()
	var kind := mark(wall)
	if kind == NO_GRIP: return {}
	var p: Vector3 = wall.position
	var inset := 0.08 if kind != 0 else 0.28
	var line := p - n * inset
	var top: Dictionary = m.raycast(line + Vector3.UP * (0.53 if kind != 0 else 0.95), line - Vector3.UP * 0.28)
	if top.is_empty() or top.rid != wall.rid or (top.normal as Vector3).y < m.tuning.walkable_normal_y: return {}
	if kind != 0 and top.shape != wall.shape: return {}
	var y: float = top.position.y
	if y < lo or y > hi: return {}
	var lip := Vector3(p.x, y, p.z)
	# A shallow rail in front of a tall wall is still a real handhold.
	var over := lip + Vector3.UP * 0.065
	if not m.raycast(over + n * 0.19, over - n * minf(inset, 0.09)).is_empty(): return {}
	if kind > 0:
		# Don't start a two-handed hang with one palm outside the profile.
		var tangent := Vector3.UP.cross(n)
		var margin := 0.28 if kind == LANDING else 0.24 # Allow room for both feet on a landing.
		for side: float in [-margin, margin]:
			var palm := lip + tangent * side - Vector3.UP * 0.087
			var face: Dictionary = m.raycast(palm + n * 0.13, palm - n * 0.06)
			if face.is_empty() or face.rid != wall.rid or face.shape != wall.shape: return {}
	var hang_drop := HANG_HEIGHT if kind == 0 else 1.69
	return {"lip":lip, "normal":n, "hang":lip + n * (CORNICE_STANDOFF if kind == CORNICE else STANDOFF) - Vector3.UP * hang_drop,
		"rid":wall.rid, "shape":wall.shape, "kind":kind}

static func still_there(m, edge: Dictionary) -> bool:
	if edge.is_empty(): return false
	var p: Vector3 = edge.lip - Vector3.UP * 0.087
	var n: Vector3 = edge.normal
	var hit: Dictionary = m.raycast(p + n * 0.21, p - n * 0.11)
	return not hit.is_empty() and hit.rid == edge.rid and hit.shape == edge.shape and (hit.normal as Vector3).dot(n) > 0.92

static func landing(m, edge: Dictionary) -> Vector3:
	if int(edge.kind) in [GRIP_ONLY,CORNICE]: return Vector3.INF
	var lip: Vector3 = edge.lip
	var n: Vector3 = edge.normal
	var center := lip - n * 0.53
	var tangent := Vector3.UP.cross(n)
	# The edge ray proves a handhold; the footprint must also support standing.
	for offset: Vector3 in [Vector3.ZERO, n * 0.28, -n * 0.28, tangent * 0.25, -tangent * 0.25]:
		var p := center + offset
		var hit: Dictionary = m.raycast(p + Vector3.UP * 0.14, p - Vector3.UP * 0.09)
		if hit.is_empty() or (hit.normal as Vector3).y < m.tuning.walkable_normal_y: return Vector3.INF
		if absf(float(hit.position.y) - lip.y) > 0.07: return Vector3.INF
	return center

static func upper_grip(m, edge: Dictionary) -> Dictionary:
	if int(edge.kind) == 0: return {}
	var lip: Vector3 = edge.lip
	var n: Vector3 = edge.normal
	var side := Vector3.UP.cross(n)
	for rise: float in [0.58, 0.79, 1.00, 1.21, 1.42, 1.63]:
		for lateral: float in [0.0, 0.37, -0.37]:
			var at := lip + side * lateral + Vector3.UP * rise
			var hit: Dictionary = m.raycast(at + n * 0.96, at - n * 0.28)
			if hit.is_empty() or mark(hit) <= 0: continue
			var candidate := edge_from_hit(m, hit, lip.y + 0.57, lip.y + 1.75)
			if not candidate.is_empty() and (candidate.normal as Vector3).dot(n) > 0.97:
				return candidate
	return {}

static func clear(body: CharacterBody3D, from: Vector3, to: Vector3) -> bool:
	var xf := body.global_transform
	xf.origin = from
	return from.is_equal_approx(to) or not body.test_move(xf, to - from, null, 0.001)

static func move_to(body: CharacterBody3D, target: Vector3) -> bool:
	var motion := target - body.global_position
	if motion.length_squared() < 0.000000001: return true
	return body.move_and_collide(motion, false, 0.001) == null

static func rear_edge(m, at: Vector3, outward: Vector3) -> Dictionary:
	# The rear face must belong to a walkable top at the courier's foot height.
	var test := at - Vector3.UP * 0.16
	var face: Dictionary = m.raycast(test + outward * 1.20, test)
	var edge := edge_from_hit(m, face, at.y - 0.08, at.y + 0.055)
	if edge.is_empty() or (edge.normal as Vector3).dot(outward) < 0.91: return {}
	var distance: float = (edge.lip - at).dot(outward)
	if distance < 0.27 or distance > 1.08 or not landing(m, edge).is_finite(): return {}
	return edge

static func lower_grip(m, edge: Dictionary) -> Dictionary:
	var lip: Vector3 = edge.lip
	var n: Vector3 = edge.normal
	var side := Vector3.UP.cross(n)
	# Start at the nearest descending rung; check the face of the ledge, not its backing.
	for drop: float in [0.58, 0.72, 0.86, 1.00, 1.14, 1.28, 1.42, 1.56, 1.70]:
		for lateral: float in [0.0, 0.34, -0.34]:
			var at := lip + side * lateral - Vector3.UP * drop
			var hit: Dictionary = m.raycast(at + n * 1.10, at - n * 0.36)
			if mark(hit) <= 0: continue
			var candidate := edge_from_hit(m, hit, lip.y - 1.58, lip.y - 0.49)
			if not candidate.is_empty() and (candidate.normal as Vector3).dot(n) > 0.96: return candidate
	return {}

static func _along_face(m, at: Vector3, n: Vector3) -> Dictionary:
	return m.raycast(at + n * 1.03, at - n * 0.55)

static func _same_face(a: Dictionary, b: Dictionary) -> bool:
	return not a.is_empty() and not b.is_empty() and a.rid == b.rid and a.shape == b.shape

static func _distinct_hold(m, from: Dictionary, to: Dictionary) -> bool:
	if _same_face(from, to): return false
	# Even two adjacent solid shapes can form one continuous shelf. Require a break
	# in the two face profiles before treating it as a jump, rather than a shimmy.
	var a: Vector3 = from.lip
	var b: Vector3 = to.lip
	var n: Vector3 = from.normal
	for k: float in [0.30, 0.42, 0.54, 0.66, 0.78]:
		var gap := a.lerp(b, k)
		var first := _along_face(m, Vector3(gap.x, a.y - 0.12, gap.z), n)
		var second := _along_face(m, Vector3(gap.x, b.y - 0.12, gap.z), n)
		if not (_same_face(first, from) or _same_face(second, to) or _same_face(first, to) or _same_face(second, from)):
			return true
	return false

static func side_grips(m, edge: Dictionary, side: float) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var lip: Vector3 = edge.lip
	var n: Vector3 = edge.normal
	var along := Vector3.UP.cross(n) * side
	# Only on a deliberate A/D + jump. Search nearest usable arrival, not a global target list.
	for step in range(5, 18):
		for h: float in [-0.16, 0.07, 0.30, 0.53, 0.76, -0.39, -0.62, -0.85]:
			var at := lip + along * (0.26 * float(step)) + Vector3.UP * h
			var hit := _along_face(m, at, n)
			if hit.is_empty() or _same_face(hit, edge): continue
			var other := edge_from_hit(m, hit, lip.y - 0.85, lip.y + 0.89)
			if other.is_empty() or (other.normal as Vector3).dot(n) < 0.94: continue
			if not _distinct_hold(m, edge, other): continue
			if not found.any(func(existing: Dictionary) -> bool: return (existing.lip as Vector3).distance_to(other.lip) < 0.20): found.append(other)
			if found.size() == 5: return found
	return found

## Probe the return of the very same projecting sill. Never pivot through a
## seam to another object or around the edge of a wall without a handhold.
static func corner(m,edge:Dictionary,along:Vector3) -> Dictionary:
	if edge.kind!=CORNICE:return {}
	var n:Vector3=edge.normal
	var probe:Vector3=edge.lip-n*0.68-Vector3.UP*0.14
	var hit:Dictionary=m.raycast(probe+along*1.05,probe)
	if hit.is_empty() or hit.rid!=edge.rid or hit.shape!=edge.shape:return {}
	var next:=edge_from_hit(m,hit,edge.lip.y-0.05,edge.lip.y+0.05)
	if next.is_empty() or along.dot(next.normal)<0.98:return {}
	var distance:float=(next.lip-edge.lip).dot(along)
	if distance<0.22 or distance>m.tuning.ledge_shimmy_step_distance+0.26:return {}
	var pivot:Vector3=edge.hang+along*(distance+CORNICE_STANDOFF)
	if not clear(m.body,edge.hang,pivot) or not clear(m.body,pivot,next.hang):return {}
	next.pivot=pivot
	return next
