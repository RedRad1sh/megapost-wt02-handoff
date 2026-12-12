extends SceneTree

func _initialize() -> void:
	_run.call_deferred()


func _build() -> Dictionary:
	var batch = load("res://core/WorldBatch.gd").new()
	var host := Node3D.new()
	root.add_child(host)
	var material := StandardMaterial3D.new()
	batch.box(Vector3.ZERO, Vector3.ONE, material, false)
	var stats: Dictionary = batch.commit(host)
	var mesh := host.get_node("MergedBoxes").mesh as Mesh
	var arrays: Array = mesh.surface_get_arrays(0)
	return {"stats": stats, "vertices": (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), "normals": arrays[Mesh.ARRAY_NORMAL].size() if arrays[Mesh.ARRAY_NORMAL] != null else 0, "tangents": arrays[Mesh.ARRAY_TANGENT].size() if arrays[Mesh.ARRAY_TANGENT] != null else 0}


func _run() -> void:
	var low: Dictionary = _build()
	var geometry_kept: bool = int(low["stats"]["boxes"]) == 1 and int(low["vertices"]) > 0
	print("LOW BATCH MESH PASS" if geometry_kept else "LOW BATCH MESH FAIL low=%s" % low)
	quit(0 if geometry_kept else 1)
