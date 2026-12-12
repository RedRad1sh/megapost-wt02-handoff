extends SceneTree

func _initialize() -> void:
	var builder = load("res://world/gen/ResidentialInterior.gd")
	var host := Node3D.new()
	root.add_child(host)
	var room := {"left": -3.8, "right": 2.65, "height": 3.25, "seed": 0}
	var errors: Array[String] = []
	for item in builder.plan(room):
		if item.kind != "kitchenette":
			continue
		builder.build_item(host, item, room)
		var part := host.get_child(host.get_child_count() - 1)
		var mesh: Mesh = part.get_node("Merged_enamel").mesh
		var arrays: Array = mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var lowest := INF
		for index in indices:
			lowest = minf(lowest, vertices[index].y)
		if indices.is_empty():
			for vertex in vertices:
				lowest = minf(lowest, vertex.y)
		if lowest > 0.72:
			errors.append("rendered triangles omit basin boxes")
	host.free()
	print("RESIDENTIAL SURFACES PASS" if errors.is_empty() else "RESIDENTIAL SURFACES FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
