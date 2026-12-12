extends SceneTree
## Windowed turn probe: keep movement still, turn the courier, and measure visible-sector completion.
const Grid := preload("res://world/gen/WorldGrid.gd")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func visible_sector(streamer, courier: Node3D) -> Dictionary:
	var forward: Vector3 = -courier.get_node("Head/Camera3D").global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var complete := 0
	var incomplete := 0
	var near_complete := 0
	for cell in streamer.built_cells:
		var point: Vector3 = Grid.node_pos(cell)
		var offset := point - courier.global_position
		offset.y = 0.0
		if offset.length_squared() > 90.0 * 90.0 or offset.length_squared() < 1.0:
			continue
		if forward.dot(offset.normalized()) < 0.25:
			continue
		if bool(streamer.built_cells[cell].get("complete", false)):
			complete += 1
		else:
			incomplete += 1
	for cell in streamer._coverage:
		var point := Vector3(cell.x * 24.0, cell.y * 8.0, cell.z * 24.0)
		var offset := point - courier.global_position
		offset.y = 0.0
		if offset.length_squared() < 90.0 * 90.0 and offset.length_squared() > 1.0 and forward.dot(offset.normalized()) >= 0.25:
			near_complete += 1
	return {"complete": complete, "partial": incomplete, "shell": near_complete}

func run() -> void:
	var packed := load("res://world/MainGame.tscn") as PackedScene
	var game := packed.instantiate()
	root.add_child(game)
	var streamer = game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var deadline := Time.get_ticks_msec() + 15000
	while not streamer.stream_ready and Time.get_ticks_msec() < deadline:
		await process_frame
		OS.delay_msec(1)
	if not streamer.stream_ready:
		printerr("TURN STREAM FAIL startup timeout")
		quit(1)
		return
	courier.set_physics_process(false)
	var initial := visible_sector(streamer, courier)
	var initial_queue: int = streamer._queue.size()
	for yaw in [90, -90, 180]:
		courier.rotation.y += deg_to_rad(yaw)
		var start := Time.get_ticks_usec()
		var first := Vector3i.ZERO
		for frame in 90:
			await process_frame
			if frame == 0 and not streamer._queue.is_empty():
				first = streamer._queue[0]
			OS.delay_msec(1)
		var sector := visible_sector(streamer, courier)
		print("TURN yaw=%d first=%s sector_complete=%d sector_partial=%d shell=%d queue=%d ms=%.1f" % [yaw, first, sector.complete, sector.partial, sector.shell, streamer._queue.size(), float(Time.get_ticks_usec() - start) / 1000.0])
		check(sector.complete + sector.shell > 0, "turn %d had no visible sector coverage" % yaw)
	print("TURN STREAM initial_complete=%d initial_queue=%d" % [initial.complete, initial_queue])
	game.queue_free()
	await process_frame
	print("TURN STREAM PASS" if failures.is_empty() else "TURN STREAM FAIL: " + "; ".join(failures))
	quit(0 if failures.is_empty() else 1)
