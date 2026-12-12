extends SceneTree
## Observation platforms: stable metadata, real floor collision and safe capsule landing.
## Run: Godot --headless --path <project> --script res://tools/test_observation_points.gd

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var builder = load("res://world/gen/CellBuilder.gd")
	if not builder.has_method("observation_point_spec"):
		_check(false, "no stable observation-point contract")
		_finish()
		return
	var selected: Dictionary = {}
	for y in range(45, 76, 3):
		for x in range(-32, 33, 8):
			for z in range(-16, 17, 8):
				var cell := Vector3i(x, y, z)
				var spec: Dictionary = builder.observation_point_spec(cell)
				if not spec.is_empty() and not selected.has(spec["kind"]):
					selected[spec["kind"]] = cell
	_check(selected.size() >= 3, "only %d observation profiles found" % selected.size())
	_check(builder.observation_point_spec(Vector3i(-24, 60, -16)).is_empty(), "dense-tier roof is still advertised as an open observation point")
	_check(not builder.observation_point_spec(Vector3i(0, 75, 0)).is_empty(), "upper observation contract is missing at the lowered world ceiling")
	selected["central_terminal"] = Vector3i(0, 75, 0)
	selected["opposite_exit"] = Vector3i(4, 75, 0)
	var args := OS.get_cmdline_user_args()
	if args.size() == 3:
		selected = {"focused": Vector3i(int(args[0]), int(args[1]), int(args[2]))}
	_check_adjacent_targets(builder)
	var world := Node3D.new()
	root.add_child(world)
	var points: Array[Node3D] = []
	for kind in selected:
		var cell: Vector3i = selected[kind]
		var spec: Dictionary = builder.observation_point_spec(cell)
		var built: Dictionary = builder.build_cell(world, cell, true)
		var point = (built["node"] as Node3D).get_node_or_null(String(spec["node_name"]))
		_check(point != null, "missing %s at %s" % [spec["node_name"], cell])
		if point == null:
			continue
		points.append(point)
		if cell.y > -150:
			builder.build_cell(world, cell - Vector3i(0, 3, 0), true)
		if cell.y < 75:
			builder.build_cell(world, cell + Vector3i(0, 3, 0), true)
		var terminal := (built["node"] as Node3D).get_node_or_null("UpperObservationDeck") as Node3D
		if terminal != null:
			points.append(terminal)
		print("OBSERVATION CONTRACT kind=%s node=%s cell=%s landing=%s target=%s" % [kind, point.name, str(cell), str(point.get_meta("landing_position")), str(point.get_meta("camera_target"))])
		_check(point.get_meta("observation_point", false), "point is not marked as observable at %s" % cell)
		_check(point.get_meta("source_zone", "") == spec["zone"], "wrong source zone at %s" % cell)
		_check(point.get_meta("source_profile", "") == spec["profile"], "wrong source profile at %s" % cell)
		_check(point.get_meta("structural_signature", "") == spec["signature"], "wrong structural signature at %s" % cell)
		_check((point.get_meta("camera_target", Vector3.ZERO) as Vector3).distance_to(spec["camera_target"]) < 0.01, "wrong camera target at %s" % cell)
		_check(point.get_node_or_null("AddressSign") != null, "observation point has no address marker at %s" % cell)
		var eye: Vector3 = point.get_meta("landing_position") + Vector3.UP * 1.68
		var target: Vector3 = point.get_meta("camera_target")
		for sign_mesh: MeshInstance3D in point.get_node("AddressSign").find_children("*", "MeshInstance3D", true, false):
			var inverse := sign_mesh.global_transform.affine_inverse()
			_check(sign_mesh.get_aabb().intersects_segment(inverse * eye, inverse * target) == null, "address sign blocks the observation target at %s" % cell)
		var outward: Vector3 = point.get_meta("outward", Vector3.ZERO)
		_check(outward.length() > 0.9, "observation point has no outward direction at %s" % cell)
		var landing_position: Vector3 = point.get_meta("landing_position")
		var target_direction := ((point.get_meta("camera_target") as Vector3) - landing_position).normalized()
		_check(target_direction.dot(outward) > 0.2, "camera target is not outward from %s" % cell)
		_check(cell.y == 75, "observation point is not on the lowered upper boundary at %s" % cell)
	await physics_frame
	await physics_frame
	var space := world.get_world_3d().direct_space_state
	for point in points:
		await _check_approach(world, point)
		var landing: Vector3 = point.get_meta("landing_position")
		var ray := PhysicsRayQueryParameters3D.create(landing + Vector3.UP * 0.3, landing + Vector3.DOWN * 0.8)
		var hit := space.intersect_ray(ray)
		_check(not hit.is_empty(), "observation point has no floor collision at %s" % point.name)
		if not hit.is_empty():
			_check(absf((hit["position"] as Vector3).y - landing.y) < 0.12, "landing is not on the floor at %s" % point.name)
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.42
		capsule.height = 1.85
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform = Transform3D(Basis.IDENTITY, landing + Vector3.UP * 0.945)
		query.collision_mask = 1
		_check(space.intersect_shape(query, 1).is_empty(), "observation landing embeds the player capsule at %s" % point.name)
	world.free()
	for _i in 2:
		await process_frame
		await physics_frame
	_finish()


