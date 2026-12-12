extends SceneTree
## Headless test for world/gen/CellBuilder.gd (structural cells, ladders, elevators).
## Run: Godot --headless --path <project> --script res://tools/test_cell_build.gd
## Prints "CELLS PASS" (exit 0) or "CELLS FAIL <reasons>" (exit 1).

const RANGE_X := Vector2i(-4, 4)
const RANGE_Y := Vector2i(-3, 3)
const RANGE_Z := Vector2i(-4, 4)
const NON_BACKBONE_COUNT := 30

var _fails: Array[String] = []
var Grid = null
var Builder = null
var _space: PhysicsDirectSpaceState3D = null


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)


func _finish() -> void:
	if _fails.is_empty():
		print("CELLS PASS")
		quit(0)
	else:
		var shown := _fails.slice(0, 40)
		print("CELLS FAIL (%d) " % _fails.size(), "; ".join(shown))
		quit(1)


func _initialize() -> void:
	_run.call_deferred()


func _ray(from: Vector3, to: Vector3, from_inside: bool = false) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.hit_from_inside = from_inside
	return _space.intersect_ray(q)


func _run() -> void:
	Grid = load("res://world/gen/WorldGrid.gd")
	var mats = load("res://world/WorldMaterials.gd")
	var ladder_script = load("res://world/interactables/Ladder.gd")
	var ladder_scene = load("res://world/interactables/Ladder.tscn")
	Builder = load("res://world/gen/CellBuilder.gd")
	if Grid == null:
		_fails.append("could not load WorldGrid.gd")
	if mats == null or not mats.can_instantiate():
		_fails.append("could not load WorldMaterials.gd")
	if ladder_script == null or not ladder_script.can_instantiate() or ladder_scene == null:
		_fails.append("could not load Ladder.gd/.tscn")
	if Builder == null:
		_fails.append("could not load res://world/gen/CellBuilder.gd")
	if not _fails.is_empty():
		_finish()
		return

	if OS.get_cmdline_user_args().has("--station-details"):
		await _test_station_details()
		_finish()
		return

	var world := Node3D.new()
	world.name = "TestWorld"
	root.add_child(world)

	var backbones: Array[Vector3i] = []
	var built := {}
	var ladders: Array = []
	var elevators: Array = []
	for x in range(RANGE_X.x, RANGE_X.y + 1):
		for y in range(RANGE_Y.x, RANGE_Y.y + 1):
			for z in range(RANGE_Z.x, RANGE_Z.y + 1):
				var c := Vector3i(x, y, z)
				if Grid.is_backbone(c):
					backbones.append(c)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	var extras: Array[Vector3i] = []
	var guard := 0
	while extras.size() < NON_BACKBONE_COUNT and guard < 5000:
		guard += 1
		var c := Vector3i(rng.randi_range(RANGE_X.x, RANGE_X.y), rng.randi_range(RANGE_Y.x, RANGE_Y.y), rng.randi_range(RANGE_Z.x, RANGE_Z.y))
		if Grid.is_backbone(c) or extras.has(c):
			continue
		extras.append(c)

	var well = _find_well_backbone()
	# Guaranteed coverage for (f): one МОНОЛИТ cell on an X edge line and one on a Z line.
	for line_d: Vector3i in [Vector3i(2, 0, 0), Vector3i(0, 0, 2)]:
		var mono = _find_monolith_line_cell(line_d)
		if mono == null:
			_fails.append("(f) no МОНОЛИТ line cell found for %s" % line_d)
		else:
			extras.append(mono)
			extras.append(Grid.snap_backbone(mono))  # owner of the edge strip that floors the corridor
	var to_build: Array[Vector3i] = []
	to_build.append_array(backbones)
	for c in extras:
		if not to_build.has(c):
			to_build.append(c)
	if well != null:
		to_build.append(well)

	for c in to_build:
		var res = Builder.build_cell(world, c)
		if not (res is Dictionary):
			_fails.append("build_cell(%s) did not return Dictionary" % c)
			continue
		for key in ["node", "stats", "ladders", "elevators"]:
			_check(res.has(key), "build_cell(%s) result missing '%s'" % [c, key])
		var node = res.get("node")
		_check(node is Node3D and (node as Node3D).get_parent() == world, "build_cell(%s) node not a child Node3D of parent" % c)
		built[c] = true
		ladders.append_array(res.get("ladders", []))
		elevators.append_array(res.get("elevators", []))

	await physics_frame
	await physics_frame
	_space = root.get_world_3d().direct_space_state

	# (a) backbone platforms
	for c in backbones:
		var p: Vector3 = Grid.node_pos(c) + Vector3(3, 2, 3)
		_check(not _ray(p, p + Vector3.DOWN * 4.0).is_empty(), "(a) no floor at backbone %s" % c)

	# (b) horizontal edges
	for c in backbones:
		for d in [Vector3i(4, 0, 0), Vector3i(0, 0, 4)]:
			var n: Vector3i = c + d
			if not built.has(n):
				continue
			var mid: Vector3 = (Grid.node_pos(c) + Grid.node_pos(n)) * 0.5 + Vector3.UP * 2.0
			_check(not _ray(mid, mid + Vector3.DOWN * 4.0).is_empty(), "(b) no strip on edge %s->%s (%s)" % [c, n, Grid.edge_kind(c, n)])

	# (c) vertical access exists
	var ladder_count := 0
	for l in ladders:
		if is_instance_valid(l) and l is Area3D and (l as Node).is_in_group("ladder_shaft"):
			ladder_count += 1
	var elevator_count := 0
	for e in elevators:
		if is_instance_valid(e) and e is Node3D and (e as Node).get_script() != null and str((e as Node).get_script().resource_path).ends_with("IndustrialElevator.gd"):
			elevator_count += 1
	_check(ladder_count >= 1, "(c) no Ladder built")
	_check(elevator_count >= 1, "(c) no IndustrialElevator built")

	# (d) ladders stand on floor and exit through a hole
	for l in ladders:
		if not (is_instance_valid(l) and l is Node3D):
			continue
		var bottom: Vector3 = (l as Node3D).global_position
		var h: float = float(l.get("height")) if l.get("height") != null else 0.0
		var below := _ray(bottom + Vector3.UP * 0.3, bottom + Vector3.DOWN * 1.5)
		_check(not below.is_empty(), "(d) ladder at %s has no floor within 1.5 m" % bottom)
		var top := bottom + Vector3.UP * h
		var through := _ray(top + Vector3.UP * 2.0, top + Vector3.DOWN * 0.5)
		_check(through.is_empty(), "(d) ladder at %s top blocked (no hole) at y=%.1f" % [bottom, top.y])

	# (f) local cells: walkable pad, walkways toward -X/-Z inside the box, open МОНОЛИТ corridor
	for c in extras:
		var b: Vector3i = Grid.snap_backbone(c)
		var d: Vector3i = c - b
		if d.x == 0 and d.z == 0:
			continue
		var cp: Vector3 = Grid.node_pos(c)
		var dist: String = Grid.district(c)
		var on_x: bool = d.y == 0 and d.z == 0
		var on_z: bool = d.y == 0 and d.x == 0
		if dist == "КОЛОДЕЦ":
			continue
		if dist == "МОНОЛИТ":
			if on_x or on_z:
				var axis := Vector3(1, 0, 0) if on_x else Vector3(0, 0, 1)
				var probe := cp + Vector3.UP * 1.5
				_check(_ray(probe - axis * 11.0, probe + axis * 11.0, true).is_empty(), "(f) МОНОЛИТ corridor blocked in %s" % c)
				_check(not _ray(probe, probe + Vector3.DOWN * 3.0).is_empty(), "(f) МОНОЛИТ corridor has no floor in %s" % c)
			continue
		var top := cp + Vector3(-3, 2, -3)
		_check(not _ray(top, top + Vector3.DOWN * 4.0).is_empty(), "(f) no pad floor in local %s (%s)" % [c, dist])
		for e: Vector3i in [Vector3i(-1, 0, 0), Vector3i(0, 0, -1)]:
			var nd: Vector3i = d + e
			if nd.x < 0 or nd.z < 0 or (nd.x == 0 and nd.z == 0):
				continue
			var mid := cp + Vector3(e.x, 0, e.z) * 12.0 + Vector3.UP * 2.0
			_check(not _ray(mid, mid + Vector3.DOWN * 4.0).is_empty(), "(f) no walkway %s -> %s" % [c, c + e])

	# (e) КОЛОДЕЦ platform is narrow
	if well == null:
		_fails.append("(e) no КОЛОДЕЦ backbone found in search window")
	else:
		var wp: Vector3 = Grid.node_pos(well)
		var miss_from := wp + Vector3(0, 2, -8)
		_check(_ray(miss_from, miss_from + Vector3.DOWN * 4.0).is_empty(), "(e) КОЛОДЕЦ %s has floor at offset (0,-8)" % well)
		var hit_from := wp + Vector3(3, 2, -3)
		_check(not _ray(hit_from, hit_from + Vector3.DOWN * 4.0).is_empty(), "(e) КОЛОДЕЦ %s has no floor at offset (3,-3)" % well)

	_space = null
	world.queue_free()
	await process_frame
	await physics_frame
	await process_frame
	_finish()


