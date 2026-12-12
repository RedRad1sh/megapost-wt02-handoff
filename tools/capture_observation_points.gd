extends SceneTree
## Diagnostic capture for one explicitly named Observation_* node.
## Run windowed: Godot --path <project> --script res://tools/capture_observation_points.gd -- <node_name>

var game: Node3D
var streamer: Node
var courier: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--self-test"):
		game = Node3D.new()
		root.add_child(game)
		courier = CharacterBody3D.new()
		game.add_child(courier)
		var camera := Camera3D.new()
		courier.add_child(camera)
		var obstacle := MeshInstance3D.new()
		obstacle.mesh = BoxMesh.new()
		obstacle.position = Vector3(0, 0, -3)
		game.add_child(obstacle)
		var blocked := not _visual_obstruction(camera, Vector3(0, 0, -10), null).is_empty()
		obstacle.position.x = 10
		var open := _visual_obstruction(camera, Vector3(0, 0, -10), null).is_empty()
		game.free()
		print("VISUAL RAY PASS" if blocked and open else "VISUAL RAY FAIL")
		quit(0 if blocked and open else 1)
		return
	var clearance_probe := args.has("--clearance-probe")
	if clearance_probe:
		args.remove_at(args.find("--clearance-probe"))
	var walk := args.has("--walk")
	if walk:
		args.remove_at(args.find("--walk"))
	var high := args.has("--high")
	if high:
		args.remove_at(args.find("--high"))
	if args.is_empty():
		print("Usage: capture_observation_points.gd -- <Observation_node_name> [...]")
		quit(1)
		return
	if DisplayServer.get_name() == "headless":
		push_error("Observation capture requires a windowed renderer")
		quit(1)
		return
	game = load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	streamer = game.get_node("WorldStreamer")
	courier = game.get_node("PlayerCourier") as CharacterBody3D
	if not await _wait_until_ready():
		quit(1)
		return
	root.get_node("GameManager").close_dialogue()
	load("res://core/GraphicsProfile.gd").apply("high" if high else "low", self)
	var out_dir := "user://observation_captures"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var all_ok := true
	for point_name in args:
		game.process_mode = Node.PROCESS_MODE_INHERIT
		if point_name.begins_with("BridgeTrussUnderside__"):
			if not await _capture_truss_underside(point_name, out_dir):
				all_ok = false
			continue
		var parts := point_name.split("_")
		if parts.size() < 4 or not parts[-3].is_valid_int() or not parts[-2].is_valid_int() or not parts[-1].is_valid_int():
			push_error("Observation name must end in _x_y_z: " + point_name)
			all_ok = false
			continue
		var cell := Vector3i(int(parts[-3]), int(parts[-2]), int(parts[-1]))
		streamer.ensure_destination(cell)
		var search_name := "UpperObservationDeck" if point_name.begins_with("UpperObservationDeck__") else point_name
		var cell_entry: Dictionary = streamer.built_cells.get(cell, {})
		var cell_node := cell_entry.get("node") as Node3D
		var point := cell_node.find_child(search_name, true, false) as Node3D if cell_node != null else (streamer.get_node("Cells") as Node3D).find_child(search_name, true, false) as Node3D
		if point == null:
			push_error("Observation point was not generated in cell %s: %s" % [cell, point_name])
			all_ok = false
			continue
		if walk:
			if not await _walk_to_point(point):
				all_ok = false
				continue
		else:
			courier.set_physics_process(false)
			courier.global_position = point.get_meta("landing_position")
		var camera := courier.get_node("Head/Camera3D") as Camera3D
		var target: Vector3 = point.get_meta("camera_target")
		camera.look_at(target, Vector3.UP)
		print("CAMERA STATE current=%s viewport_camera=%s position=%s target_screen=%s far=%.1f" % [camera.current, root.get_camera_3d(), camera.global_position, camera.unproject_position(target), camera.far])
		if not await _settle_stream():
			all_ok = false
			continue
		if clearance_probe:
			for candidate: Vector3 in [Vector3(-1404, 1148, -2350), Vector3(-1852, 1104, -2350), Vector3(-2024, 971, -2350), Vector3(1966, 1154, -1850), Vector3(2134, 1154, -1850)]:
				var candidate_path := "UniqueMegastructures/HiveAbyssUnique" if candidate.x < 0 else "UniqueMegastructures/CleftGateUnique"
				var candidate_node := streamer.get_node(candidate_path) as Node3D
				print("CLEARANCE CANDIDATE point=%s target=%s obstruction=%s" % [point_name, candidate, _visual_obstruction(camera, candidate, candidate_node)])
			continue
		var status := "OPEN"
		var target_node := streamer.get_node_or_null(String(point.get_meta("target_path"))) as Node3D
		var hit: Dictionary = {}
		if target_node == null:
			status = "TARGET_NOT_LOADED"
		else:
			var ray := PhysicsRayQueryParameters3D.create(camera.global_position, target)
			ray.collision_mask = courier.collision_mask
			ray.exclude = [courier.get_rid()]
			hit = courier.get_world_3d().direct_space_state.intersect_ray(ray)
			if not hit.is_empty():
				status = "BLOCKED"
		if target_node != null:
			var bounds := AABB()
			var no_fog := 0
			var meshes := target_node.find_children("*", "MeshInstance3D", true, false)
			for mesh: MeshInstance3D in meshes:
				var box := mesh.global_transform * mesh.get_aabb()
				bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
				if mesh.material_override is StandardMaterial3D and mesh.material_override.disable_fog:
					no_fog += 1
			print("TARGET STATE path=%s visible=%s bounds=%s meshes=%d no_fog=%d" % [target_node.get_path(), target_node.is_visible_in_tree(), bounds, meshes.size(), no_fog])
		var visual_hit := _visual_obstruction(camera, target, target_node)
		if not visual_hit.is_empty():
			status = "BLOCKED"
		print("OBSERVATION VISUAL point=%s obstruction=%s fov=%.1f" % [point_name, visual_hit, camera.fov])
		var collider_path := str((hit.get("collider") as Node).get_path()) if not hit.is_empty() else "none"
		print("OBSERVATION DIAGNOSTIC point=%s position=%s target=%s direction=%s cell=%s loaded=%s status=%s collider=%s" % [point_name, str(point.global_position), str(target), str((target - camera.global_position).normalized()), str(cell), str(streamer.built_cells.has(cell)), status, collider_path])
		game.process_mode = Node.PROCESS_MODE_DISABLED
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image == null or image.is_empty():
			push_error("Empty observation capture")
			all_ok = false
			continue
		var shot_name := point_name + ("_high" if high else "")
		var result := image.save_png("%s/%s.png" % [out_dir, shot_name])
		print("OBSERVATION CAPTURE file=%s/%s.png result=%d status=%s" % [out_dir, shot_name, result, status])
		if result != OK or status != "OPEN":
			all_ok = false
	game.free()
	await process_frame
	quit(0 if all_ok else 1)


