extends SceneTree
## Контактный лист GLB с 4 сторон (+X, -X, +Z, -Z) и сверху-сбоку.
## Запуск (нужно окно, headless не рендерит):
##   --script res://tools/model_sheet.gd -- --out=<dir> --dir=res://assets/models/raw_ingested
##   или --models=res://a.glb,res://b.glb
## Печатает SHEET <файл> aabb=... tris=... для каждой модели.

func _initialize() -> void:
	var out_dir := "user://sheet"
	var models: Array[String] = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--dir="):
			var d := a.substr(6)
			for f in DirAccess.get_files_at(d):
				if f.ends_with(".glb"):
					models.append(d.path_join(f))
		elif a.begins_with("--models="):
			for m in a.substr(9).split(","):
				models.append(m)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.55, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.65, 0.65, 0.65)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.far = 4000.0
	cam.near = 0.01
	root.add_child(cam)
	cam.current = true
	await process_frame
	for path in models:
		var inst := (load(path) as PackedScene).instantiate() as Node3D
		root.add_child(inst)
		await process_frame
		var box := AABB()
		var first := true
		var tris := 0
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var b: AABB = m.global_transform * m.mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
			for s in m.mesh.get_surface_count():
				var idx = m.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
				tris += (idx as PackedInt32Array).size() / 3 if idx != null else 0
		print("SHEET %s aabb_pos=%s size=%s tris=%d" % [path.get_file(), box.position.snapped(Vector3.ONE * 0.01), box.size.snapped(Vector3.ONE * 0.01), tris])
		var c := box.get_center()
		var r := box.size.length() * 1.1
		var dirs := {"px": Vector3(1, 0.3, 0), "nx": Vector3(-1, 0.3, 0), "pz": Vector3(0, 0.3, 1), "nz": Vector3(0, 0.3, -1)}
		for k in dirs:
			cam.look_at_from_position(c + (dirs[k] as Vector3).normalized() * r, c)
			for _i in range(3):
				await process_frame
			root.get_texture().get_image().save_png(out_dir.path_join("%s__%s.png" % [path.get_file().get_basename(), k]))
		inst.free()
	quit()
