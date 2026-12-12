extends SceneTree

const Layout = preload("res://world/gen/ResidentialLayout.gd")
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if OS.get_cmdline_user_args().has("--world-kinds"):
		await test_world_kind_routes()
		print("RESIDENTIAL WORLD ROUTES PASS" if errors.is_empty() else "RESIDENTIAL WORLD ROUTES FAIL: " + "; ".join(errors))
		quit(0 if errors.is_empty() else 1)
		return
	if OS.get_cmdline_user_args().has("--streamed"):
		await test_streamed_neighborhood()
		print("RESIDENTIAL STREAM PASS" if errors.is_empty() else "RESIDENTIAL STREAM FAIL: " + "; ".join(errors))
		quit(0 if errors.is_empty() else 1)
		return
	var builder = load("res://world/gen/CellBuilder.gd")
	for kind in 6:
		var plan: Dictionary = Layout.plan(Vector3i(1, 0, 1), kind)
		var host := Node3D.new()
		root.add_child(host)
		var signatures := {}
		for section in plan.sections:
			var built: Dictionary = builder.build_cell(host, section.cell, false, plan)
			signatures[section.cell] = geometry_signature(built.node)
		var reverse_host := Node3D.new()
		root.add_child(reverse_host)
		var reversed: Array = plan.sections.duplicate(true)
		reversed.reverse()
		for section in reversed:
			var rebuilt: Dictionary = builder.build_cell(reverse_host, section.cell, false, plan)
			if signatures[section.cell] != geometry_signature(rebuilt.node):
				errors.append("geometry depends on construction order")
		reverse_host.free()
		await physics_frame
		await physics_frame
		var space := root.get_world_3d().direct_space_state
		if kind in [1, 3]:
			for section in plan.sections:
				if not section.get("postal_infill", false):
					continue
				var origin := Vector3(section.cell) * Vector3(24, 8, 24)
				for target: Vector3i in section.owned_links:
					var direction := Vector3(target - section.cell)
					var side := Vector3(-direction.z, 0, direction.x)
					var center := origin + direction * 12.0 - side * 5.6
					var ray := PhysicsRayQueryParameters3D.create(center + Vector3.UP * 8, center + Vector3.UP * 4.8)
					if space.intersect_ray(ray).is_empty():
						errors.append("postal infill missing from gap " + str(center))
			if host.find_children("PostalAddress*", "MeshInstance3D", true, false).is_empty():
				errors.append("postal sorting bays have no readable identification")
		for section in plan.sections:
			var orientation := Basis(Vector3.UP, section.turns * PI * 0.5)
			var origin := Vector3(section.cell) * Vector3(24, 8, 24)
			for direction: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
				var world_dir := Vector3i((orientation * direction).round())
				if section.links.has(section.cell + world_dir):
					continue
				var distance := 9.55 if direction == Vector3.FORWARD else 8.75
				var point := origin + orientation * (direction * distance + Vector3.UP * 0.7)
				var ray := PhysicsRayQueryParameters3D.create(point - orientation * direction * 0.3, point + orientation * direction * 0.3)
				if space.intersect_ray(ray).is_empty():
					errors.append("unguarded unused port kind %d cell %s direction %s" % [kind, section.cell, direction])
		var courier := CharacterBody3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.42
		capsule.height = 1.85
		var collision := CollisionShape3D.new()
		collision.shape = capsule
		courier.add_child(collision)
		host.add_child(courier)
		for section in plan.sections:
			var p := Vector3(section.cell) * Vector3(24, 8, 24)
			for target: Vector3i in section.owned_links:
				var delta := Vector3(target - section.cell) * 24.0
				var other := Layout.section(plan, target)
				courier.position = p + Vector3.UP * 0.95
				courier.velocity = Vector3.ZERO
				var points := port_route(section, delta.normalized())
				points.append_array(port_route(other, -delta.normalized(), true))
				for point in points:
					if not await walk(courier, point, "ground %d %s" % [kind, section.cell]):
						break
				if section.get("postal_infill", false):
					var middle := p + delta * 0.5
					var side := Vector3(-delta.z, 0, delta.x).normalized()
					courier.position = middle + Vector3.UP * 0.95
					courier.velocity = Vector3.ZERO
					if await walk(courier, middle - side * 2.3, "postal counter approach %d" % kind):
						await walk(courier, middle, "postal counter return %d" % kind)
			for target: Vector3i in section.owned_upper_links:
				var other := Layout.section(plan, target)
				var a := p + Basis(Vector3.UP, section.turns * PI * 0.5) * Vector3(0, 3.6, -1.35)
				var b := Vector3(target) * Vector3(24, 8, 24) + Basis(Vector3.UP, other.turns * PI * 0.5) * Vector3(0, 3.6, -1.35)
				courier.position = a + Vector3.UP * 0.95
				courier.velocity = Vector3.ZERO
				var center_a := p + Vector3.UP * 3.6
				var center_b := Vector3(target) * Vector3(24, 8, 24) + Vector3.UP * 3.6
				if await walk(courier, center_a, "upper access %d" % kind):
					if await walk(courier, center_b, "upper span %d" % kind):
						await walk(courier, b, "upper arrival %d" % kind)
		host.free()
	print("RESIDENTIAL COMPLEX PASS" if errors.is_empty() else "RESIDENTIAL COMPLEX FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

func test_world_kind_routes() -> void:
	var fixtures := {}
	for x in range(-24, 25):
		for z in range(-24, 25):
			var block := Vector3i(x * 4, 0, z * 4)
			var plan := Layout.world_plan(block)
			if not plan.is_empty() and not fixtures.has(plan.kind):
				fixtures[plan.kind] = block
	if fixtures.size() != 6:
		errors.append("world route samples do not contain all six compositions")
		return
	for kind in 6:
		var selected := -1
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--kind="):
				selected = int(argument.trim_prefix("--kind="))
		if selected >= 0 and kind != selected:
			continue
		var block: Vector3i = fixtures[kind]
		var plan := Layout.world_plan(block)
		if kind == 5:
			var probe = load("res://world/WorldStreamer.gd").new()
			var retained: Dictionary = probe._wanted_cells(plan.sections[0].cell, 0, 0)
			probe.free()
			for section: Dictionary in plan.sections:
				if not retained.has(section.cell - Vector3i.UP):
					errors.append("upper neighborhood lost its lower street ladder owner: %s" % section.cell)
			if not errors.is_empty():
				return
		var host := Node3D.new()
		root.add_child(host)
		var streamer = load("res://world/WorldStreamer.gd").new()
		streamer._cells_root = Node3D.new()
		streamer._macros_root = Node3D.new()
		host.add_child(streamer._cells_root)
		host.add_child(streamer._macros_root)
		var player = load("res://player/PlayerCourier.tscn").instantiate()
		host.add_child(player)
		player.set_physics_process(false)
		streamer.player = player
		player.global_position = Vector3(block) * Vector3(24, 8, 24)
		for x in 4:
			for z in 4:
				for y in 3:
					streamer._ensure_cell(block + Vector3i(x, y, z))
		streamer._ensure_macro(Vector3i(floori(float(block.x) / 4), 0, floori(float(block.z) / 4)))
		await physics_frame
		await physics_frame
		root.get_node("GameManager").close_dialogue()
		var first: Dictionary = plan.sections[0]
		var street: Vector3i = first.street_links[0]
		var origin := Vector3(first.cell) * Vector3(24, 8, 24)
		var street_origin := Vector3(street) * Vector3(24, 8, 24)
		var approach := (origin - street_origin).normalized()
		player.global_position = street_origin + approach * 5.0 + Vector3.UP * 0.05
		player.velocity = Vector3.ZERO
		player.set_physics_process(true)
		for _i in 15:
			await physics_frame
		print("RESIDENTIAL WORLD ROUTE kind=%d block=%s entrance=%s target=%s" % [kind, block, street, first.cell])
		var route := port_route(first, -approach, true)
		for target in route:
			if not await walk_live(player, target):
				break
		if errors.is_empty():
			var entry := (streamer.built_cells[first.cell].node as Node3D).get_node("HomeEntry01") as Marker3D
			var basis := Basis(Vector3.UP, float(first.turns) * PI * 0.5)
			for target in [origin + basis * Vector3(0, 0, -2.45), entry.global_position]:
				if not await walk_live(player, target):
					break
		for section: Dictionary in plan.sections:
			for access: Vector3i in section.street_links:
				if not errors.is_empty():
					break
				var cell_origin := Vector3(section.cell) * Vector3(24, 8, 24)
				var access_origin := Vector3(access) * Vector3(24, 8, 24)
				var direction := (cell_origin - access_origin).normalized()
				player.set_physics_process(false)
				player.global_position = access_origin + direction * 5.0 + Vector3.UP * 0.05
				player.velocity = Vector3.ZERO
				player.set_physics_process(true)
				for _i in 15:
					await physics_frame
				print("RESIDENTIAL WORLD PORT kind=%d section=%s access=%s" % [kind, section.cell, access])
				for target in port_route(section, -direction, true):
					if not await walk_live(player, target):
						break
		if kind == 5 and errors.is_empty():
			await climb_from_street(player, origin)
		player.set_physics_process(false)
		var preparations := root.find_children("ResidentialResourcePreparation*", "Node", false, false)
		for loader in preparations:
			print("RESIDENTIAL CLEANUP kind=%d paths=%d retrieved=%d clients=%d" % [kind, loader.get("_paths").size(), loader.get("_index"), loader.get("_clients").size()])
		streamer.free()
		host.free()
		await physics_frame
		while root.has_node("ResidentialResourcePreparation"):
			await process_frame
		print("RESIDENTIAL CLEANUP COMPLETE kind=%d loaders=%d" % [kind, root.find_children("ResidentialResourcePreparation*", "Node", false, false).size()])
		if not errors.is_empty():
			return


func climb_from_street(player: CharacterBody3D, origin: Vector3) -> void:
	player.set_physics_process(false)
	player.global_position = origin + Vector3(5.5, -7.95, 5.5)
	player.velocity = Vector3.ZERO
	player.set("_ladder", null)
	player.set("_ladder_blocked", null)
	player.look_at(player.global_position + Vector3.LEFT, Vector3.UP)
	player.set_physics_process(true)
	for _i in 15:
		await physics_frame
	Input.action_press("move_forward")
	var reached := false
	for _i in 360:
		await physics_frame
		if player.global_position.y >= origin.y - 0.15 and player.global_position.x < origin.x + 4.0:
			reached = true
			break
	Input.action_release("move_forward")
	for _i in 40:
		await physics_frame
	if not reached or not player.is_on_floor() or player.collision_mask != 1 or player.spectator_mode:
		errors.append("normal courier cannot climb from the lower street into the upper neighborhood: %s" % player.global_position)
	print("RESIDENTIAL STREET CLIMB reached=%s grounded=%s collision=%d position=%s" % [reached, player.is_on_floor(), player.collision_mask, player.global_position])


func test_streamed_neighborhood() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var streamer = load("res://world/WorldStreamer.gd").new()
	streamer._cells_root = Node3D.new()
	streamer._macros_root = Node3D.new()
	host.add_child(streamer._cells_root)
	host.add_child(streamer._macros_root)
	var player = load("res://player/PlayerCourier.tscn").instantiate()
	host.add_child(player)
	player.set_physics_process(false)
	streamer.player = player
	player.global_position = Vector3(0, 0.1, 24)
	var homes := [Vector3i(1, 0, 1), Vector3i(2, 0, 1), Vector3i(3, 0, 1)]
	for cell: Vector3i in homes:
		streamer._ensure_cell(cell)
		var node: Node3D = streamer.built_cells[cell].node
		if node.find_children("HomeEntry*", "Marker3D", true, false).size() < 3:
			errors.append("production stream did not build a residential section at %s" % cell)
	if not errors.is_empty():
		streamer.free()
		host.free()
		return
	var wanted: Dictionary = streamer._wanted_cells(Vector3i(3, 0, 1), 0, 0)
	for cell: Vector3i in homes:
		if not wanted.has(cell):
			errors.append("stream window omits the owning section of a live residential bridge: %s" % cell)
	for x in 4:
		for z in 3:
			for y in range(-1, 2):
				streamer._ensure_cell(Vector3i(x, y, z))
	streamer._ensure_macro(Vector3i.ZERO)
	await physics_frame
	await physics_frame
	root.get_node("GameManager").close_dialogue()
	player.set_physics_process(true)
	for _i in 20:
		await physics_frame
	for point: Vector3 in [Vector3(24, 0, 24), Vector3(48, 0, 24), Vector3(72, 0, 24), Vector3(48, 0, 24), Vector3(24, 0, 24), Vector3(0, 0, 24)]:
		if not await walk_live(player, point):
			break
	player.set_physics_process(false)
	var cell := Vector3i(2, 0, 1)
	var entry: Dictionary = streamer.built_cells[cell]
	var door := (entry.node as Node3D).get_node("HomeDoor01") as Node3D
	door.is_open = true
	door._hinge.rotation.y = 1.0
	var collision_before: Array = []
	for body: CollisionObject3D in entry.node.find_children("*", "CollisionObject3D", true, false):
		collision_before.append(body.get_rid())
	player.global_position = Vector3(-100, 0, 24)
	streamer.low_graphics = true
	streamer._ensure_cell(cell)
	var low_signature := geometry_signature(entry.node)
	streamer.low_graphics = false
	streamer._ensure_cell(cell)
	streamer.low_graphics = true
	streamer._ensure_cell(cell)
	if geometry_signature(entry.node) != low_signature:
		errors.append("residential geometry changed after a low/high/low cycle")
	var collision_after: Array = []
	for body: CollisionObject3D in entry.node.find_children("*", "CollisionObject3D", true, false):
		collision_after.append(body.get_rid())
	if collision_before != collision_after or not is_instance_valid(door) or not door.is_open or not is_equal_approx(door._hinge.rotation.y, 1.0):
		errors.append("residential detail update replaced live collision or door state")
	var plan: Dictionary = entry.get("residential_plan", {})
	if plan.is_empty():
		errors.append("streamed residential cell discarded its composition before LOD refresh")
	else:
		var comparison := Node3D.new()
		host.add_child(comparison)
		var expected: Dictionary = load("res://world/gen/CellBuilder.gd").build_cell(comparison, cell, true, plan, false)
		if int(entry.stats.boxes) != int(expected.stats.boxes):
			errors.append("LOD refresh replaced the residential plan with generic local geometry")
		comparison.free()
	streamer.protected_cells[Vector3i(3, 0, 1)] = true
	streamer._center = Vector3i(20, 0, 20)
	streamer._prune()
	for member: Vector3i in homes:
		if not streamer.built_cells.has(member):
			errors.append("protected residential destination lost a connected section: %s" % member)
	streamer.free()
	host.free()
	await physics_frame
	while root.has_node("ResidentialResourcePreparation"):
		await process_frame


func walk_live(player: CharacterBody3D, destination: Vector3) -> bool:
	player.look_at(Vector3(destination.x, player.global_position.y, destination.z), Vector3.UP)
	Input.action_press("move_forward")
	var reached := false
	for _i in 650:
		await physics_frame
		if Vector2(player.global_position.x - destination.x, player.global_position.z - destination.z).length() < 0.12:
			reached = true
			break
	Input.action_release("move_forward")
	for _i in 5:
		await physics_frame
	var valid: bool = reached and player.is_on_floor() and absf(player.global_position.y - destination.y) < 0.2 and player.collision_mask == 1 and not player.spectator_mode
	if not valid:
		errors.append("normal courier route blocked at %s toward %s" % [player.global_position, destination])
	print("RESIDENTIAL STREAM WALK target=%s position=%s grounded=%s collision=%d reached=%s" % [destination, player.global_position, player.is_on_floor(), player.collision_mask, reached])
	return valid


func geometry_signature(node: Node3D) -> String:
	var hashes: Array[String] = []
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			hashes.append(var_to_bytes(arrays).hex_encode().sha256_text())
	for shape: CollisionShape3D in node.find_children("*", "CollisionShape3D", true, false):
		hashes.append(str(shape.transform) + str(shape.shape.size) if shape.shape is BoxShape3D else str(shape.shape))
	hashes.sort()
	return "|".join(hashes).sha256_text()

func port_route(section: Dictionary, direction: Vector3, reverse: bool = false) -> Array[Vector3]:
	var orientation := Basis(Vector3.UP, section.turns * PI * 0.5)
	var local := orientation.inverse() * direction
	var route: Array[Vector3] = [Vector3.ZERO]
	if local.z < -0.5:
		route.append_array([Vector3(0, 0, -2.45), Vector3(8.7, 0, -2.45), Vector3(8.7, 0, -8.85), Vector3(0, 0, -8.85)])
	else:
		route.append(local * 8.0)
	var origin := Vector3(section.cell) * Vector3(24, 8, 24)
	for i in route.size():
		route[i] = origin + orientation * route[i]
	if reverse:
		route.reverse()
	return route

func walk(courier: CharacterBody3D, target: Vector3, label: String) -> bool:
	courier.floor_snap_length = 0.3
	for tick in 650:
		await physics_frame
		var delta := target - courier.position
		delta.y = 0
		if delta.length() < 0.10:
			if absf(courier.position.y - target.y - 0.925) > 0.20:
				errors.append(label + " wrong floor")
			return true
		if not courier.is_on_floor():
			courier.velocity.y -= 9.8 * courier.get_physics_process_delta_time()
		var velocity := delta.normalized() * 4.0
		courier.velocity.x = velocity.x
		courier.velocity.z = velocity.z
		courier.move_and_slide()
	errors.append(label + " blocked at " + str(courier.position))
	return false