func _test_station_details() -> void:
	for lift in [false, true]:
		var host := Node3D.new()
		root.add_child(host)
		var batch = load("res://core/WorldBatch.gd").new()
		Builder._build_full_platform(host, batch, Vector3i.ZERO, Vector3.ZERO, Vector3(8, 0, 8), lift, Vector3(-8, 0, -8), 24.0)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var shifted: bool = lift and sx < 0 and sz < 0
				var center := Vector3(sx * (12.3 if shifted else 11.5), 11, sz * (12.3 if shifted else 11.5))
				_check(_has_shape(batch, center, Vector3(2.5, 26, 2.5)), "pylon collision moved near elevator")
				_check(_has_profile(host, AABB(center - Vector3(1.5, 11, 1.5), Vector3(3, 22, 3))), "pylon still lacks profiled mesh")
		for direction in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var tangent: Vector3 = Vector3(0, 0, 1) if direction.x != 0 else Vector3.RIGHT
			for side in [-1.0, 1.0]:
				var center: Vector3 = direction * 10.55 + tangent * side * 3.55 + Vector3.UP * 2.6
				var size := Vector3(0.9, 5.2, 1.1) if direction.x != 0 else Vector3(1.1, 5.2, 0.9)
				_check(_has_shape(batch, center, size), "portal collision changed")
				_check(_has_profile(host, AABB(center - size * 0.7, size * 1.4)), "portal upright still lacks profiled mesh")
			var opening_size := Vector3(1.2, 4.17, 5.98) if direction.x != 0 else Vector3(5.98, 4.17, 1.2)
			var opening := AABB(direction * 10.55 + Vector3.UP * 2.235 - opening_size * 0.5, opening_size)
			_check(_profile_clearance(host, opening), "portal detail intrudes into original passage")
		batch.commit(host)
		await physics_frame
		await physics_frame
		_space = root.get_world_3d().direct_space_state
		for direction in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var tangent: Vector3 = direction.cross(Vector3.UP)
			for lateral in [-2.7, 0.0, 2.7]:
				var start: Vector3 = direction * 8 + tangent * lateral + Vector3.UP * 1.7
				_check(_ray(start, start + direction * 5).is_empty(), "portal crossing blocked")
		_check(not _ray(Vector3(3, 2, 3), Vector3(3, -2, 3)).is_empty(), "station floor missing")
		host.free()
	_test_profile_meshes()


