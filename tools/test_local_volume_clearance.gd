extends SceneTree
## Raised postal masses must expose explicit load paths and district portals.
## Run: Godot --headless --path <project> --script res://tools/test_local_volume_clearance.gd

var _fails: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	var builder = load("res://world/gen/CellBuilder.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	var profiles: Array[Vector3i] = [Vector3i(0, -150, 0), Vector3i(0, -60, 0), Vector3i(0, 0, 0), Vector3i(0, 60, 0), Vector3i(0, 60, 0), Vector3i(0, 75, 0)]
	for cell: Vector3i in profiles:
		var batch = batch_script.new()
		builder._build_backbone_profile(batch, cell, grid.node_pos(cell), grid.postal_zone_profile(cell))
		var mass_supports := 0
		for link: Dictionary in batch.support_links:
			if String(link.get("role", "")).begins_with("mass_support"):
				mass_supports += 1
		var raised_masses := 0
		for mat in batch._boxes:
			for item: Array in batch._boxes[mat]:
				var xf: Transform3D = item[0]
				var size: Vector3 = item[1]
				if xf.origin.y - size.y * 0.5 > grid.node_pos(cell).y + 0.01 and size.y > 0.5:
					raised_masses += 1
		if raised_masses > 0:
			_check(mass_supports >= 2, "raised profile %s has no paired load path" % cell)
	_check_machinery_clearance(grid, builder, batch_script)
	_check_local_ladder_landings(grid, builder, batch_script)
	var boundary_cell := _find_boundary(grid)
	var boundary_found := boundary_cell.x != 999999
	_check(boundary_found, "no district boundary found")
	if boundary_found:
		var node := Node3D.new()
		root.add_child(node)
		var batch = batch_script.new()
		builder._build_backbone(node, batch, boundary_cell, [], [])
		var portals := node.find_children("DistrictPortal*", "Node3D", true, false)
		_check(portals.size() > 0, "district transition has no walkable portal frame")
		if portals.size() > 0:
			var portal := portals[0] as Node3D
			_check(String(portal.get_meta("source_district", "")) != "", "portal has no source district")
			_check(String(portal.get_meta("destination_district", "")) != "", "portal has no destination district")
		var signs := node.find_children("DistrictAddress*", "Node3D", true, false)
		_check(signs.size() > 0, "district transition has no readable address sign")
		node.free()
	await process_frame
	if _fails.is_empty():
		print("LOCAL VOLUME CLEARANCE PASS")
		quit(0)
	else:
		print("LOCAL VOLUME CLEARANCE FAIL (%d): %s" % [_fails.size(), "; ".join(_fails)])
		quit(1)

func _check_local_ladder_landings(grid, builder, batch_script) -> void:
	var near_top_checked := false
	for base: Vector3i in [Vector3i(-24, 60, -16), Vector3i(0, 72, 0), Vector3i(-24, 72, -16), Vector3i(24, 72, 24), Vector3i(-49, 72, -28), Vector3i(48, 72, 48)]:
		var checked := false
		for dx in range(1, 4):
			for dz in range(1, 4):
				var cell := base + Vector3i(dx, 0, dz)
				if grid.district(cell) in [grid.DISTRICT_WELL, grid.DISTRICT_MONOLITH]:
					continue
				var node := Node3D.new()
				var lower_batch = batch_script.new()
				var ladders: Array = []
				builder._build_local(node, lower_batch, cell, ladders)
				for ladder in ladders:
					var upper_batch = batch_script.new()
					builder._build_local(node, upper_batch, cell + Vector3i.UP, [])
					var floor_y: float = grid.node_pos(cell + Vector3i.UP).y
					var exit := (ladder as Node3D).position + Vector3(-1.7, 8.0, 0.0)
					var supported := false
					for shape: Array in upper_batch._shapes:
						var xf: Transform3D = shape[0]
						var size: Vector3 = shape[1]
						if absf(xf.origin.y + size.y * 0.5 - floor_y) < 0.1 and absf(exit.x - xf.origin.x) <= size.x * 0.5 and absf(exit.z - xf.origin.z) <= size.z * 0.5:
							supported = true
					_check(supported, "local ladder has no upper landing at %s" % cell)
					checked = true
				node.free()
				if checked:
					break
			if checked:
				break
		if base.y >= 72 and checked:
			near_top_checked = true
	_check(near_top_checked, "no local ladder sampled near the new upper terminal")


func _check_machinery_clearance(grid, builder, batch_script) -> void:
	var mesh_lib = load("res://core/MegaMeshLib.gd")
	var entry: Dictionary = mesh_lib.entry(builder.MODEL_MACH_A)
	_check(entry.get("ok", false), "machinery model did not load")
	if not entry.get("ok", false):
		return
	print("MACH_A imported bounds: ", entry["aabb"])
	for x in range(1, 4):
		for z in range(1, 4):
			var cell := Vector3i(x, 1, z)
			var cp: Vector3 = grid.node_pos(cell)
			var lower = batch_script.new()
			var upper = batch_script.new()
			builder._build_local_building_volumes(lower, cell, cell, cp, "СОРТИРОВКА")
			builder._build_local_building_volumes(upper, cell + Vector3i.UP, cell + Vector3i.UP, cp + Vector3.UP * 8.0, "СОРТИРОВКА")
			# Include the real next-floor slab, not only the repeated solid block.
			var holes: Array[Rect2] = []
			builder._slab_with_holes(upper, cp + Vector3.UP * 8.0, Rect2(-8.8, -8.8, 17.6, 17.6), holes)
			builder._slab_with_holes(lower, cp, Rect2(-8.8, -8.8, 17.6, 17.6), holes)
			builder._build_local_structural_frame(lower, cell, cell, cp, "СОРТИРОВКА")
			var count := 0
			for group: Dictionary in lower._instances.values():
				if group["path"] != builder.MODEL_MACH_A:
					continue
				for xf: Transform3D in group["xforms"]:
					count += 1
					var bounds: AABB = xf * (entry["mesh"] as Mesh).get_aabb()
					_check(bounds.size.length() > 0.5, "machinery was reduced to an invisible substitute")
					for mat in upper._boxes:
						for item: Array in upper._boxes[mat]:
							var other: AABB = (item[0] as Transform3D) * AABB(-(item[1] as Vector3) * 0.5, item[1])
							_check(not bounds.intersects(other), "machinery crosses actual next-floor geometry at %s" % cell)
					var supported := false
					var collision := false
					for shape: Array in lower._shapes:
						var other: AABB = (shape[0] as Transform3D) * AABB(-(shape[1] as Vector3) * 0.5, shape[1])
						if other.position.is_equal_approx(bounds.position) and other.size.is_equal_approx(bounds.size):
							collision = true
							continue
						_check(not bounds.grow(-0.01).intersects(other), "machinery intersects same-tier solid volume")
						if absf(other.end.y - bounds.position.y) < 0.01 and other.position.x <= bounds.position.x and other.end.x >= bounds.end.x and other.position.z <= bounds.position.z and other.end.z >= bounds.end.z:
							supported = true
							_check(other.end.y <= cp.y + 0.3 and other.position.y <= cp.y + 0.01, "maintenance shelf is not a supported walk-up step")
							_check(other.end.x - bounds.end.x >= 1.0, "maintenance shelf lacks a metre-wide access apron")
							_check(other.position.x >= cp.x - 8.8 and other.end.x <= cp.x + 8.8 and other.position.z >= cp.z - 8.8 and other.end.z <= cp.z + 8.8, "shelf exceeds pad bounds")
					_check(supported, "machinery footprint has no supporting collision shelf")
					_check(collision, "machinery has no bounded collision")
					var access := AABB(Vector3(bounds.end.x + 0.05, bounds.position.y + 0.01, bounds.get_center().z - 0.5), Vector3(1.0, 2.0, 1.0))
					for mat in lower._boxes:
						for item: Array in lower._boxes[mat]:
							var other: AABB = (item[0] as Transform3D) * AABB(-(item[1] as Vector3) * 0.5, item[1])
							_check(not bounds.grow(-0.01).intersects(other), "machinery clips emitted same-tier geometry")
							_check(not access.intersects(other), "maintenance access apron is obstructed")
			_check(count == 1, "dy1 machinery was removed instead of relocated")


func _find_boundary(grid) -> Vector3i:
	for x in range(-12, 13, 4):
		for z in range(-12, 13, 4):
			var cell := Vector3i(x, 0, z)
			if grid.district(cell) != grid.district(cell + Vector3i(4, 0, 0)):
				return cell
	return Vector3i(999999, 999999, 999999)

func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails.append(message)
