extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	load("res://core/WorldBatch.gd")._append_box(surface, Transform3D.IDENTITY, Vector3.ONE)
	var arrays: Array = surface.commit_to_arrays()
	print("RAW normal=%d tangent=%d vertices=%d" % [arrays[Mesh.ARRAY_NORMAL].size(), arrays[Mesh.ARRAY_TANGENT].size() if arrays[Mesh.ARRAY_TANGENT] != null else 0, arrays[Mesh.ARRAY_VERTEX].size()])
	arrays[Mesh.ARRAY_NORMAL] = null
	arrays[Mesh.ARRAY_TANGENT] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var result: Array = mesh.surface_get_arrays(0)
	print("NO NORMALS normal=%d tangent=%d vertices=%d" % [result[Mesh.ARRAY_NORMAL].size() if result[Mesh.ARRAY_NORMAL] != null else 0, result[Mesh.ARRAY_TANGENT].size() if result[Mesh.ARRAY_TANGENT] != null else 0, result[Mesh.ARRAY_VERTEX].size()])
	quit(0)
