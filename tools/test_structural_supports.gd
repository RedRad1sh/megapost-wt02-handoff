extends SceneTree
## Structural members must form an explicit load path between real supports.
## Run: Godot --headless --path <project> --script res://tools/test_structural_supports.gd

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var kit = load("res://world/gen/StructuralKit.gd")
	if kit == null:
		_check(false, "StructuralKit.gd is missing")
		_finish()
		return
	var batch_script = load("res://core/WorldBatch.gd")
	var mats = load("res://world/WorldMaterials.gd")
	var batch = batch_script.new()
	var a := Vector3.ZERO
	var b := Vector3(4.0, 3.0, 0.0)
	kit.beam(batch, a, b, Vector2(0.2, 0.2), mats.steel(), false, "test_beam")
	_check(batch.support_links.size() == 1 and batch.support_links[0] == {"kind":"beam", "from":a, "to":b, "role":"test_beam"}, "beam support link is wrong")
	var boxes: Array = batch._boxes.get(mats.steel(), [])
	_check(boxes.size() == 1, "beam did not emit exactly one oriented mesh box")
	if boxes.size() == 1:
		var xf: Transform3D = boxes[0][0]
		var size: Vector3 = boxes[0][1]
		_check(not xf.basis.is_equal_approx(Basis.IDENTITY), "sloped beam has no rotated basis")
		_check(absf(size.y - 5.0) < 0.001, "sloped beam length is not 5 metres")
	var span_a := Vector3.ZERO
	var span_b := Vector3(96.0, 0.0, 0.0)
	var start_anchor := Vector3(-1.5, -1.2, 0.0)
	var end_anchor := Vector3(97.5, -1.2, 0.0)
	kit.truss_span(batch, span_a, span_b, start_anchor, end_anchor, 6.0, 4.0, mats.dark_steel())
	var diagonals := 0
	var top_chords := 0
	var bottom_chords := 0
	for link: Dictionary in batch.support_links:
		if link["role"] == "truss_diagonal":
			diagonals += 1
		elif link["role"] == "truss_top":
			top_chords += 1
		elif link["role"] == "truss_bottom":
			bottom_chords += 1
		_check((link["from"] as Vector3).y >= -4.1 and (link["to"] as Vector3).y >= -4.1, "truss member hangs below its structural depth")
	_check(diagonals == 16, "bridge must have one diagonal per segment on each side")
	_check(top_chords == 16 and bottom_chords == 16, "bridge chords are not continuous")
	_check(batch.support_links.has({"kind":"abutment", "from":span_a, "to":start_anchor, "role":"start"}), "missing start abutment")
	_check(batch.support_links.has({"kind":"abutment", "from":span_b, "to":end_anchor, "role":"end"}), "missing end abutment")
	var mutated: Array[Dictionary] = batch.support_links.duplicate(true)
	for i in range(mutated.size() - 1, -1, -1):
		if mutated[i]["role"] == "truss_diagonal":
			mutated.remove_at(i)
			break
	_check(_diagonal_count(mutated) < 16, "diagonal-removal mutation was not detected")
	_check_walkway_brackets()
	await _check_generated_structures()
	_finish()


