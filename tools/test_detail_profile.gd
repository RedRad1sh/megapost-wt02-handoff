extends SceneTree

const Grid := preload("res://world/gen/WorldGrid.gd")
var failures: Array[String] = []
var Streamer: GDScript


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _build(low: bool, player_position: Vector3) -> Dictionary:
	var host := Node3D.new()
	root.add_child(host)
	var streamer = Streamer.new()
	streamer.low_graphics = low
	streamer.player = Node3D.new()
	host.add_child(streamer.player)
	streamer.player.position = player_position
	streamer._cells_root = Node3D.new()
	host.add_child(streamer._cells_root)
	streamer._ensure_cell(Vector3i(1, 0, 1))
	var stats: Dictionary = streamer.built_cells[Vector3i(1, 0, 1)]["stats"]
	streamer.free()
	host.free()
	return stats


func _vertices(node: Node3D) -> int:
	var total := 0
	for child in node.find_children("*", "MeshInstance3D", true, false):
		if child.mesh is ArrayMesh:
			for surface in child.mesh.get_surface_count():
				total += child.mesh.surface_get_array_len(surface)
	return total


func _architecture(low: bool, player_position: Vector3) -> Dictionary:
	var streamer = Streamer.new()
	streamer.low_graphics = low
	var host := Node3D.new()
	root.add_child(host)
	streamer.player = Node3D.new()
	host.add_child(streamer.player)
	streamer.player.position = player_position
	var shell := Node3D.new()
	host.add_child(shell)
	streamer._build_solid_macro_shell(shell, Vector3i.ZERO, 0.0, 0.0, 0.0, Vector3(Grid.MACRO_SIZE) * Grid.CELL_SIZE)
	var wall := Node3D.new()
	host.add_child(wall)
	streamer._build_wall([host, wall, 1234, Vector2(72, 48), Vector3i.ZERO])
	while not streamer._wall_queue.is_empty():
		streamer._build_wall(streamer._wall_queue.pop_front())
	var far_wall := Node3D.new()
	far_wall.position = Vector3(0, 0, 90)
	host.add_child(far_wall)
	streamer._build_wall([host, far_wall, 1234, Vector2(72, 48), Vector3i.ZERO])
	while not streamer._wall_queue.is_empty():
		streamer._build_wall(streamer._wall_queue.pop_front())
	var result := {"shell": _vertices(shell), "wall": _vertices(wall), "far_wall": _vertices(far_wall)}
	streamer.free()
	host.free()
	return result


func _collision_state(node: Node3D) -> Array:
	var result: Array = []
	for body: CollisionObject3D in node.find_children("*", "CollisionObject3D", true, false):
		result.append(body.get_rid())
	for shape: CollisionShape3D in node.find_children("*", "CollisionShape3D", true, false):
		result.append([shape.global_transform, shape.shape.size if shape.shape is BoxShape3D else null])
	return result


func _drain_existing(streamer) -> void:
	for _i in 256:
		streamer._process(0.016)
		if streamer._queue.is_empty() and streamer._macro_queue.is_empty() and streamer._wall_queue.is_empty() and streamer._cell_job == null:
			return
	_check(false, "existing detail updates did not settle")