func _walk_to_point(point: Node3D) -> bool:
	var entry: Vector3 = point.get_meta("access_entry")
	var exit: Vector3 = point.get_meta("access_exit")
	var landing: Vector3 = point.get_meta("landing_position")
	var direction := Vector3(exit.x - entry.x, 0, exit.z - entry.z).normalized()
	courier.set_physics_process(false)
	courier.global_position = entry - direction * 1.6 + Vector3.UP * 0.05
	courier.velocity = Vector3.ZERO
	if not await _settle_stream():
		return false
	courier.set_physics_process(true)
	for _i in 15:
		await physics_frame
	if not courier.is_on_floor():
		push_error("Live route has no grounded entry")
		return false
	for destination in [exit, landing]:
		courier.look_at(Vector3(destination.x, courier.global_position.y, destination.z), Vector3.UP)
		Input.action_press("move_forward")
		var reached := false
		var frames := ceili((maxf(0.0, destination.y - courier.global_position.y) / 2.6 + 6.0) * 60.0)
		for _i in frames:
			await physics_frame
			var horizontal := Vector2(courier.global_position.x - destination.x, courier.global_position.z - destination.z).length()
			if horizontal < 0.2 and courier.global_position.y >= destination.y - 0.15:
				reached = true
				break
		Input.action_release("move_forward")
		for _i in 40:
			await physics_frame
		if not reached or not courier.is_on_floor():
			push_error("Live route failed at %s toward %s" % [courier.global_position, destination])
			return false
	print("LIVE OBSERVATION WALK PASS position=%s collision_mask=%d" % [courier.global_position, courier.collision_mask])
	courier.set_physics_process(false)
	return true


