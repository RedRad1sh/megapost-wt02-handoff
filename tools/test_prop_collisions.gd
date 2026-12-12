extends SceneTree
## Крупные напольные предметы локальных ячеек должны быть твёрдыми и стоять на опоре.
## Run: Godot --headless --path <project> --script res://tools/test_prop_collisions.gd

const MIN_HEIGHT := 0.8
const MIN_FOOTPRINT := 0.5
const FLOOR_TOLERANCE := 0.35

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	var builder = load("res://world/gen/CellBuilder.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	var cells := _sample_cells(grid)
	if cells.size() < 8:
		_fails.append("only %d sample cells found" % cells.size())
	var world := Node3D.new()
	root.add_child(world)
	var objects: Array[Dictionary] = []
	for cell: Vector3i in cells:
		var owner: Vector3i = grid.snap_backbone(cell)
		if world.get_node_or_null("Cell_%d_%d_%d" % [owner.x, owner.y, owner.z]) == null:
			builder.build_cell(world, owner, true)
		var node := Node3D.new()
		node.name = "Probe_%d_%d_%d" % [cell.x, cell.y, cell.z]
		world.add_child(node)
		var batch = batch_script.new()
		var ladders: Array = []
		builder._build_local(node, batch, cell, ladders)
		var floor_y: float = grid.node_pos(cell).y
		for item in _floor_objects(batch, floor_y):
			item["cell"] = cell
			item["district"] = grid.district(cell)
			item["floor_y"] = floor_y
			objects.append(item)
		batch.commit(node)
	for station: Vector3i in _sample_stations(grid):
		var node := Node3D.new()
		node.name = "Station_%d_%d_%d" % [station.x, station.y, station.z]
		world.add_child(node)
		var batch = batch_script.new()
		builder._build_backbone(node, batch, station, [], [])
		for k in range(1, 4):
			for line: Vector3i in [Vector3i(k, 0, 0), Vector3i(0, 0, k)]:
				builder.build_cell(world, station + line, true)
		var floor_y: float = grid.node_pos(station).y
		for item in _floor_objects(batch, floor_y):
			item["cell"] = station
			item["district"] = grid.district(station)
			item["floor_y"] = floor_y
			objects.append(item)
		batch.commit(node)
	await physics_frame
	await physics_frame
	var space := world.get_world_3d().direct_space_state
	for item in objects:
		var label := "%s %s %s at %s" % [item["district"], item["cell"], item["kind"], item["center"]]
		if not item["solid"]:
			_fails.append("no collision: " + label)
		var center: Vector3 = item["center"]
		var query := PhysicsRayQueryParameters3D.create(Vector3(center.x, float(item["floor_y"]) + 0.05, center.z), Vector3(center.x, float(item["floor_y"]) - 0.6, center.z))
		if space.intersect_ray(query).is_empty():
			_fails.append("no floor under: " + label)
	for cell: Vector3i in cells:
		var d: Vector3i = cell - grid.snap_backbone(cell)
		if d.y != 0 or (d.x != 0 and d.z != 0):
			continue
		var along_x := d.z == 0
		var lane := BoxShape3D.new()
		lane.size = Vector3(17.0, 1.5, 2.2) if along_x else Vector3(2.2, 1.5, 17.0)
		var lane_query := PhysicsShapeQueryParameters3D.new()
		lane_query.shape = lane
		lane_query.transform = Transform3D(Basis.IDENTITY, grid.node_pos(cell) + Vector3(0, 1.0, 0))
		var hits := space.intersect_shape(lane_query, 4)
		if not hits.is_empty():
			_fails.append("main lane blocked: %s %s by %s" % [grid.district(cell), cell, (hits[0]["collider"] as Node).get_parent().name])
	print("PROP COLLISIONS checked=%d cells=%d" % [objects.size(), cells.size()])
	world.queue_free()
	await process_frame
	if _fails.is_empty():
		print("PROP COLLISIONS PASS")
		quit(0)
	else:
		print("PROP COLLISIONS FAIL (%d)\n  " % _fails.size() + "\n  ".join(_fails))
		quit(1)


func _sample_cells(grid) -> Array[Vector3i]:
	var wanted := ["АРХИВ", "СОРТИРОВКА", "ПНЕВМОМАГИСТРАЛЬ", "МАШИННЫЙ ЗАЛ", "ЖИЛОЙ"]
	var offsets := [Vector3i(2, 0, 2), Vector3i(2, 0, 0), Vector3i(0, 0, 2), Vector3i(1, 1, 3)]
	var out: Array[Vector3i] = []
	for dist: String in wanted:
		for offset: Vector3i in offsets:
			var found := false
			for x in range(-40, 41, 4):
				for z in range(-40, 41, 4):
					var cell: Vector3i = Vector3i(x, 0, z) + offset
					if cell == Vector3i(1, 0, 1) or grid.district(cell) != dist or grid.district(grid.snap_backbone(cell)) != dist:
						continue
					out.append(cell)
					found = true
					break
				if found:
					break
	return out


func _sample_stations(grid) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var seen := {}
	for x in range(-40, 41, 4):
		for z in range(-40, 41, 4):
			var cell := Vector3i(x, 0, z)
			var dist: String = grid.district(cell)
			if seen.has(dist) or dist == grid.DISTRICT_WELL:
				continue
			seen[dist] = true
			out.append(cell)
	return out


func _floor_objects(batch, floor_y: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for material in batch._boxes:
		for item: Array in batch._boxes[material]:
			var xf: Transform3D = item[0]
			var size: Vector3 = item[1]
			if _is_floor_object(xf.origin.y - size.y * 0.5, size, floor_y):
				out.append({"kind": "box %s" % size, "center": xf.origin, "solid": _inside_any_shape(batch, xf.origin)})
	for key in batch._instances:
		var group: Dictionary = batch._instances[key]
		var entry: Dictionary = MegaMeshLib.entry(group["path"])
		if not entry.get("ok", false):
			continue
		for placed: Transform3D in group["xforms"]:
			var box: AABB = placed * (entry["mesh"] as Mesh).get_aabb()
			if not _is_floor_object(box.position.y, box.size, floor_y):
				continue
			out.append({"kind": String(group["path"]).get_file(), "center": box.get_center(), "solid": _inside_any_shape(batch, box.get_center())})
	return out


func _inside_any_shape(batch, point: Vector3) -> bool:
	for shape: Array in batch._shapes:
		var local: Vector3 = (shape[0] as Transform3D).affine_inverse() * point
		var half: Vector3 = (shape[1] as Vector3) * 0.5 + Vector3.ONE * 0.2
		if absf(local.x) <= half.x and absf(local.y) <= half.y and absf(local.z) <= half.z:
			return true
	return false


func _is_floor_object(bottom: float, size: Vector3, floor_y: float) -> bool:
	# Пролёты шире 12 м — своды и рамы над проходом, а не предметы на полу.
	return absf(bottom - floor_y) < FLOOR_TOLERANCE and size.y >= MIN_HEIGHT and size.x * size.z >= MIN_FOOTPRINT and maxf(size.x, size.z) < 12.0