func _check_generated_structures() -> void:
	var builder = load("res://world/gen/CellBuilder.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	var bridge_batch = batch_script.new()
	var grid = load("res://world/gen/WorldGrid.gd")
	var bridge_a := Vector3i.ZERO
	var bridge_b := Vector3i(4, 0, 0)
	for x in range(-16, 17, 4):
		for z in range(-16, 17, 4):
			var candidate := Vector3i(x, 0, z)
			if grid.edge_kind(candidate, candidate + Vector3i(4, 0, 0)) == "bridge":
				bridge_a = candidate
				bridge_b = candidate + Vector3i(4, 0, 0)
	builder._build_horizontal_edge(bridge_batch, bridge_a, bridge_b)
	var abutments := 0
	for link: Dictionary in bridge_batch.support_links:
		if link["kind"] == "abutment":
			abutments += 1
	_check(abutments == 2, "bridge is not supported at both stations")
	var has_unterminated_vertical := false
	for mat in bridge_batch._boxes:
		for item: Array in bridge_batch._boxes[mat]:
			var xf: Transform3D = item[0]
			var size: Vector3 = item[1]
			if size.y > 20.0 and xf.origin.y + size.y * 0.5 < 0.0:
				has_unterminated_vertical = true
	_check(not has_unterminated_vertical, "hanging midspan column remains")
	var node := Node3D.new()
	root.add_child(node)
	var station_batch = batch_script.new()
	builder._build_full_platform(node, station_batch, Vector3i.ZERO, Vector3.ZERO, Vector3(8, 0, 8), false, Vector3(-8, 0, -8), 24.0)
	var station_braces := 0
	for link: Dictionary in station_batch.support_links:
		if link["role"] == "station_brace":
			station_braces += 1
	_check(station_braces >= 4, "station deck is not tied into its pylons")
	var local_batch = batch_script.new()
	builder._build_local_building_volumes(local_batch, Vector3i(1, 0, 1), Vector3i(1, 0, 1), Vector3(24.0, 0.0, 24.0), "СОРТИРОВКА")
	var console_supports := 0
	for link: Dictionary in local_batch.support_links:
		if String(link["role"]).begins_with("console"):
			console_supports += 1
	_check(console_supports >= 2, "cantilever corner has no load path")
	node.free()
	await process_frame


func _check_walkway_brackets() -> void:
	var builder = load("res://world/gen/CellBuilder.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	for dir: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		for clearance: float in [0.0, 0.65]:
			var cp := Vector3(48, 16, -24)
			var frame = batch_script.new()
			builder._build_local_structural_frame(frame, Vector3i(2, 2, -1), Vector3i(2, 2, 1), cp, "СОРТИРОВКА")
			builder._build_local_structural_frame(frame, Vector3i(2, 2, -1), Vector3i(2, 2, 1), cp + dir * 24.0, "СОРТИРОВКА")
			var walkway = batch_script.new()
			builder._build_walkway(walkway, cp, dir, clearance)
			var pairs: Dictionary = {}
			var braces := 0
			for link: Dictionary in walkway.support_links:
				if link.get("kind") != "bracket" or link.get("role") != "walkway_brace":
					continue
				braces += 1
				var a: Vector3 = link["from"]
				var b: Vector3 = link["to"]
				_check(_point_in_boxes(frame, a), "walkway bracket has a dangling frame endpoint")
				_check(_point_in_boxes(walkway, b, true), "walkway bracket misses underside beam")
				_check(absf(a.y - b.y) > 0.25 and Vector2(a.x - b.x, a.z - b.z).length() > 0.5, "walkway support is not diagonal")
				var emitted := false
				for mat in walkway._boxes:
					for item: Array in walkway._boxes[mat]:
						var xf: Transform3D = item[0]
						var size: Vector3 = item[1]
						var end_a := xf * Vector3(0, -size.y * 0.5, 0)
						var end_b := xf * Vector3(0, size.y * 0.5, 0)
						if (end_a.distance_to(a) < 0.01 and end_b.distance_to(b) < 0.01) or (end_a.distance_to(b) < 0.01 and end_b.distance_to(a) < 0.01):
							emitted = true
							var bounds := xf * AABB(-size * 0.5, size)
							_check(bounds.end.y < cp.y, "walkway bracket obstructs walking surface")
				_check(emitted, "walkway bracket metadata has no matching emitted diagonal")
				var perp := Vector3.BACK if dir.x != 0.0 else Vector3.RIGHT
				pairs[Vector2i(int((a - cp).dot(dir) > 12.0), int((a - cp).dot(perp) > 0.0))] = true
			_check(braces == 4 and pairs.size() == 4, "walkway needs paired diagonal brackets at both ends (%s, %.2f)" % [dir, clearance])


func _point_in_boxes(batch, point: Vector3, underside_only: bool = false) -> bool:
	for mat in batch._boxes:
		for item: Array in batch._boxes[mat]:
			var xf: Transform3D = item[0]
			var size: Vector3 = item[1]
			if not xf.basis.is_equal_approx(Basis.IDENTITY):
				continue
			if underside_only and not is_equal_approx(size.y, 0.85):
				continue
			if AABB(-size * 0.5, size).grow(0.001).has_point(xf.affine_inverse() * point):
				return true
	return false


func _diagonal_count(links: Array[Dictionary]) -> int:
	var count := 0
	for link in links:
		if link["role"] == "truss_diagonal":
			count += 1
	return count


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails.append(message)


func _finish() -> void:
	if _fails.is_empty():
		print("STRUCTURAL SUPPORTS PASS")
		quit(0)
	else:
		print("STRUCTURAL SUPPORTS FAIL (%d): %s" % [_fails.size(), "; ".join(_fails)])
		quit(1)