func _visual_obstruction(camera: Camera3D, target: Vector3, target_node: Node3D) -> Dictionary:
	var nearest := camera.global_position.distance_to(target)
	var found := {}
	var faces_cache := {}
	for node in game.find_children("*", "GeometryInstance3D", true, false):
		if not node.is_visible_in_tree() or courier.is_ancestor_of(node) or (target_node != null and target_node.is_ancestor_of(node)):
			continue
		var mesh: Mesh
		var transforms: Array[Transform3D] = []
		if node is MeshInstance3D:
			mesh = node.mesh
			transforms.append(node.global_transform)
		elif node is MultiMeshInstance3D:
			var mm: MultiMesh = node.multimesh
			if mm == null:
				continue
			mesh = mm.mesh
			var count := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
			for i in count:
				transforms.append(node.global_transform * mm.get_instance_transform(i))
		else:
			continue
		if mesh == null:
			continue
		var bounds := mesh.get_aabb()
		var distance: float = camera.global_position.distance_to(node.global_transform * bounds.get_center())
		if node.visibility_range_end > 0.0 and distance > node.visibility_range_end:
			continue
		if node.visibility_range_begin > 0.0 and distance < node.visibility_range_begin:
			continue
		for xf in transforms:
			var inverse := xf.affine_inverse()
			var start := inverse * camera.global_position
			var end := inverse * target
			if bounds.intersects_segment(start, end) == null:
				continue
			if not faces_cache.has(mesh):
				faces_cache[mesh] = mesh.get_faces()
			var faces: PackedVector3Array = faces_cache[mesh]
			for i in range(0, faces.size(), 3):
				var hit = Geometry3D.segment_intersects_triangle(start, end, faces[i], faces[i + 1], faces[i + 2])
				if hit == null:
					continue
				var position: Vector3 = xf * hit
				var hit_distance := camera.global_position.distance_to(position)
				if hit_distance < nearest:
					nearest = hit_distance
					found = {"node": str(node.get_path()), "position": position, "distance": nearest}
	return found


func _capture_truss_underside(point_name: String, out_dir: String) -> bool:
	var grid = load("res://world/gen/WorldGrid.gd")
	var bridge_cell := Vector3i.ZERO
	var along_x := true
	var found := false
	for x in range(-16, 17, 4):
		for z in range(-16, 17, 4):
			var c := Vector3i(x, 0, z)
			if grid.edge_kind(c, c + Vector3i(4, 0, 0)) == "bridge":
				bridge_cell = c
				along_x = true
				found = true
				break
			if grid.edge_kind(c, c + Vector3i(0, 0, 4)) == "bridge":
				bridge_cell = c
				along_x = false
				found = true
				break
		if found:
			break
	streamer.ensure_destination(bridge_cell)
	var pa: Vector3 = grid.node_pos(bridge_cell)
	var dir := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var perp := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	courier.set_physics_process(false)
	courier.global_position = pa + dir * 32.0 + perp * 11.0 + Vector3(0.0, -5.2, 0.0)
	var camera := courier.get_node("Head/Camera3D") as Camera3D
	var target := pa + dir * 12.0 + Vector3(0.0, -0.8, 0.0)
	camera.look_at(target, Vector3.UP)
	if not await _settle_stream():
		return false
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, target)
	ray.exclude = [courier.get_rid()]
	var hit := courier.get_world_3d().direct_space_state.intersect_ray(ray)
	var status := "OPEN" if hit.is_empty() else "BLOCKED"
	print("OBSERVATION DIAGNOSTIC point=%s position=%s target=%s direction=%s cell=%s loaded=%s status=%s hit=%s" % [point_name, str(courier.global_position), str(target), str((target - camera.global_position).normalized()), str(bridge_cell), str(streamer.built_cells.has(bridge_cell)), status, hit])
	game.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		return false
	var result := image.save_png("%s/%s.png" % [out_dir, point_name])
	print("OBSERVATION CAPTURE file=%s/%s.png result=%d status=%s" % [out_dir, point_name, result, status])
	return result == OK


func _wait_until_ready() -> bool:
	var deadline := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		if bool(streamer.get("stream_ready")):
			return true
		await process_frame
	push_error("World streamer did not initialise")
	return false


func _settle_stream() -> bool:
	var deadline := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var expected_center: Vector3i = streamer.cell_for_position(courier.global_position)
		if bool(streamer.get("stream_ready")) and streamer.get("_center") == expected_center and not bool(streamer.get("_needs_refresh")) and (streamer.get("_queue") as Array).is_empty() and (streamer.get("_macro_queue") as Array).is_empty() and (streamer.get("_wall_queue") as Array).is_empty():
			return true
	print("OBSERVATION SETTLE TIMEOUT center=%s expected=%s cells=%d macros=%d queue=%d macro_queue=%d wall_queue=%d needs_refresh=%s detail_position=%s low=%s" % [streamer.get("_center"), streamer.cell_for_position(courier.global_position), (streamer.get("built_cells") as Dictionary).size(), (streamer.get("built_macros") as Dictionary).size(), (streamer.get("_queue") as Array).size(), (streamer.get("_macro_queue") as Array).size(), (streamer.get("_wall_queue") as Array).size(), streamer.get("_needs_refresh"), streamer.get("_detail_position"), streamer.get("low_graphics")])
	push_error("World did not settle before observation capture")
	return false
