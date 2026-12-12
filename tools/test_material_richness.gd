extends SceneTree

const Grid := preload("res://world/gen/WorldGrid.gd")
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _area(node: Node3D, zone: AABB, facing: Vector3, role: String) -> float:
	var area := 0.0
	for child: Node in node.get_children():
		if not child is MeshInstance3D or not child.mesh is ArrayMesh:
			continue
		var albedo: Texture2D = null
		var normal: Texture2D = null
		var mo = (child as MeshInstance3D).material_override
		if mo is StandardMaterial3D:
			var sm := mo as StandardMaterial3D
			if not sm.normal_enabled:
				continue
			albedo = sm.albedo_texture
			normal = sm.normal_texture
		elif mo is ShaderMaterial:
			albedo = (mo as ShaderMaterial).get_shader_parameter("base_tex")
			normal = (mo as ShaderMaterial).get_shader_parameter("normal_tex")
		else:
			continue
		if albedo == null or normal == null:
			continue
		if albedo.resource_path != "res://assets/materials/%s/albedo.jpg" % role:
			continue
		for surface in child.mesh.get_surface_count():
			var arrays: Array = child.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for i in range(0, vertices.size(), 3):
				if (child.global_basis * normals[i]).dot(facing) < 0.95:
					continue
				var a: Vector3 = child.to_global(vertices[i])
				var b: Vector3 = child.to_global(vertices[i + 1])
				var c: Vector3 = child.to_global(vertices[i + 2])
				if zone.has_point((a + b + c) / 3.0):
					area += (b - a).cross(c - a).length() * 0.5
	return area


func _field(label: String, node: Node3D, zone: AABB, facing: Vector3, role: String, minimum: float) -> void:
	var area := _area(node, zone, facing, role)
	print("MATERIAL RICHNESS %s %s=%.2f m2" % [label, role, area])
	if area < minimum:
		failures.append("%s: only %.2f m2 of %s on exterior face (expected at least %.1f)" % [label, area, role, minimum])


func _visible_glazing(node: Node3D) -> void:
	var mats = load("res://world/WorldMaterials.gd")
	var area := 0.0
	for child: Node in node.get_children():
		if not child is MeshInstance3D or not child.mesh is ArrayMesh:
			continue
		if child.material_override != mats.window_glass() and child.material_override != mats.window_glass_warm():
			continue
		var arrays: Array = child.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in range(0, vertices.size(), 3):
			if normals[i].dot(Vector3.RIGHT) < 0.95:
				continue
			var center := (vertices[i] + vertices[i + 1] + vertices[i + 2]) / 3.0
			if center.x > 45.51 and center.x < 46.1 and center.y > 20.6 and center.y < 23.0 and center.z > 26.7 and center.z < 32.4:
				area += (vertices[i + 1] - vertices[i]).cross(vertices[i + 2] - vertices[i]).length() * 0.5
	print("MATERIAL RICHNESS exposed upper glazing=%.2f m2" % area)
	if area < 2.0:
		failures.append("upper glazing is buried inside the solid facade: %.2f m2 exposed" % area)


func _run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var streamer = load("res://world/WorldStreamer.gd").new()
	streamer._cells_root = Node3D.new()
	streamer._macros_root = Node3D.new()
	streamer.player = Node3D.new()
	host.add_child(streamer._cells_root)
	host.add_child(streamer._macros_root)
	host.add_child(streamer.player)
	var upper := Vector3i(2, 2, 1)
	var street := Vector3i(2, 0, 1)
	streamer.player.position = Grid.node_pos(upper)
	streamer._ensure_cell(upper)
	streamer._ensure_cell(street)
	streamer._ensure_macro(Vector3i.ZERO)
	var upper_root: Node3D = streamer.built_cells[upper]["node"]
	var street_root: Node3D = streamer.built_cells[street]["node"]
	var tower: Node3D = streamer.built_macros[Vector3i.ZERO]
	_field("upper wall", upper_root, AABB(Vector3(45.48, 16, 26.7), Vector3(0.35, 7.95, 5.7)), Vector3.RIGHT, "concrete_seamless", 24.0)
	_field("upper spandrel", upper_root, AABB(Vector3(45.53, 19.25, 26.7), Vector3(0.26, 1.4, 5.7)), Vector3.RIGHT, "corrugated_grey", 3.0)
	_field("residential end wall", street_root, AABB(Vector3(55.86, 0, 16.2), Vector3(0.25, 3.25, 4.7)), Vector3.RIGHT, "concrete_seamless", 6.0)
	_field("tower wall", tower, AABB(Vector3(41, 0, 54.98), Vector3(14, 41, 0.24)), Vector3.BACK, "concrete_seamless", 100.0)
	_field("tower service floors", tower, AABB(Vector3(41, 0, 55.03), Vector3(14, 41, 0.22)), Vector3.BACK, "corrugated_grey", 55.0)
	_field("tower soffit", tower, AABB(Vector3(36.5, 10.80, 36.5), Vector3(23, 0.21, 23)), Vector3.DOWN, "corrugated_grey", 160.0)
	_visible_glazing(upper_root)
	if not tower.find_children("*", "CollisionObject3D", true, false).is_empty():
		failures.append("tower cladding introduced collision")
	streamer.free()
	host.free()
	print("MATERIAL RICHNESS PASS" if failures.is_empty() else "MATERIAL RICHNESS FAIL: " + "; ".join(failures))
	quit(0 if failures.is_empty() else 1)
