extends SceneTree

const Lib = preload("res://core/MegaMeshLib.gd")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for island in 2:
		for y in 16:
			for x in 16:
				for corner in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
					var uv := Vector2(x + corner.x, y + corner.y) / 16.0
					st.set_normal(Vector3.BACK)
					st.set_uv(Vector2(uv.x * 0.4 + island * 0.6, uv.y))
					st.add_vertex(Vector3(uv.x + island, uv.y, 0))
	st.index()
	st.generate_tangents()
	var source := st.commit()
	var mat := StandardMaterial3D.new()
	var path := "user://uv_seam_fixture_%d.res" % Time.get_ticks_usec()
	ResourceSaver.save(source, path)
	var proxy: Mesh = Lib._proxy(path, source, mat, 40, "test")
	var arrays: Array = proxy.surface_get_arrays(0)
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var crossed := 0
	for i in range(0, idx.size(), 3):
		var lo := minf(uv[idx[i]].x, minf(uv[idx[i + 1]].x, uv[idx[i + 2]].x))
		var hi := maxf(uv[idx[i]].x, maxf(uv[idx[i + 1]].x, uv[idx[i + 2]].x))
		if lo < 0.41 and hi > 0.59:
			crossed += 1
	check(crossed == 0, "LOD bridges %d disconnected texture islands" % crossed)
	check(idx.size() > 0 and idx.size() < source.surface_get_array_index_len(0), "LOD must actually reduce triangles")
	check(arrays[Mesh.ARRAY_TANGENT] != null, "LOD dropped normal-map tangents")
	var cached: Mesh = Lib._proxy(path, source, mat, 40, "test")
	check(cached.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] == uv, "cached LOD changes UVs")
	check(cached.surface_get_material(0) == mat, "cached LOD loses material")
	DirAccess.remove_absolute(Lib._cache_path(path, "test"))
	DirAccess.remove_absolute(path)
	print("MODEL LOD PASS" if failures.is_empty() else "MODEL LOD FAIL: " + "; ".join(failures))
	quit(0 if failures.is_empty() else 1)

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
