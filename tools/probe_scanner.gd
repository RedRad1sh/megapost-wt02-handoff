extends SceneTree
## Диагностика сканера: полигоны, материалы, текстуры, габариты, ориентация.
## Godot --headless --path . --script res://tools/probe_scanner.gd

const SCENE := "res://assets/models/scanner/service/scanner_service.gltf"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var n: Node = (load(SCENE) as PackedScene).instantiate()
	root.add_child(n)
	await process_frame

	var stack: Array = [n]
	var total_tris := 0
	var meshes := 0
	while not stack.is_empty():
		var x = stack.pop_back()
		if x is MeshInstance3D:
			meshes += 1
			var mi := x as MeshInstance3D
			var m: Mesh = mi.mesh
			var tris := 0
			var surfs := 0
			if m != null:
				surfs = m.get_surface_count()
				for s in surfs:
					var arr: Array = m.surface_get_arrays(s)
					var idx = arr[Mesh.ARRAY_INDEX]
					if idx != null:
						tris += (idx as PackedInt32Array).size() / 3
					else:
						var verts = arr[Mesh.ARRAY_VERTEX]
						if verts != null:
							tris += (verts as PackedVector3Array).size() / 3
			total_tris += tris
			print("MESH '%s' surfs=%d tris=%d aabb=%s" % [mi.name, surfs, tris, mi.get_aabb()])
			# материалы
			for s in surfs:
				var mat: Material = mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var sm := mat as StandardMaterial3D
					print("   surf%d mat='%s' albedo_tex=%s normal_tex=%s rough=%s" % [
						s, sm.resource_name, sm.albedo_texture != null,
						sm.normal_enabled and sm.normal_texture != null,
						sm.roughness_texture != null])
					if sm.albedo_texture != null:
						print("      albedo path=%s size=%s" % [sm.albedo_texture.resource_path, sm.albedo_texture.get_size()])
				elif mat != null:
					print("   surf%d mat class=%s" % [s, mat.get_class()])
				else:
					print("   surf%d mat=null" % s)
			# UV2?
			if m != null and m.get_surface_count() > 0:
				var a0: Array = m.surface_get_arrays(0)
				print("   UV0=%s NORMAL=%s TANGENT=%s" % [
					a0[Mesh.ARRAY_TEX_UV] != null,
					a0[Mesh.ARRAY_NORMAL] != null,
					a0[Mesh.ARRAY_TANGENT] != null])
		if x is AnimationPlayer:
			print("ANIM player clips=", (x as AnimationPlayer).get_animation_list())
		if x is Skeleton3D:
			print("SKEL bones=", (x as Skeleton3D).get_bone_count())
		for c in x.get_children():
			stack.append(c)
	print("ИТОГО: мешей=%d треугольников=%d" % [meshes, total_tris])
	quit(0)
