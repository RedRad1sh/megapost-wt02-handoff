extends SceneTree
## Какие боксы/меши содержат точку чуть выше чёрной нижней грани в 04_look_up.

const PTS := [Vector3(38.6, 512.0, -11.15), Vector3(44.3, 512.0, -10.1), Vector3(38.5, 514.0, -9.2)]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var ws = game.get_node("WorldStreamer")
	var t0 := Time.get_ticks_msec()
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	for i in 30:
		await process_frame
	_walk(game)
	quit(0)


func _walk(n: Node) -> void:
	if n is MultiMeshInstance3D:
		var mmi := n as MultiMeshInstance3D
		var mm := mmi.multimesh
		for i in mm.instance_count:
			var t := mmi.global_transform * mm.get_instance_transform(i)
			var inv := t.affine_inverse()
			for p in PTS:
				var l: Vector3 = inv * p
				if absf(l.x) <= 0.5 and absf(l.y) <= 0.5 and absf(l.z) <= 0.5:
					var mat = mmi.material_override if mmi.material_override else mm.mesh.surface_get_material(0)
					print("IN %s#%d mesh=%s col=%s custom=%s vis=%s mat=%s scale=%s" % [mmi.get_path(), i, mm.mesh.get_class(), mm.get_instance_color(i) if mm.use_colors else "-", mm.get_instance_custom_data(i) if mm.use_custom_data else "-", mmi.is_visible_in_tree(), (mat.shader.resource_path if mat is ShaderMaterial else str(mat)), t.basis.get_scale().snapped(Vector3.ONE * 0.1)])
	elif n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var box: AABB = mi.global_transform * mi.get_aabb()
		for p in PTS:
			if box.has_point(p):
				print("MESH %s size=%s vis=%s" % [mi.get_path(), box.size, mi.is_visible_in_tree()])
	for c in n.get_children():
		_walk(c)
