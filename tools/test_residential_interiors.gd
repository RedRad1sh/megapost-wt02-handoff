extends SceneTree

const Cluster = preload("res://world/gen/ResidentialCluster.gd")
const Batch = preload("res://core/WorldBatch.gd")
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var batch := Batch.new()
	Cluster.new().build(host, batch, Vector3.ZERO, {"lower_doors": 3})
	var doors := host.find_children("HomeDoor*", "Node3D", true, false)
	for door in doors:
		var room_box := AABB(door.position + Vector3(door.room.left + 0.01, 0.3, -3.85), Vector3(door.room.right - door.room.left - 0.02, 2.5, 3.5))
		for boxes in batch._boxes.values():
			for item in boxes:
				var box: AABB = item[0] * AABB(-item[1] * 0.5, item[1])
				check(room_box.intersection(box).get_volume() < 0.01, "exterior structure intrudes into apartment " + str(door.name))
	batch.commit(host)
	check(doors.size() == 4, "residential entrances must have interactive apartment doors")
	if doors.size() != 4:
		await finish(host)
		return
	check(not ResourceLoader.has_cached("res://world/gen/ResidentialInterior.gd"), "closed apartments loaded furnishing builder")
	for path: String in ["res://assets/models/residential_cc0/armchair.glb", "res://assets/models/residential_cc0/pillow.glb"]:
		check(not ResourceLoader.has_cached(path), "closed apartments eagerly load CC0 furniture")
	var middle = doors[1]
	check(middle.room.left <= -1.27 and middle.room.right >= 1.27, "room bounds waste usable clearance beside partition walls")
	await physics_frame
	await physics_frame
	var glass_hit := host.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-3.8, 1.7, -2), Vector3(-3.8, 1.7, -5)))
	check(not glass_hit.is_empty(), "window permits bypassing closed apartment door")
	var roof_hit := host.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-3, 2.6, -5), Vector3(-3, 3.4, -5)))
	check(not roof_hit.is_empty(), "apartment ceiling has no collision")
	for door in doors:
		check(door.get_node_or_null("Interior") == null, "closed apartment eagerly instantiated furniture")
		check(not door.is_processing(), "dormant apartment runs a frame loop")
		check(door.room.right > door.room.left, "invalid apartment bounds")
		var origin: Vector3 = door.global_position
		var hit := host.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin + Vector3(0, 1, 1), origin + Vector3(0, 1, -1)))
		check(not hit.is_empty(), "closed door has no blocking collision")
		if not hit.is_empty():
			check(door.is_ancestor_of(hit.collider), "static shell still blocks the entrance")
	if "--shell" in OS.get_cmdline_user_args():
		await finish(host)
		return
	var door = doors[0]
	var interacting = load("res://player/PlayerCourier.tscn").instantiate()
	host.add_child(interacting)
	interacting.set_physics_process(false)
	interacting.position = door.position + Vector3(0, 0, 1.2)
	await physics_frame
	interacting.interact_ray.force_raycast_update()
	check(interacting.get_interaction_prompt() == door.get_prompt_text(), "courier ray cannot interact with residential door")
	# Approach alone must assemble the room before any interaction.
	var loading_frames := 0
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		loading_frames += 1
		if door.is_prepared():
			break
	check(door.is_prepared(), "approaching courier did not prepare apartment before opening")
	check(not door.is_open, "approach opened the door without interaction")
	check(loading_frames > 3, "furnishings created synchronously in one frame")
	var interior: Node3D = door.get_node_or_null("Interior")
	check(interior != null and interior.get_child_count() > 3, "prepared apartment has no furnishings")
	check(interior != null and interior.visible, "prepared apartment stays hidden until opening")
	if interior == null:
		interacting.free()
		await finish(host)
		return
	interacting._try_interact()
	check(door.is_open, "prepared door did not open immediately on interaction")
	for frame in 40:
		await physics_frame
	# Stand deep inside, facing away from the door, and aim at each piece of furniture.
	interacting.position = door.position + Vector3(0, 0, -2.2)
	await physics_frame
	var furniture_hits := 0
	for body: CollisionObject3D in interior.find_children("*", "CollisionObject3D", true, false):
		if body.has_method("get_prompt_text") or body.get_parent().has_method("get_prompt_text"):
			continue
		var aim: Vector3 = body.global_position + Vector3.UP * 0.3
		if interacting.camera.global_position.distance_to(aim) > 3.5 or aim.z > interacting.camera.global_position.z:
			continue
		interacting.camera.look_at(aim)
		interacting.interact_ray.force_raycast_update()
		var aimed: Node = interacting.interact_ray.get_collider() as Node
		if aimed != null and interior.is_ancestor_of(aimed):
			furniture_hits += 1
			check(interacting.get_interaction_prompt() != door.get_prompt_text(), "room furniture shows the door prompt: " + str(aimed.name))
	check(furniture_hits > 0, "prompt test never aimed at room furniture")
	interacting.free()
	var first_signature := signature(interior)
	var first_instance := interior.get_instance_id()
	var released_mesh: WeakRef = weakref(interior.find_children("*", "MeshInstance3D", true, false)[0].mesh)
	var courier := CharacterBody3D.new()
	var player = load("res://player/PlayerCourier.tscn").instantiate()
	var cs := CollisionShape3D.new()
	cs.shape = player.get_node("CollisionShape3D").shape.duplicate()
	player.free()
	courier.add_child(cs)
	host.add_child(courier)
	courier.position = door.position + Vector3(0, 0.925, 1.1)
	courier.floor_snap_length = 0.3
	await walk(courier, door.position + Vector3(0, 0.925, -1.8))
	door.interact_with_courier()
	for frame in 60:
		await physics_frame
	check(not door.is_open, "door cannot close from inside")
	check(door.get_node_or_null("Interior") == interior, "occupied closed apartment unloaded")
	door.interact_with_courier()
	for frame in 50:
		await physics_frame
	await walk(courier, door.position + Vector3(0, 0.925, -0.45))
	door.interact_with_courier()
	check(door.is_open, "door closes through courier in threshold")
	await walk(courier, door.position + Vector3(0, 0.925, 1.1))
	door.interact_with_courier()
	for frame in 40:
		await physics_frame
	check(door.get_node_or_null("Interior") == interior, "closed apartment unloads while courier stays nearby")
	var proxy := Node3D.new()
	proxy.add_to_group("player_courier")
	host.add_child(proxy)
	proxy.global_position = door.global_position + Vector3(0, 0, door.RELEASE_RADIUS + 5.0)
	courier.free()
	for frame in 40:
		await physics_frame
	check(door.get_node_or_null("Interior") == null, "closed apartment retained detailed nodes after courier left")
	check(released_mesh.get_ref() == null, "unloaded room retains furniture mesh resources")
	check(not door.is_processing(), "unloaded apartment still processes")
	for other in doors:
		check(other.get_node_or_null("Interior") == null or other.is_open, "distant apartment keeps furniture loaded")
	proxy.global_position = door.global_position + Vector3(0, 0, 3.0)
	deadline = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if door.is_prepared():
			break
	check(signature(door.get_node_or_null("Interior")) == first_signature, "rebuilding changes deterministic furnishings")
	check(door.get_node("Interior").get_instance_id() != first_instance, "unload test did not rebuild furnishings")
	var previous := {}
	for pending in doors:
		var existing: Node = pending.get_node_or_null("Interior")
		previous[pending] = existing.get_child_count() if existing != null else 0
	for frame in 30:
		await process_frame
		var added := 0
		for pending in doors:
			var details: Node = pending.get_node_or_null("Interior")
			var count: int = details.get_child_count() if details != null else 0
			added += maxi(0, count - int(previous[pending]))
			previous[pending] = count
		check(added <= 1, "simultaneous apartments exceed one assembly per frame")
	await finish(host)

