extends SceneTree

const Canyon := preload("res://world/districts/maintenance_canyon/PostalCanyon.gd")
const SEED := 418273

var _failures := 0


class Walker extends CharacterBody3D:
	var goals: Array[Vector3] = []
	var last_goal := Vector3.ZERO
	var min_y := INF

	func _ready() -> void:
		var capsule := CapsuleShape3D.new()
		capsule.height = 1.78
		capsule.radius = 0.37
		var body := CollisionShape3D.new()
		body.shape = capsule
		body.position.y = 0.89
		add_child(body)
		floor_snap_length = 0.45
		floor_constant_speed = true
		collision_layer = 2
		collision_mask = 1

	func _physics_process(delta: float) -> void:
		var motion := Vector3.ZERO
		if not goals.is_empty():
			var offset := goals[0] - global_position
			offset.y = 0.0
			if offset.length() < .085:
				goals.pop_front()
			else:
				motion = offset.limit_length(5.4 * delta) / delta
		velocity = Vector3(motion.x, velocity.y - 20.0 * delta, motion.z)
		move_and_slide()
		min_y = minf(min_y, global_position.y)


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL ", message)


func run() -> void:
	var seed_value := SEED
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			seed_value = int(argument.trim_prefix("--seed="))
	for i in range(-128, 128):
		var a := Canyon.plan(seed_value, i)
		var b := Canyon.plan(seed_value, i)
		check(a == b, "seed reproducibility %d" % i)
		check(a.walls.size() == 16 and a.bridges.size() == Canyon.LEVELS.size(), "banks and links")
		check(a.stairs.size() == 4 if posmod(i, 2) == 0 else a.stairs.is_empty(), "stair cadence")
		for wall in a.walls:
			check(wall.face > Canyon.LANE + Canyon.WALK_W * 0.5 and wall.face + 19.2 < 36.0, "gallery clearance")
		for link in a.bridges:
			var min_z := 19.0 if not a.stairs.is_empty() else 4.0
			check(link.z - link.width * 0.5 > min_z and link.z + link.width * 0.5 < Canyon.LENGTH - min_z,
				"separated crossing")
	check(Canyon.plan(seed_value, 0) != Canyon.plan(seed_value + 1, 0), "seed changes form")

	var stage := Node3D.new()
	root.add_child(stage)
	stage.position = Vector3(-9.4, 5.3, 27.5)
	var transform := Transform3D(Basis(Vector3.UP, 0.61), Vector3(19, 7, -23))
	var sections := {}
	for i in range(-1, 2):
		sections[i] = Canyon.build_section(stage, seed_value, i, transform)
		var volume := Transform3D(Basis.IDENTITY, Vector3(0, 0, -i * Canyon.LENGTH)) * Canyon.bounds(i)
		for child in sections[i].node.get_children():
			if child is MultiMeshInstance3D:
				check(volume.encloses(child.multimesh.custom_aabb), "section bounds enclose the geometry")
	for level in Canyon.LEVELS.size():
		for bank in ["L", "R"]:
			var key := "%s_%d" % [bank, level]
			for i in range(-1, 1):
				var first: Marker3D = sections[i].sockets["Far_" + key]
				var next: Marker3D = sections[i + 1].sockets["Near_" + key]
				check(first.global_position.distance_to(next.global_position) < 0.00011, "transformed seam " + key)
				check(first.global_basis.z.dot(next.global_basis.z) < -0.999, "opposing sockets " + key)
	var center: Dictionary = sections[0]
	var twin := Canyon.build_section(stage, seed_value, 0, Transform3D(Basis.IDENTITY, Vector3(800, 0, 0)), false)
	check(center.node.get_node("ConcreteAndSteel").multimesh.buffer == twin.node.get_node("ConcreteAndSteel").multimesh.buffer,
		"repeatable mesh instances")
	check(twin.node.get_node_or_null("DistrictCollision") == null, "visual-only option")
	check(center.node.get_node_or_null("DistrictCollision") != null, "physical option")
	twin.node.free()

	var routes := {}
	for index in range(-1, 2):
		var section: Dictionary = sections[index]
		for link: Dictionary in section.plan.bridges:
			var y: float = Canyon.LEVELS[link.tier]
			var z: float = link.z
			var poses: Array[Vector3] = [Vector3(-Canyon.LANE, y, z - 3.8), Vector3(-Canyon.LANE, y, z),
				Vector3(Canyon.LANE, y, z), Vector3(Canyon.LANE, y, z + 5.0)]
			routes["bridge_%d_%d" % [index, link.tier]] = make_walker(stage, section.node, poses)
	for stair: Dictionary in center.plan.stairs:
		var a: Vector3 = stair.a
		var b: Vector3 = stair.b
		var side: float = stair.side
		var poses: Array[Vector3] = [Vector3(side * Canyon.LANE, a.y, a.z - 1.9), Vector3(side * Canyon.LANE, a.y, a.z),
			a, b, Vector3(side * Canyon.LANE, b.y, b.z), Vector3(side * Canyon.LANE, b.y, b.z + 1.95)]
		routes["stair_up_%d" % stair.low] = make_walker(stage, center.node, poses)
		poses.reverse()
		routes["stair_down_%d" % stair.low] = make_walker(stage, center.node, poses)
	for i in Canyon.LEVELS.size():
		for side in Canyon.SIDES:
			var y: float = Canyon.LEVELS[i]
			var x: float = Canyon.LANE * side
			var poses: Array[Vector3] = [Vector3(x, y, -4.7), Vector3(x, y, 3.9)]
			routes["seam_%d_%s" % [i, side]] = make_walker(stage, center.node, poses)
	for frame in 1170:
		await physics_frame
	for name: String in routes:
		var walker: Walker = routes[name]
		check(walker.goals.is_empty() and walker.is_on_floor() and walker.global_position.distance_to(walker.last_goal) < .23,
			"%s at %s target %s remaining %s" % [name, center.node.to_local(walker.global_position),
				center.node.to_local(walker.last_goal), walker.goals.size()])
	print("CANYON: 256 plans, ", routes.size(), " walks, section stats ", center.stats, ", failures ", _failures)
	quit(0 if _failures == 0 else 1)


func make_walker(stage: Node3D, section: Node3D, path: Array[Vector3]) -> Walker:
	var walker := Walker.new()
	stage.add_child(walker)
	walker.global_position = section.to_global(path[0] + Vector3.UP * .035)
	for i in range(1, path.size()):
		walker.goals.append(section.to_global(path[i]))
	walker.last_goal = walker.goals.back()
	return walker
