extends SceneTree

var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var scene = load("res://world/interactables/Ladder.tscn")
	for height in [8.5, 24.5]:
		var ladder: Node3D = scene.instantiate()
		ladder.height = height
		root.add_child(ladder)
		var visual_body := StaticBody3D.new()
		root.add_child(visual_body)
		var crosses_shaft := false
		for mesh_node: MeshInstance3D in ladder.find_children("*", "MeshInstance3D", true, false):
			var shape := CollisionShape3D.new()
			shape.shape = mesh_node.mesh.create_trimesh_shape()
			shape.transform = mesh_node.global_transform
			visual_body.add_child(shape)
			for vertex: Vector3 in mesh_node.mesh.get_faces():
				var point := mesh_node.global_transform * vertex
				if absf(point.x) < 0.43 and absf(point.z) < 0.43:
					crosses_shaft = true
		check(not crosses_shaft, "visible geometry crosses courier shaft at height " + str(height))
		await physics_frame
		await physics_frame
		var space := root.get_world_3d().direct_space_state
		var rungs_missing := 0
		var gaps_blocked := 0
		for i in range(1, floori((height - 0.1) / 0.3) + 1):
			var y := float(i) * 0.3
			var rung := PhysicsRayQueryParameters3D.create(Vector3(0, y, 0), Vector3(0, y, -0.8))
			if space.intersect_ray(rung).is_empty():
				rungs_missing += 1
			var gap := PhysicsRayQueryParameters3D.create(Vector3(0, y - 0.15, 0), Vector3(0, y - 0.15, -0.8))
			if not space.intersect_ray(gap).is_empty():
				gaps_blocked += 1
		check(rungs_missing == 0, "uneven or missing reachable rungs: %d at height %.1f" % [rungs_missing, height])
		check(gaps_blocked == 0, "solid geometry between rungs: %d" % gaps_blocked)
		visual_body.free()
		ladder.free()
	print("LADDER GEOMETRY PASS" if errors.is_empty() else "LADDER GEOMETRY FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
