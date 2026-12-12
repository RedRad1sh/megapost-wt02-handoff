extends SceneTree
## Regression test for visible district boundary markers.
## Run: Godot --headless --path <project> --script res://tools/test_district_boundaries.gd

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	var builder = load("res://world/gen/CellBuilder.gd")
	var biome_script = load("res://world/gen/PostalBiome.gd")
	var postal_geo = load("res://world/gen/PostalGeometry.gd")
	var sign_kit = load("res://world/WorldSign.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	if grid == null or builder == null or biome_script == null or postal_geo == null or batch_script == null:
		_fails.append("could not load district boundary dependencies")
		_finish()
		return
	var found := false
	for x in range(-12, 13, 4):
		for z in range(-12, 13, 4):
			var cell := Vector3i(x, 0, z)
			var boundary_count := 0
			for step in [Vector3i(-4, 0, 0), Vector3i(0, 0, -4)]:
				if grid.district(cell) != grid.district(cell + step):
					boundary_count += 1
			if boundary_count == 0:
				continue
			found = true
			var node := Node3D.new()
			root.add_child(node)
			var batch = batch_script.new()
			var ladders: Array = []
			var elevators: Array = []
			builder._build_backbone(node, batch, cell, ladders, elevators)
			var portals := node.find_children("DistrictPortal*", "Node3D", true, false)
			_check(portals.size() >= boundary_count, "boundary %s must have one owner per transition" % cell)
			for portal: Node3D in portals:
				_check(portal.position.distance_to(grid.node_pos(cell)) < 0.01, "district portal is not on macroblock boundary at %s: %s" % [cell, portal.position])
			var signs := node.find_children("DistrictAddress*", "Node3D", true, false)
			_check(signs.size() >= boundary_count, "boundary %s has no readable address for every transition" % cell)
			var marker_boxes_total := 0
			var threshold_found := false
			for portal: Node3D in portals:
				var destination := String(portal.get_meta("destination_district", ""))
				var source := String(portal.get_meta("source_district", ""))
				var portal_dir: Vector3 = portal.get_meta("boundary_direction", Vector3.ZERO)
				var step_cell := cell + Vector3i(roundi(portal_dir.x) * 4, 0, roundi(portal_dir.z) * 4)
				var src_biome: int = biome_script.at_cell(cell, source)
				var dst_biome: int = biome_script.at_cell(step_cell, destination)
				var src_label: String = sign_kit.district_label(biome_script.NAMES[src_biome])
				var dst_label: String = sign_kit.district_label(biome_script.NAMES[dst_biome])
				var sign_found := false
				var portal_signs := portal.find_children("DistrictAddress*", "Node3D", true, false)
				var cross := Vector3(-portal_dir.z, 0.0, portal_dir.x)
				for sign: Node3D in portal_signs:
					var text_mesh := (sign as MeshInstance3D).mesh as TextMesh if sign is MeshInstance3D else null
					if text_mesh != null and String(text_mesh.text).contains(dst_label):
						var sign_text := String(text_mesh.text)
						var lines := sign_text.split("\n")
						_check(lines.size() >= 3 and lines[0].contains(src_label) and lines[1].contains(dst_label), "district sign does not separate source and destination labels at %s" % cell)
						_check(absf(sign.position.dot(cross)) > 1.0, "district sign remains on portal centerline at %s" % cell)
						sign_found = true
				_check(sign_found, "district boundary has no sign naming destination %s" % dst_label)
				var marker_mat: Material = postal_geo.finish(postal_geo.BIOME_SIGNAL_BASE + dst_biome)
				var marker_boxes: Array = batch._boxes.get(marker_mat, []) as Array
				marker_boxes_total += marker_boxes.size()
				for marker_box: Array in marker_boxes:
					var marker_size: Vector3 = marker_box[1]
					if marker_size.y <= 0.12 and maxf(marker_size.x, marker_size.z) >= 6.0:
						threshold_found = true
			_check(marker_boxes_total >= boundary_count * 2, "boundary %s has %d district transitions but only %d marker boxes" % [cell, boundary_count, marker_boxes_total])
			_check(threshold_found, "district boundary has no visible threshold strip at %s" % cell)
			node.queue_free()
			break
		if found:
			break
	_check(found, "no district boundary found in coverage window")
	_finish()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails.append(message)


func _finish() -> void:
	if _fails.is_empty():
		print("DISTRICT BOUNDARIES PASS")
		quit(0)
	else:
		print("DISTRICT BOUNDARIES FAIL (%d) " % _fails.size(), "; ".join(_fails))
		quit(1)
