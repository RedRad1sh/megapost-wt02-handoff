extends SceneTree

var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for variant in 3:
		var host := Node3D.new()
		root.add_child(host)
		var batch = load("res://core/WorldBatch.gd").new()
		load("res://world/gen/ResidentialCluster.gd").new().build(host, batch, Vector3.ZERO, {"reference_apartment": 1})
		batch.commit(host)
		var player = load("res://player/PlayerCourier.tscn").instantiate()
		host.add_child(player)
		player.set_physics_process(false)
		var door = host.get_node("HomeDoor01")
		door.room["layout_variant"] = variant
		player.position = door.position + Vector3(0, 0, 1.3)
		player.camera.current = true
		await physics_frame
		await physics_frame
		player.interact_ray.force_raycast_update()
		player._try_interact()
		var deadline := Time.get_ticks_msec() + 20000
		while Time.get_ticks_msec() < deadline:
			await process_frame
			if door.is_open and not door.is_animating:
				break
		check(door.is_open, "courier cannot open reference apartment")
		if not door.is_open:
			host.free()
			continue
		var interior: Node3D = door.get_node("Interior")
		check_mattress_rests(interior, variant)
		for mesh: MeshInstance3D in interior.find_children("*", "MeshInstance3D", true, false):
			var box := (interior.global_transform.affine_inverse() * mesh.global_transform) * mesh.mesh.get_aabb()
			check(box.position.x >= door.room.left - 0.01 and box.end.x <= door.room.right + 0.01 and box.position.z >= -3.88 and box.end.z <= -0.20, "furniture outside room: " + str(mesh.name))
		var approaches := [Vector3(0, 0, -1.7), Vector3(-1.325, 0, -1.7 if variant == 2 else -2.37)]
		if variant == 0:
			approaches.append_array([Vector3(-2.325, 0, -2.37), Vector3(-2.325, 0, -2.57), Vector3(-1.325, 0, -2.37), Vector3(-1.775, 0, -1.37)])
		elif variant == 1:
			approaches.append_array([Vector3(-2.525, 0, -2.47), Vector3(-1.325, 0, -2.37), Vector3(-1.275, 0, -1.37)])
		else:
			approaches.append_array([Vector3(-2.325, 0, -2.17), Vector3(-2.325, 0, -1.27), Vector3(-1.975, 0, -1.27), Vector3(-1.975, 0, -2.22)])
		for point: Vector3 in approaches:
			await walk(player, door.position + point)
		if variant != 2:
			await walk(player, door.position + Vector3(-1.325, 0, -1.7))
			await walk(player, door.position + Vector3(-1.60 if variant == 0 else -1.0, 0, -1.35))
		var note: Node3D = interior.find_children("ResidentialNotebook", "StaticBody3D", true, false)[0]
		player.camera.look_at(note.global_position + Vector3.UP * 0.012)
		player.interact_ray.force_raycast_update()
		check(player.interact_ray.get_collider() == note, "variant %d: actual player ray cannot reach notebook" % variant)
		check(player.get_interaction_prompt().contains(note.custom_title), "notebook has no read prompt")
		await walk(player, door.position + Vector3(-1.325, 0, -1.7))
		await walk(player, door.position + Vector3(0, 0, -1.7))
		await walk(player, door.position + Vector3(1.60, 0, -1.7))
		await walk(player, door.position + Vector3(1.60, 0, -2.62))
		await walk(player, door.position + Vector3(0, 0, -1.7))
		await walk(player, door.position + Vector3(0, 0, 1.3))
		print("WALKED VARIANT ", variant)
		host.free()
		await process_frame
	print("REFERENCE WALKTHROUGH PASS" if errors.is_empty() else "REFERENCE WALKTHROUGH FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

func walk(player: CharacterBody3D, target: Vector3) -> void:
	for tick in 180:
		await physics_frame
		var delta := target - player.position
		delta.y = 0
		if delta.length() < 0.08:
			return
		player.velocity = delta.normalized() * 2.4 + Vector3.DOWN
		player.move_and_slide()
	check(false, "blocked route to " + str(target) + " at " + str(player.position))

func vertices(node: Node, inv: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var meshes: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for mesh: MeshInstance3D in meshes:
		var xf: Transform3D = inv * mesh.global_transform
		var faces := mesh.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var a: Vector3 = xf * faces[i]
			var b: Vector3 = xf * faces[i + 1]
			var c: Vector3 = xf * faces[i + 2]
			var steps := clampi(ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / 0.02), 1, 100)
			for u in steps + 1:
				for v in steps + 1 - u:
					out.append(a + (b - a) * (float(u) / steps) + (c - a) * (float(v) / steps))
	return out

# Sampled along the visible mattress rim: the cushion edge must meet its base, not hover above it.
func check_mattress_rests(interior: Node3D, variant: int) -> void:
	var inv := interior.global_transform.affine_inverse()
	var cushion := vertices(interior.get_node("mattress"), inv)
	var box := AABB(cushion[0], Vector3.ZERO)
	for p in cushion:
		box = box.expand(p)
	var bedding := ["mattress", "MattressBase", "BedCover"]
	var mattress := cushion
	if interior.has_node("MattressBase"):
		mattress.append_array(vertices(interior.get_node("MattressBase"), inv))
	var support := PackedVector3Array()
	for child: Node in interior.get_children():
		if not child.name in bedding and not str(child.name).begins_with("pillow"):
			for p in vertices(child, inv):
				if p.y < box.end.y and box.grow(0.1).has_point(p):
					support.append(p)
	var rim := {}
	for p in mattress:
		if minf(minf(p.x - box.position.x, box.end.x - p.x), minf(p.z - box.position.z, box.end.z - p.z)) < 0.05:
			var key := Vector2i(floori(p.x / 0.1), floori(p.z / 0.1))
			rim[key] = minf(rim.get(key, INF), p.y)
	var top := {}
	for p in support:
		var key := Vector2i(floori(p.x / 0.1), floori(p.z / 0.1))
		top[key] = maxf(top.get(key, -INF), p.y)
	var worst := 0.0
	for key: Vector2i in rim:
		var nearest := -INF
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				nearest = maxf(nearest, top.get(key + Vector2i(dx, dz), -INF))
		worst = maxf(worst, rim[key] - nearest)
	check(worst <= 0.035, "variant %d: mattress rim hovers %.3f above its base" % [variant, worst])
	check(box.position.y >= 0.49, "variant %d: mattress penetrates bed support" % variant)

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
