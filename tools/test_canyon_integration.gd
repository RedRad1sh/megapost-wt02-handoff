extends SceneTree
## Maintenance canyon inside MainGame: reservation, streaming and a walkable approach from the backbone.
const District := preload("res://world/districts/maintenance_canyon/CanyonDistrict.gd")
const Canyon := preload("res://world/districts/maintenance_canyon/PostalCanyon.gd")
const Grid := preload("res://world/gen/WorldGrid.gd")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func settle(streamer, canyon, focus: Vector3, limit_ms: int) -> Dictionary:
	var start := Time.get_ticks_msec()
	var worst := 0.0
	var times: Array[float] = []
	var frames := 0
	while Time.get_ticks_msec() - start < limit_ms:
		var t := Time.get_ticks_usec()
		await process_frame
		frames += 1
		var ms := float(Time.get_ticks_usec() - t) / 1000.0
		times.append(ms)
		worst = maxf(worst, ms)
		# A teleport needs a few frames before the streamer re-centres its queues.
		if frames > 10 and streamer.is_settled() and canyon.is_settled_at(focus):
			break
	await physics_frame
	await physics_frame
	times.sort()
	return {"ms": Time.get_ticks_msec() - start, "worst": worst, "p95": times[int(times.size() * 0.95)] if not times.is_empty() else 0.0}

func floor_at(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, p + Vector3.DOWN * 1.5))
	return not hit.is_empty()

func walk(space: PhysicsDirectSpaceState3D, route: Array[Vector3], label: String) -> void:
	for i in route.size():
		check(floor_at(space, route[i]), "%s: no floor at %s" % [label, route[i]])
		if i > 0:
			# Sample the leg every 2 m for floor, and at chest height for walls.
			var a: Vector3 = route[i - 1]
			var b: Vector3 = route[i]
			var steps := maxi(1, ceili(a.distance_to(b) / 2.0))
			for s in range(1, steps):
				var p := a.lerp(b, float(s) / steps)
				check(floor_at(space, p), "%s: gap in floor at %s" % [label, p])
			var blocked := space.intersect_ray(PhysicsRayQueryParameters3D.create(a + Vector3.UP * 1.3, b + Vector3.UP * 1.3))
			check(blocked.is_empty(), "%s: %s -> %s blocked at %s" % [label, a, b, blocked.get("position", "")])

func run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var streamer = game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var deadline := Time.get_ticks_msec() + 40000
	while not streamer.stream_ready and Time.get_ticks_msec() < deadline:
		await process_frame
	check(streamer.stream_ready, "startup gate never opened")
	courier.set_physics_process(false)
	var canyon = streamer.get_node_or_null("MaintenanceCanyon")
	check(canyon != null, "streamer has no MaintenanceCanyon")
	if canyon == null:
		_finish(game)
		return
	var space := courier.get_world_3d().direct_space_state
	var o := District.origin()
	var near_node := Grid.node_pos(Vector3i(4 * District.COLUMN, District.TIER, 4 * District.ROW))
	var far_node := Grid.node_pos(Vector3i(4 * District.COLUMN, District.TIER, 4 * District.ROW + 16))
	var lane_x := o.x - Canyon.LANE
	var stand := Vector3.UP * 1.2

	courier.global_position = near_node + stand
	var near_timing: Dictionary = await settle(streamer, canyon, courier.global_position, 60000)
	check(canyon.has_section(0) and canyon.has_section(1), "near sections did not stream in")
	var near_route: Array[Vector3] = [
		near_node + Vector3(6.0, 0, 0),
		Vector3(lane_x, near_node.y, near_node.z),
		Vector3(lane_x, near_node.y, o.z - 4.0),
		Vector3(lane_x, near_node.y, o.z + 4.0),
		Vector3(lane_x, near_node.y, o.z + Canyon.LENGTH * 2.0 - 4.0),
	]
	walk(space, near_route, "near approach")
	# Level-0 bridge of section 0 crosses to the right gallery.
	var bridge: Dictionary = Canyon.plan(Grid.WORLD_SEED, 0).bridges[2]
	var bz: float = o.z + float(bridge.z)
	walk(space, [Vector3(lane_x, o.y, bz), Vector3(o.x + Canyon.LANE, o.y, bz)] as Array[Vector3], "level-0 bridge")

	var leaked_cells := 0
	for cell: Vector3i in streamer.built_cells:
		if District.reserves_cell(cell):
			leaked_cells += 1
	var leaked_macros := 0
	for m: Vector3i in streamer.built_macros:
		if District.reserves_macro(m):
			leaked_macros += 1
	check(leaked_cells == 0, "%d ordinary cells built inside the canyon" % leaked_cells)
	check(leaked_macros == 0, "%d macroblocks built inside the canyon" % leaked_macros)

	courier.global_position = far_node + stand
	var far_timing: Dictionary = await settle(streamer, canyon, courier.global_position, 60000)
	check(canyon.has_section(District.SECTIONS - 1), "far section did not stream in")
	check(not canyon.has_section(0), "section 0 was not unloaded after leaving")
	var far_route: Array[Vector3] = [
		far_node + Vector3(6.0, 0, 0),
		Vector3(lane_x, far_node.y, far_node.z),
		Vector3(lane_x, far_node.y, o.z + District.SECTIONS * Canyon.LENGTH + 4.0),
		Vector3(lane_x, far_node.y, o.z + District.SECTIONS * Canyon.LENGTH - 20.0),
	]
	walk(space, far_route, "far approach")

	# Teleport straight into an unloaded section: collision must exist on the next query.
	courier.global_position = Vector3(lane_x, o.y, o.z + 3.5 * Canyon.LENGTH) + stand
	streamer._resolve_player()
	await physics_frame
	await physics_frame
	check(floor_at(space, Vector3(lane_x, o.y, o.z + 3.5 * Canyon.LENGTH)), "teleport into canyon landed without floor")

	print("CANYON STREAM near settle=%dms p95=%.1f worst=%.1f | far settle=%dms p95=%.1f worst=%.1f | sections=%d" % [
		near_timing.ms, near_timing.p95, near_timing.worst, far_timing.ms, far_timing.p95, far_timing.worst, canyon.section_count()])
	_finish(game)

func _finish(game: Node) -> void:
	game.queue_free()
	await process_frame
	print("CANYON INTEGRATION PASS" if failures.is_empty() else "CANYON INTEGRATION FAIL: " + "; ".join(failures))
	quit(0 if failures.is_empty() else 1)
