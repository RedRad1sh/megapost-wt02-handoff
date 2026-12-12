extends SceneTree
func _initialize() -> void:
	var cat: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/megapost/interior_pack_01/catalog.json"))
	for a in cat:
		var t0 := Time.get_ticks_usec()
		var sc := load(a.glb) as PackedScene
		var n := sc.instantiate()
		var mis := n.find_children("*", "MeshInstance3D", true, false)
		var ab := AABB()
		var mats := 0
		var ov := 0
		for mi: MeshInstance3D in mis:
			var xf := (mi as Node3D).global_transform if mi.is_inside_tree() else _xf(mi, n)
			ab = ab.merge(xf * mi.mesh.get_aabb()) if ab.size != Vector3.ZERO else xf * mi.mesh.get_aabb()
			mats += mi.mesh.get_surface_count()
			for i in mi.mesh.get_surface_count():
				ov += int(mi.get_surface_override_material(i) != null)
		print("GLB %s mis=%d surf=%d ov=%d ms=%.0f aabb=%s" % [a.id, mis.size(), mats, ov, (Time.get_ticks_usec() - t0) / 1000.0, ab])
		n.free()
	quit(0)
func _xf(node: Node, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while node != root and node != null:
		if node is Node3D:
			xf = (node as Node3D).transform * xf
		node = node.get_parent()
	return xf
