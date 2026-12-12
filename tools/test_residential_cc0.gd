extends SceneTree

func _initialize() -> void:
	var builder = load("res://world/gen/ResidentialInterior.gd")
	var errors: Array[String] = []
	var host := Node3D.new()
	root.add_child(host)
	var room := {"left": -3.8, "right": 2.65, "height": 3.25, "seed": 1}
	for item in builder.plan(room):
		if item.kind not in ["bed", "armchair"]:
			continue
		builder.build_item(host, item, room)
	var chair := host.find_children("CC0_armchair*", "Node3D", true, false)
	var pillows := host.find_children("CC0_pillow*", "Node3D", true, false)
	var mattresses := host.find_children("CC0_mattress*", "Node3D", true, false)
	if mattresses.is_empty():
		errors.append("bed still uses a plain box instead of shaped mattress")
	if chair.is_empty():
		errors.append("armchair still uses procedural placeholder instead of licensed mesh")
	if pillows.is_empty():
		errors.append("bed pillow still uses procedural placeholder instead of sewn model")
	for prop in chair + pillows + mattresses:
		var triangles := 0
		for mesh_node in prop.find_children("*", "MeshInstance3D", true, false):
			for surface in mesh_node.mesh.get_surface_count():
				var arrays: Array = mesh_node.mesh.surface_get_arrays(surface)
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				triangles += indices.size() / 3 if not indices.is_empty() else arrays[Mesh.ARRAY_VERTEX].size() / 3
		if triangles < 500:
			errors.append("imported prop lost shaped upholstery")
		if not prop.basis.get_scale().is_equal_approx(Vector3.ONE * prop.basis.get_scale().x):
			errors.append("imported furniture was stretched non-uniformly")
	host.free()
	print("RESIDENTIAL CC0 PASS" if errors.is_empty() else "RESIDENTIAL CC0 FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
