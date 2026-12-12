extends SceneTree

var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var lod = load("res://world/gen/UniqueHorizonLOD.gd")
	var job = lod.HorizonJob.new(host)
	var finished := false
	for i in 1800:
		if job.step(Time.get_ticks_usec() + 5000):
			finished = true
			break
		await process_frame
	check(finished, "incremental runtime horizon did not finish")
	check(host.get_node_or_null("PostalDistricts") != null, "runtime horizon missing PostalDistricts skyline stream")
	_check_unique(host, "HiveAbyssUnique", Vector3(-1650.0, -95.0, -2350.0))
	_check_unique(host, "CleftGateUnique", Vector3(2050.0, -100.0, -1850.0))
	print("UNIQUE HORIZON FAIL: " + "; ".join(errors) if not errors.is_empty() else "UNIQUE HORIZON PASS")
	quit(1 if not errors.is_empty() else 0)

func _check_unique(host: Node3D, node_name: String, expected_position: Vector3) -> void:
	var node := host.get_node_or_null(node_name) as Node3D
	check(node != null, node_name + " root missing")
	if node == null:
		return
	check(node.global_position.is_equal_approx(expected_position), node_name + " moved from world coordinate")
	check(node.find_children("*", "WorldEnvironment", true, false).is_empty(), node_name + " includes preview environment")
	check(node.find_children("*", "DirectionalLight3D", true, false).is_empty(), node_name + " includes preview lighting")
	var multi_mesh_nodes := node.find_children("*", "MultiMeshInstance3D", true, false)
	check(multi_mesh_nodes.size() >= 1, node_name + " has no skyline MultiMesh sectors")
	var total_instances := 0
	for mm_node in multi_mesh_nodes:
		var mmi := mm_node as MultiMeshInstance3D
		if mmi.multimesh != null:
			total_instances += mmi.multimesh.instance_count
	check(total_instances >= 30, node_name + " has too few structural blocks: %d" % total_instances)

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
