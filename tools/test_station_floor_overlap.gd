extends SceneTree
## Плиты пола на стыке станции и пролёта имеют одну видимую верхнюю грань.
## Коллизия пролёта сохраняет прежнее перекрытие с платформами.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var builder = load("res://world/gen/CellBuilder.gd")
	var grid = load("res://world/gen/WorldGrid.gd")
	var mats = load("res://world/WorldMaterials.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	var errors: Array[String] = []
	var cases := 0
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
			var dir := Vector3(1, 0, 0) if delta.x != 0 else Vector3(0, 0, 1)
			var perp := Vector3(0, 0, 1) if delta.x != 0 else Vector3(1, 0, 0)
			var pa: Vector3 = grid.node_pos(cell)
			var pb: Vector3 = grid.node_pos(neighbor)
			var half_a: float = builder.WELL_HALF if grid.district(cell) == grid.DISTRICT_WELL else builder.PLATFORM_HALF
			var half_b: float = builder.WELL_HALF if grid.district(neighbor) == grid.DISTRICT_WELL else builder.PLATFORM_HALF
			for off: float in [-0.8, -0.2, 0.2, 0.8]:
				var p1: Vector3 = pa + dir * (half_a + off) + perp * 2.2
				var p2: Vector3 = pb - dir * (half_b + off) + perp * 2.2
				_check_point([first, second], [mats.concrete(), mats.concrete_dark()], p1, errors)
				_check_point([first, second], [mats.concrete(), mats.concrete_dark()], p2, errors)
			var start: float = half_a - 1.0
			var end: float = builder.EDGE_LEN - half_b + 1.0
			var edge = batch_script.new()
			builder._build_horizontal_edge(edge, cell, neighbor)
			for along: float in [start + 0.2, start + 0.8, end - 0.8, end - 0.2]:
				for across: float in [-2.7, 0.0, 2.7]:
					_check_owned_span(edge, mats.concrete(), pa + dir * along + perp * across, errors)
			var expected_center: Vector3 = pa + dir * ((start + end) * 0.5) + Vector3(0, -0.5, 0)
			var expected_size: Vector3 = builder._along(delta.x != 0, end - start, 1.0, builder.STRIP_W)
			var found_collider := false
			for shape: Array in first._shapes:
				if (shape[0] as Transform3D).origin.is_equal_approx(expected_center) and (shape[1] as Vector3).is_equal_approx(expected_size):
					found_collider = true
			if not found_collider:
				errors.append("span collider changed: %s -> %s" % [cell, neighbor])
			cases += 1
			node.queue_free()
			await process_frame
			await physics_frame
	if cases != 6:
		errors.append("incomplete coverage")
	print("STATION FLOOR OVERLAP PASS: %d joins" % cases if errors.is_empty() else "STATION FLOOR OVERLAP FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

func _check_owned_span(batch, material: Material, point: Vector3, errors: Array[String]) -> void:
	var hits := 0
	for item: Array in batch._boxes.get(material, []):
		var xf: Transform3D = item[0]
		var size: Vector3 = item[1]
		if not xf.basis.is_equal_approx(Basis.IDENTITY):
			continue
		var top: float = xf.origin.y + size.y * 0.5
		if top > point.y + 0.001 or top < point.y - 0.021:
			continue
		if absf(point.x - xf.origin.x) < size.x * 0.5 - 0.001 and absf(point.z - xf.origin.z) < size.z * 0.5 - 0.001:
			hits += 1
	if hits != 1:
		errors.append("unloaded-neighbor span at %s has %d visible floors, expected 1" % [point, hits])


func _check_point(batches: Array, materials: Array, point: Vector3, errors: Array[String]) -> void:
	var heights: Array[float] = []
	for batch in batches:
		for mat: Material in materials:
			for item: Array in batch._boxes.get(mat, []):
				var xf: Transform3D = item[0]
				var size: Vector3 = item[1]
				if not xf.basis.is_equal_approx(Basis.IDENTITY):
					continue
				var top: float = xf.origin.y + size.y * 0.5
				if top > point.y + 0.001 or top < point.y - 0.021:
					continue
				if absf(point.x - xf.origin.x) < size.x * 0.5 - 0.001 and absf(point.z - xf.origin.z) < size.z * 0.5 - 0.001:
					heights.append(top)
	if heights.is_empty():
		errors.append("floor at %s has no visible top face" % point)
		return
	heights.sort()
	var max_height := heights[-1]
	var top_count := 0
	for h in heights:
		if absf(h - max_height) < 0.001:
			top_count += 1
	if top_count != 1:
		errors.append("floor at %s has %d coincident top faces, expected exactly one" % [point, top_count])
