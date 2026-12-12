extends SceneTree
## Профилирование реальных кадров: отдельно инициализация, дальний слой и стриминг.

func _initialize() -> void:
	run.call_deferred()

func measure(label: String, ticks: int) -> void:
	print("PERF %s %.1f ms" % [label, float(Time.get_ticks_usec() - ticks) / 1000.0])

func run() -> void:
	var t := Time.get_ticks_usec()
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	measure("scene_ready", t)
	for i in 20:
		t = Time.get_ticks_usec()
		await process_frame
		var ms := float(Time.get_ticks_usec() - t) / 1000.0
		if ms > 50:
			print("PERF FRAME %d %.1f ms" % [i, ms])
	var streamer := game.get_node("WorldStreamer")
	var unique := streamer.get_node_or_null("UniqueMegastructures")
	if unique:
		for child in unique.get_children():
			var count := 0
			for node in child.find_children("MergedBoxes", "MeshInstance3D", true, false):
				var mesh: Mesh = node.mesh
				if mesh:
					count += mesh.get_surface_count()
					print("PERF ", child.name, " mesh vertices ", mesh.get_faces().size() / 3 if mesh is ArrayMesh else -1)
			print("PERF ", child.name, " surfaces ", count)
	print("PERF DONE")
	quit()
