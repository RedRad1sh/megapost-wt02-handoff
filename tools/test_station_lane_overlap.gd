extends SceneTree
## У полос станции не должно быть двух видимых верхних граней в одной точке.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var builder = load("res://world/gen/CellBuilder.gd")
	var grid = load("res://world/gen/WorldGrid.gd")
	var mats = load("res://world/WorldMaterials.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	var errors: Array[String] = []
	var cases := 0
	for origin: Vector3 in [Vector3.ZERO, Vector3(24.0, 8.0, -96.0)]:
		for elevator: bool in [false, true]:
			var node := Node3D.new()
			root.add_child(node)
			var batch = batch_script.new()
			builder._build_full_platform(node, batch, Vector3i.ZERO, origin, Vector3(8, 0, 8), elevator, Vector3(-8, 0, -8), 24.0)
			var lane: Material = mats.floor_lane()
			var boxes: Array = batch._boxes.get(lane, [])
			if boxes.is_empty():
				errors.append("station lane geometry is missing")
			else:
				_check_lane(boxes, origin, errors)
			cases += 1
			node.queue_free()
			await process_frame
			await physics_frame
	for cell: Vector3i in [Vector3i.ZERO, Vector3i(-4, 0, -4), Vector3i(0, 0, -12), Vector3i(4, 0, 4), Vector3i(-4, 3, -4)]:
		var node := Node3D.new()
		root.add_child(node)
		var batch = batch_script.new()
		var ladders: Array = []
		var elevators: Array = []
		builder._build_backbone(node, batch, cell, ladders, elevators)
		_check_world_lane(batch._boxes.get(mats.floor_lane(), []), Vector3(cell) * Vector3(24, 8, 24), errors)
		cases += 1
		node.queue_free()
		await process_frame
		await physics_frame
	for cell: Vector3i in [Vector3i.ZERO, Vector3i(-4, 0, -4), Vector3i(8, 0, 8)]:
		for delta: Vector3i in [Vector3i(4, 0, 0), Vector3i(0, 0, 4)]:
			var node := Node3D.new()
			root.add_child(node)
			var first = batch_script.new()
			var second = batch_script.new()
			var ladders: Array = []
			var elevators: Array = []
			var neighbor: Vector3i = cell + delta
			builder._build_backbone(node, first, cell, ladders, elevators)
			builder._build_backbone(node, second, neighbor, ladders, elevators)
			var pa: Vector3 = Vector3(cell) * Vector3(24, 8, 24)
			var dir := Vector3(1, 0, 0) if delta.x else Vector3(0, 0, 1)
			var half_b: float = builder.WELL_HALF if grid.district(neighbor) == grid.DISTRICT_WELL else builder.PLATFORM_HALF
			var end: float = builder.EDGE_LEN - half_b + 1.0
			var all_boxes: Array = (first._boxes.get(mats.floor_lane(), []) as Array).duplicate()
			all_boxes.append_array(second._boxes.get(mats.floor_lane(), []))
			for off: float in [-0.8, -0.2, 0.2, 0.8]:
				var p: Vector3 = pa + dir * (builder.EDGE_LEN - half_b + off) + Vector3.UP * 0.10
				if absf(off) < 0.21:
					_check_lane_top(all_boxes, p, errors)
			var edge_point: Vector3 = pa + dir * (builder.EDGE_LEN - half_b + 0.2) + Vector3.UP * 0.10
			if absf(edge_point.x - pa.x) <= builder.PLATFORM_HALF and absf(edge_point.z - pa.z) <= builder.PLATFORM_HALF:
				_check_lane_top(first._boxes.get(mats.floor_lane(), []), edge_point, errors)
			cases += 1
			node.queue_free()
			await process_frame
			await physics_frame
	if cases != 15:
		errors.append("incomplete station and junction coverage")
	print("STATION LANE OVERLAP PASS: %d cases" % cases if errors.is_empty() else "STATION LANE OVERLAP FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

func _check_lane_top(boxes: Array, point: Vector3, errors: Array[String]) -> void:
	var heights: Array[float] = []
	for item: Array in boxes:
		var xf: Transform3D = item[0]
		var size: Vector3 = item[1]
		var top: float = xf.origin.y + size.y * 0.5
		if top > point.y + 0.001 or top < point.y - 0.021:
			continue
		if absf(point.x - xf.origin.x) < size.x * 0.5 - 0.001 and absf(point.z - xf.origin.z) < size.z * 0.5 - 0.001:
			heights.append(top)
	if heights.is_empty():
		errors.append("lane at %s has no visible top" % point)
		return
	heights.sort()
	var top_count := 0
	for h in heights:
		if absf(h - heights[-1]) < 0.001:
			top_count += 1
	if top_count != 1:
		errors.append("lane at %s has %d coincident top faces" % [point, top_count])


func _check_world_lane(boxes: Array, origin: Vector3, errors: Array[String]) -> void:
	if boxes.size() < 5:
		errors.append("station and two outgoing lane strips are missing")
		return
	# Станция закрывает отметки 10..11 м: пролёты должны начинаться после неё.
	for point: Vector2 in [Vector2(10.2, 0.0), Vector2(10.8, 0.0), Vector2(11.2, 0.0), Vector2(0.0, 10.2), Vector2(0.0, 10.8), Vector2(0.0, 11.2)]:
		var hits := 0
		for item: Array in boxes:
			var xf: Transform3D = item[0]
			var half: Vector3 = (item[1] as Vector3) * 0.5
			if absf(origin.x + point.x - xf.origin.x) < half.x - 0.0001 and absf(origin.z + point.y - xf.origin.z) < half.z - 0.0001:
				hits += 1
		if hits != 1:
			errors.append("station junction %s at %s has %d visible lane faces" % [point, origin, hits])

func _check_lane(boxes: Array, origin: Vector3, errors: Array[String]) -> void:
	var area := 0.0
	for item: Array in boxes:
		var xf: Transform3D = item[0]
		var size: Vector3 = item[1]
		if not xf.basis.is_equal_approx(Basis.IDENTITY) or not is_equal_approx(xf.origin.y - origin.y, 0.08) or not is_equal_approx(size.y, 0.04):
			errors.append("lane changed orientation or height")
		area += size.x * size.z
	var expected_area := 2.0 * 22.0 * 2.8 - 2.8 * 2.8
	if absf(area - expected_area) > 0.01:
		errors.append("lane area %.3f includes duplicated or missing surface, expected %.3f" % [area, expected_area])
	for x: float in [-10.9, -3.0, -0.7, 0.0, 0.7, 3.0, 10.9]:
		for z: float in [-10.9, -3.0, -0.7, 0.0, 0.7, 3.0, 10.9]:
			var point := origin + Vector3(x, 0.02, z)
			var hits := 0
			for item: Array in boxes:
				var xf: Transform3D = item[0]
				var half: Vector3 = (item[1] as Vector3) * 0.5
				if absf(point.x - xf.origin.x) < half.x - 0.0001 and absf(point.z - xf.origin.z) < half.z - 0.0001:
					hits += 1
			var wanted := 1 if absf(x) < 1.4 or absf(z) < 1.4 else 0
			if hits != wanted:
				errors.append("lane sample (%s,%s): %d top faces, expected %d" % [x, z, hits, wanted])