func _cell_lifecycle(full_boxes: int) -> void:
	var host := Node3D.new()
	root.add_child(host)
	var streamer = Streamer.new()
	streamer.player = Node3D.new()
	host.add_child(streamer.player)
	streamer._cells_root = Node3D.new()
	host.add_child(streamer._cells_root)
	streamer._unique_root = Node3D.new()
	host.add_child(streamer._unique_root)
	streamer.stream_ready = true
	var cell := Vector3i(1, 0, 1)
	streamer.protected_cells[cell] = true
	var far := Vector3(-24.5, 1, 24)
	var near := Vector3(-23.5, 1, 24)
	_check(streamer.cell_for_position(far) == streamer.cell_for_position(near), "approach fixture crossed a streaming cell boundary")
	streamer.player.position = far
	streamer._center = streamer.cell_for_position(far)
	streamer._ensure_cell(cell)
	var entry: Dictionary = streamer.built_cells[cell]
	var original := entry["node"] as Node3D
	var ladder_id := (entry["ladders"][0] as Node).get_instance_id()
	var door := original.get_node("HomeDoor01") as Node3D
	door.is_open = true
	door._hinge.rotation.y = 1.0
	var door_id := door.get_instance_id()
	var before := _collision_state(original)
	var far_vertices := _vertices(original)
	var far_boxes: int = entry["stats"]["boxes"]
	streamer.player.position = near
	streamer._process(0.016)
	_drain_existing(streamer)
	_check(int(streamer.built_cells[cell]["stats"]["boxes"]) == full_boxes, "already-built distant cell did not upgrade within the same streaming cell")
	_check(_vertices(original) > far_vertices + 50000, "approach changed counters but not the residential meshes")
	streamer.player.position = far
	streamer._process(0.016)
	_drain_existing(streamer)
	_check(int(streamer.built_cells[cell]["stats"]["boxes"]) == full_boxes, "detail flickered at the entry threshold")
	streamer.player.position = far - Vector3(7.0, 0.0, 0.0)
	streamer._process(0.016)
	_drain_existing(streamer)
	_check(int(streamer.built_cells[cell]["stats"]["boxes"]) == far_boxes, "cell retained full microgeometry after moving away")
	_check(_vertices(original) == far_vertices, "departure left stale microgeometry in the live cell")
	for low in [false, true, false, true]:
		streamer.set_graphics_low(low)
		_drain_existing(streamer)
		var expected := far_boxes if low else full_boxes
		_check(int(streamer.built_cells[cell]["stats"]["boxes"]) == expected, "profile switch did not update an existing cell: low=%s" % low)
	entry = streamer.built_cells[cell]
	_check(entry["node"] == original and is_instance_valid(original), "detail refresh replaced the live cell")
	_check((entry["ladders"][0] as Node).get_instance_id() == ladder_id, "detail refresh replaced the live ladder")
	_check(is_instance_valid(door) and door.get_instance_id() == door_id and door.is_open and is_equal_approx(door._hinge.rotation.y, 1.0), "detail refresh reset the open residential door")
	_check(_collision_state(entry["node"]) == before, "detail refresh replaced or moved live collision bodies")
	print("DETAIL LIFECYCLE cell=%s full=%d far=%d" % [cell, full_boxes, far_boxes])
	streamer.free()
	host.free()


func _streamed_wall() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var streamer = Streamer.new()
	streamer.player = Node3D.new()
	host.add_child(streamer.player)
	streamer.player.position = Vector3(0, 1, 12)
	streamer._center = streamer.cell_for_position(streamer.player.position)
	streamer.stream_ready = true
	var wall := Node3D.new()
	host.add_child(wall)
	streamer._wall_queue.append([host, wall, 1234, Vector2(72, 48), Vector3i.ZERO])
	for _i in 256:
		streamer._process(0.016)
		if streamer._wall_queue.is_empty():
			break
	_check(streamer._wall_queue.is_empty(), "streamed near facade did not finish")
	var reference := Node3D.new()
	host.add_child(reference)
	load("res://world/gen/MegaFacade.gd").build(reference, Vector3.ZERO, 1234, Vector2(72, 48), 1.0, Grid.district(Vector3i.ZERO), true, true, false)
	_check(_vertices(wall) == _vertices(reference), "streamed facade differs from the full generated facade")
	_check(streamer._slowest_work_ms < 100.0, "one streamed facade step exceeded 100 ms: %.1f" % streamer._slowest_work_ms)
	print("DETAIL WALL STREAM worst_step=%.1f ms" % streamer._slowest_work_ms)
	streamer.free()
	host.free()