func _check_approach(world: Node3D, point: Node3D) -> void:
	var ladder := root.get_node_or_null(point.get_meta("access_ladder", NodePath("missing"))) as Node3D
	_check(ladder != null, "no climbable approach at %s" % point.name)
	var player := (load("res://player/PlayerCourier.tscn") as PackedScene).instantiate() as CharacterBody3D
	var landing: Vector3 = point.get_meta("landing_position")
	var entry: Vector3 = point.get_meta("access_entry")
	var exit: Vector3 = point.get_meta("access_exit")
	var direction := Vector3(exit.x - entry.x, 0.0, exit.z - entry.z).normalized()
	player.position = entry - direction * 1.6 + Vector3.UP * 0.05
	world.add_child(player)
	var gm := root.get_node("GameManager")
	gm.call("close_dialogue")
	player.look_at(Vector3(exit.x, player.position.y, exit.z), Vector3.UP)
	for _i in 10:
		await physics_frame
	_check(player.is_on_floor(), "entry has no standing floor at %s: %s" % [point.name, player.position])
	Input.action_press("move_forward")
	var reached := false
	var frame_budget := ceili((exit.y - entry.y) / 2.6 * 60.0) + 180
	for _i in frame_budget:
		await physics_frame
		var horizontal := Vector2(player.position.x - exit.x, player.position.z - exit.z).length()
		if horizontal < 0.25 and player.position.y >= exit.y - 0.1:
			reached = true
			break
	Input.action_release("move_forward")
	for _i in 40:
		await physics_frame
	_check(reached and player.is_on_floor() and absf(player.position.y - exit.y) < 0.15, "player cannot climb and step onto %s: reached=%s grounded=%s position=%s exit=%s" % [point.name, reached, player.is_on_floor(), player.position, exit])
	var at_viewpoint := false
	if reached:
		player.look_at(Vector3(landing.x, player.position.y, landing.z), Vector3.UP)
		Input.action_press("move_forward")
		for _i in 180:
			await physics_frame
			if Vector2(player.position.x - landing.x, player.position.z - landing.z).length() < 0.2:
				at_viewpoint = true
				break
		Input.action_release("move_forward")
		for _i in 30:
			await physics_frame
	_check(at_viewpoint and player.is_on_floor() and player.position.distance_to(landing) < 0.4, "player cannot walk from ladder to viewpoint at %s: %s" % [point.name, player.position])
	_check(player.collision_mask != 0 and not player.get("spectator_mode"), "traversal bypassed collisions at %s" % point.name)
	print("OBSERVATION WALK node=%s reached=%s viewpoint=%s grounded=%s position=%s" % [point.name, reached, at_viewpoint, player.is_on_floor(), player.position])
	player.free()
	await physics_frame


func _check_adjacent_targets(builder: GDScript) -> void:
	for y in [75]:
		for x in range(-16, 16, 4):
			var a := Vector3i(x, y, 0)
			var b := a + Vector3i(4, 0, 0)
			var sa: Dictionary = builder.observation_point_spec(a)
			var sb: Dictionary = builder.observation_point_spec(b)
			for pair in [[a, sa], [b, sb]]:
				var cell: Vector3i = pair[0]
				var spec: Dictionary = pair[1]
				if spec.is_empty():
					continue
				var origin: Vector3 = spec["origin"]
				var radial := Vector3(origin.x, 0, origin.z).normalized()
				var site := Vector3(cell.x * 24, cell.y * 8, cell.z * 24) + origin
				var chosen: Vector3 = spec["camera_target"]
				var chosen_score := radial.dot(Vector3(chosen.x - site.x, 0, chosen.z - site.z).normalized())
				var skyline = load("res://world/gen/PostalSkyline.gd")
				for target: Vector3 in [skyline.HIVE_TARGET, skyline.GATE_TARGET]:
					var score := radial.dot(Vector3(target.x - site.x, 0, target.z - site.z).normalized())
					_check(chosen_score >= score - 0.001, "roof target points across station instead of outward at %s" % cell)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails.append(message)


func _finish() -> void:
	if _fails.is_empty():
		print("OBSERVATION POINTS PASS")
		quit(0)
	else:
		print("OBSERVATION POINTS FAIL (%d): %s" % [_fails.size(), "; ".join(_fails)])
		quit(1)
