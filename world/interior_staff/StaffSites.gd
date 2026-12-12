extends RefCounted
## World-space posts, authored against actual furniture. No model loads in a chunk job.
const W := preload("res://world/city/CityWarren.gd")
const Lib := preload("res://world/city/PropLib.gd")
const COURIER := "res://assets/models/interior_staff/postal_courier.glb"
const MECHANIC := "res://assets/models/interior_staff/shift_mechanic.glb"
const FIXTURES := [&"repair_workbench", &"breaker_cabinet"]
const VISE_STAND := Vector3(0.5175, 0.0, 0.7725) # from the measured jaw centre, in fixture space
const PLAYER_PAD := 0.425 # radius 0.42 plus clearance; does not alter either collision shape
const VISITOR_DISTANCE := 0.80

static func add(ip, w: Dictionary, role: StringName, feet: Vector3, forward: Vector3, prop_id: StringName, fixture: Transform3D) -> void:
	# The compound key remains stable when streaming a chunk out and back in.
	var id := "%s:%s:%s:%s" % [role, w.key, w.t, w.s]
	if ip.staff_sites.has(id):
		return
	ip.staff_sites[id] = {"id": id, "role": role, "xf": Transform3D(Basis.looking_at(forward, Vector3.UP, true), feet),
		"path": COURIER if role == &"courier" else MECHANIC, "support": prop_id, "fixture": fixture,
		"key": w.key, "tier": w.t, "side": w.s, "seed": w.seed, "entry": W.pt(w, float(w.cu), 0.0, 0.0)}

static func fixture_counts(ip) -> Vector2i:
	return Vector2i((ip.props.get(FIXTURES[0], []) as Array).size(), (ip.props.get(FIXTURES[1], []) as Array).size())

static func place_mechanic(ip, w: Dictionary, bounds: Rect2, occupied: Array, initial: Vector2i, keep_count: int) -> void:
	# Only this furnished room's new props; door keep-outs are included in occupied.
	for i in FIXTURES.size():
		var id: StringName = FIXTURES[i]
		var props: Array = ip.props.get(id, [])
		for j in range(initial[i], props.size()):
			var xf: Transform3D = props[j]
			var face := xf.basis.z.normalized()
			var feet := xf.origin + face * (Lib.size(id).z * 0.5 + 0.44)
			var radius := 0.36
			if id == &"repair_workbench":
				feet = xf * VISE_STAND
				radius = 0.30 # the actual stationary capsule radius is 0.28
			var uv := _room_uv(w, feet)
			var pad := Rect2(uv, Vector2.ZERO).grow(radius)
			if not bounds.encloses(pad):
				continue
			var free := true
			for rect: Rect2 in occupied:
				if rect.intersects(pad):
					free = false
					break
			# A visitor stops behind the worker, not inside the vise or the worker's capsule.
			var visitor := _room_uv(w, feet + face * VISITOR_DISTANCE)
			if free and _can_approach(Vector2(w.cu, w.nd), visitor, uv, bounds, occupied, keep_count):
				add(ip, w, &"mechanic", feet, -face, id, xf)
				return


static func _room_uv(w: Dictionary, p: Vector3) -> Vector2:
	var side: Vector2i = w.s
	return Vector2(p.z, (float(w.face) - p.x) * side.x) if side.x != 0 else Vector2(p.x, (float(w.face) - p.z) * side.y)


static func _can_approach(mouth: Vector2, visitor: Vector2, worker: Vector2, bounds: Rect2, occupied: Array, keep_count: int) -> bool:
	var inside := bounds.grow(-PLAYER_PAD)
	if not inside.has_point(visitor):
		return false
	# WarrenBuild reserves the centre of the open entry as a keep-out for furniture.
	# Enter on its centreline; only this threshold may be crossed, only on that first leg.
	var doorway := -1
	for i in keep_count:
		if (occupied[i] as Rect2).get_center().is_equal_approx(mouth):
			doorway = i
			break
	if doorway < 0:
		return false
	var landing := Vector2(mouth.x, (occupied[doorway] as Rect2).end.y + PLAYER_PAD + 0.02)
	if not inside.has_point(landing):
		return false
	var obstacles := occupied.duplicate()
	obstacles.append(Rect2(worker, Vector2.ZERO).grow(0.28))
	var throat := obstacles.duplicate()
	throat.remove_at(doorway)
	if not _aisle_clear(mouth, landing, throat):
		return false
	# The entire rest of the walk (including its end) avoids ALL door zones and props.
	for bend: Vector2 in [landing, Vector2(landing.x, visitor.y), Vector2(visitor.x, landing.y)]:
		if _aisle_clear(landing, bend, obstacles) and _aisle_clear(bend, visitor, obstacles):
			return true
	return false


static func _aisle_clear(a: Vector2, b: Vector2, occupied: Array) -> bool:
	var swept := Rect2(a.min(b), (a-b).abs()).grow(PLAYER_PAD)
	for obstacle: Rect2 in occupied:
		if not obstacle.intersects(swept, true):
			continue
		var r := obstacle.grow(PLAYER_PAD)
		var slab := AABB(Vector3(r.position.x, -1.0, r.position.y), Vector3(r.size.x, 2.0, r.size.y))
		if r.has_point(a) or r.has_point(b) or slab.intersects_segment(Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y)) != null:
			return false
	return true
