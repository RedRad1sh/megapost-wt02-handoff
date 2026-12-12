extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var builder = load("res://world/gen/CellBuilder.gd")
	var batch_class = load("res://core/WorldBatch.gd")
	var grid = load("res://world/gen/WorldGrid.gd")
	var seen := {}
	var errors: Array[String] = []
	for x in 12:
		var cell := Vector3i(x * 4, 0, 0)
		var variant: int = grid.hash3(cell, 19) % 2
		if seen.has(variant):
			continue
		seen[variant] = true
		var node := Node3D.new()
		root.add_child(node)
		var batch = batch_class.new()
		builder._build_full_platform(node, batch, cell, Vector3.ZERO, Vector3(8, 0, 8), false, Vector3(-8, 0, -8), 24.0)
		var arches := 0
		var expected_arches := 0 if cell == Vector3i.ZERO else 2
		for group in batch._instances.values():
			if group.path == builder.MODEL_HUB_RING:
				errors.append("whole hub building used as suspended ceiling")
			if group.path != builder.MODEL_RIB:
				continue
			var mesh: Mesh = MegaMeshLib.entry(group.path).mesh
			for xf: Transform3D in group.xforms:
				arches += 1
				var box: AABB = xf * mesh.get_aabb()
				if absf(box.position.y) > 0.01 or absf(box.end.y - 15.2) > 0.01 or box.position.x < -10.51 or box.end.x > 10.51:
					errors.append("roof does not connect floor to upper slab inside station width: " + str(box))
		if arches != expected_arches:
			errors.append("station roof rib count %d, expected %d" % [arches, expected_arches])
		node.free()
	print("STATION ROOF PASS" if errors.is_empty() else "STATION ROOF FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