func _test_profile_meshes() -> void:
	var kit = load("res://world/gen/StationStructureKit.gd")
	var reference: Array = []
	for face in 4:
		var rotation := Basis(Vector3.UP, float(face) * PI * 0.5)
		var host := Node3D.new()
		var geometry = kit.new()
		geometry.portal(Vector3.ZERO, rotation * Vector3.BACK)
		geometry.commit(host)
		var bad_uv := 0
		var bad_rotation := 0
		for child in host.get_children():
			var arrays: Array = child.mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			for i in range(0, vertices.size(), 3):
				if absf((uv[i + 1] - uv[i]).cross(uv[i + 2] - uv[i])) < 0.00000001:
					bad_uv += 1
			if face == 0:
				reference.append(vertices)
			else:
				var original: PackedVector3Array = reference[child.get_index()]
				for i in vertices.size():
					if vertices[i].distance_to(rotation * original[i]) > 0.0001:
						bad_rotation += 1
		_check(bad_uv == 0, "profile has %d collapsed UV triangles" % bad_uv)
		_check(bad_rotation == 0, "portal orientation changes %d vertices instead of rotating" % bad_rotation)
		host.free()


func _profile_clearance(host: Node3D, bounds: AABB) -> bool:
	for child in host.get_children():
		if not child is MeshInstance3D or child.mesh == null:
			continue
		for surface in child.mesh.get_surface_count():
			var vertices: PackedVector3Array = child.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				if bounds.has_point(child.transform * vertex):
					return false
	return true


func _has_shape(batch, center: Vector3, size: Vector3) -> bool:
	for item in batch._shapes:
		if (item[0] as Transform3D).origin.is_equal_approx(center) and (item[1] as Vector3).is_equal_approx(size):
			return true
	return false


func _has_profile(host: Node3D, bounds: AABB) -> bool:
	for child in host.get_children():
		if not child is MeshInstance3D or child.mesh == null:
			continue
		for surface in child.mesh.get_surface_count():
			var arrays: Array = child.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for i in vertices.size():
				var normal := normals[i].abs()
				if bounds.has_point(child.transform * vertices[i]) and normal.x > 0.2 and normal.z > 0.2:
					return true
	return false


## Isolated КОЛОДЕЦ backbone (>= 2 backbone steps from the main block), so no neighbour strip or walkway reaches (0,-8).
func _find_well_backbone():
	for r in range(3, 16):
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				if maxi(absi(x), absi(z)) != r:
					continue
				for ty in range(-4, 5):
					var c := Vector3i(x * 4, ty * 3, z * 4)
					if Grid.district(c) == "КОЛОДЕЦ":
						return c
	return null


## МОНОЛИТ-ячейка с заданным смещением внутри коробки узла (на линии пролёта), вне основного блока.
func _find_monolith_line_cell(d: Vector3i):
	for r in range(3, 20):
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				if maxi(absi(x), absi(z)) != r:
					continue
				for ty in range(-4, 5):
					var c := Vector3i(x * 4, ty * 3, z * 4) + d
					if Grid.district(c) == "МОНОЛИТ":
						return c
	return null