func _macro_lifecycle(m: Vector3i) -> void:
	var host := Node3D.new()
	root.add_child(host)
	var streamer = Streamer.new()
	streamer.player = Node3D.new()
	host.add_child(streamer.player)
	streamer._cells_root = Node3D.new()
	host.add_child(streamer._cells_root)
	streamer._macros_root = Node3D.new()
	host.add_child(streamer._macros_root)
	streamer._unique_root = Node3D.new()
	host.add_child(streamer._unique_root)
	streamer.stream_ready = true
	var origin := Vector3(m * Grid.MACRO_SIZE) * Grid.CELL_SIZE
	var well := Grid.district(m * Grid.MACRO_SIZE) == Grid.DISTRICT_WELL
	var far := origin + (Vector3(-42.5, 1, 48) if well else Vector3(-16.5, 1, 48))
	var near := far + Vector3.RIGHT
	streamer.player.position = far
	streamer._center = streamer.cell_for_position(far)
	streamer._ensure_macro(m)
	_drain_existing(streamer)
	var original := streamer.built_macros[m] as Node3D
	var far_vertices := _vertices(original)
	streamer.player.position = near
	_drain_existing(streamer)
	var near_vertices := _vertices(original)
	_check(near_vertices > far_vertices, "already-built macro did not upgrade on approach: %s" % m)
	streamer.player.position = far
	_drain_existing(streamer)
	_check(_vertices(original) == far_vertices, "macro kept full microgeometry after departure: %s" % m)
	var high_vertices := 0
	for low in [false, true, false, true]:
		streamer.set_graphics_low(low)
		_drain_existing(streamer)
		var vertices := _vertices(original)
		if low:
			_check(vertices == far_vertices, "low profile left full macro or well walls: %s" % m)
		else:
			_check(vertices >= near_vertices, "high profile lost nearby macro or well detail: %s" % m)
			if high_vertices > 0:
				_check(vertices == high_vertices, "high macro detail depends on construction history: %s" % m)
			high_vertices = vertices
	if well:
		for start_low in [false, true]:
			streamer.built_macros.erase(m)
			original.free()
			streamer.set_graphics_low(start_low)
			streamer._ensure_macro(m)
			original = streamer.built_macros[m]
			streamer.set_graphics_low(not start_low)
			streamer._process(0.016)
			_check(not streamer._wall_queue.is_empty(), "profile interruption fixture finished all walls in one step")
			streamer.set_graphics_low(start_low)
			_drain_existing(streamer)
			_check(_vertices(original) == (far_vertices if start_low else high_vertices), "interrupted F2 sequence left mixed well walls: initial_low=%s" % start_low)
	_check(streamer.built_macros[m] == original, "detail update replaced the macro root")
	_check(original.find_children("*", "CollisionObject3D", true, false).is_empty(), "macro detail refresh introduced collision")
	print("DETAIL MACRO LIFECYCLE macro=%s district=%s near=%d far=%d" % [m, Grid.district(m * Grid.MACRO_SIZE), near_vertices, far_vertices])
	streamer.free()
	host.free()


func _run() -> void:
	Streamer = load("res://world/WorldStreamer.gd")
	var at_building := Grid.node_pos(Vector3i(1, 0, 1)) + Vector3.UP
	var nearby_low := _build(true, at_building)
	var nearby_high := _build(false, at_building)
	var distant_low := _build(true, Vector3(-192, 1, -192))
	_check(nearby_low == nearby_high, "nearby low profile removed building detail")
	_check(int(nearby_high["boxes"]) > 2000, "residential fixture lost its full galleries")
	_check(int(distant_low["boxes"]) > 402, "distant low profile reverted to the coarse residential fixture")
	_check(int(distant_low["boxes"]) < int(nearby_high["boxes"]), "distant low profile retained all microgeometry")
	_check(distant_low["shapes"] == nearby_high["shapes"], "distant LOD changed collision count")
	_cell_lifecycle(int(nearby_high["boxes"]))
	var low_architecture := _architecture(true, Vector3(-192, 1, -192))
	var high_architecture := _architecture(false, Vector3(-192, 1, -192))
	var nearby_architecture := _architecture(true, Vector3(48, 1, 12))
	_check(nearby_architecture["shell"] == high_architecture["shell"] and nearby_architecture["wall"] == high_architecture["wall"], "nearby macro shell or wall lost full microgeometry in low profile")
	_check(nearby_architecture["far_wall"] == low_architecture["far_wall"], "distant wall received full microgeometry merely because its macro was nearby")
	_streamed_wall()
	_macro_lifecycle(Vector3i.ZERO)
	var well_found := false
	for x in range(-2, 3):
		for z in range(-2, 3):
			var macro := Vector3i(x, 0, z)
			if not well_found and Grid.district(macro * Grid.MACRO_SIZE) == Grid.DISTRICT_WELL:
				_macro_lifecycle(macro)
				well_found = true
	_check(well_found, "no well macro fixture found")
	_check(int(low_architecture["shell"]) > 15000, "low macro shell lost its recessed windows")
	_check(int(low_architecture["shell"]) < int(high_architecture["shell"]), "low macro shell retained full microgeometry")
	_check(int(low_architecture["wall"]) > 3600, "low wall lost its generated facade modules")
	_check(int(low_architecture["wall"]) < int(high_architecture["wall"]), "low wall retained full microgeometry")
	print("DETAIL PROFILE COUNTS near=%d far=%d shell=%s/%s wall=%s/%s" % [nearby_low["boxes"], distant_low["boxes"], low_architecture["shell"], high_architecture["shell"], low_architecture["wall"], high_architecture["wall"]])
	print("DETAIL PROFILE PASS" if failures.is_empty() else "DETAIL PROFILE FAIL: " + "; ".join(failures))
	quit(0 if failures.is_empty() else 1)
