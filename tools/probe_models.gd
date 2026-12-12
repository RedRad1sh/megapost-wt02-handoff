extends SceneTree
## Печатает габарит (после трансформации узла), число треугольников и поверхностей у GLB.
## Запуск: --headless --script res://tools/probe_models.gd -- --dir=res://assets/models/raw_ingested

func _initialize() -> void:
	var dir := "res://assets/models/raw_ingested"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.substr(6)
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".glb"):
			continue
		var path := dir.path_join(f)
		var t0 := Time.get_ticks_msec()
		var inst := (load(path) as PackedScene).instantiate()
		var mi_count := inst.find_children("*", "MeshInstance3D", true, false).size()
		inst.free()
		if mi_count != 1:
			print("PROBE %s MESH_INSTANCES=%d" % [f, mi_count])
		var e := MegaMeshLib.entry(path)
		if not e.get("ok", false):
			print("PROBE %s FAIL" % f)
			continue
		var mesh: Mesh = e["mesh"]
		var tris := 0
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var idx = arr[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
		var aabb: AABB = e["aabb"]
		print("PROBE %s size=(%.2f,%.2f,%.2f) pos=(%.2f,%.2f,%.2f) tris=%d surf=%d proxy=%d ghost=%d ms=%d" % [f, aabb.size.x, aabb.size.y, aabb.size.z, aabb.position.x, aabb.position.y, aabb.position.z, tris, mesh.get_surface_count(), _tris(e["proxy"]), _tris(e["ghost"]), Time.get_ticks_msec() - t0])
	quit()

func _tris(m: Mesh) -> int:
	var idx = m.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	return idx.size() / 3 if idx != null else 0
