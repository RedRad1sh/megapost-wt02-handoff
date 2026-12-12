extends SceneTree

const Grid := preload("res://world/gen/WorldGrid.gd")

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for low in [true, false]:
		var streamer = load("res://world/WorldStreamer.gd").new()
		root.add_child(streamer)
		streamer.low_graphics = low
		var node := Node3D.new()
		root.add_child(node)
		var macro := Vector3i(1, 0, 1)
		var first_cell := macro * Grid.MACRO_SIZE
		var origin := Vector3(first_cell) * Grid.CELL_SIZE
		var started: int = Time.get_ticks_usec()
		streamer._build_solid_macro_shell(node, macro, origin.x, origin.y, origin.z, Vector3(Grid.MACRO_SIZE) * Grid.CELL_SIZE)
		var elapsed: float = float(Time.get_ticks_usec() - started) / 1000.0
		var vertices := 0
		for mesh_node in node.find_children("MergedBoxes", "MeshInstance3D", true, false):
			var arrays: Array = (mesh_node.mesh as Mesh).surface_get_arrays(0)
			vertices += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		print("MACRO PROFILE low=%s ms=%.1f vertices=%d signature=%d" % [low, elapsed, vertices, int(node.get_meta("signature", -1))])
		streamer.free()
		node.free()
		await process_frame
	quit(0)