func walk(body: CharacterBody3D, target: Vector3) -> void:
	for tick in 180:
		await physics_frame
		var delta := target - body.position
		delta.y = 0
		if delta.length() < 0.08:
			return
		body.velocity = delta.normalized() * 2.0 + Vector3.DOWN * 1.0
		body.move_and_slide()
	check(false, "courier blocked entering/exiting: " + str(body.position) + " target=" + str(target))

func signature(node: Node) -> String:
	if node == null:
		return "missing"
	var result := ""
	for child in node.find_children("*", "MeshInstance3D", true, false):
		result += str(node.global_transform.affine_inverse() * child.global_transform)
		for surface in child.mesh.get_surface_count():
			result += str(child.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	for child in node.find_children("*", "CollisionShape3D", true, false):
		result += str(node.global_transform.affine_inverse() * child.global_transform) + str(child.shape.size)
	return result.sha256_text()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)

func finish(host: Node) -> void:
	host.free()
	for frame in 3000:
		await process_frame
		if root.find_children("ResidentialResourcePreparation*", "Node", false, false).is_empty():
			break
	check(root.find_children("ResidentialResourcePreparation*", "Node", false, false).is_empty(), "loader survives after clients and requests finish")
	print("RESIDENTIAL INTERIORS PASS" if errors.is_empty() else "RESIDENTIAL INTERIORS FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
