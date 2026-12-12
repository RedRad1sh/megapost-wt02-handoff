extends SceneTree
## Windowed probe: after the spawn gate opens, how long do side/back sectors stay as shells?
func _initialize() -> void:
	run.call_deferred()

func sector(streamer, courier: Node3D, forward: Vector3) -> Array[int]:
	var counts: Array[int] = [0, 0, 0]
	for cell: Vector3i in streamer.built_cells:
		var point: Vector3 = streamer._Grid.node_pos(cell)
		var offset := point - courier.global_position
		offset.y = 0.0
		if offset.length_squared() > 120.0 * 120.0 or offset.length_squared() < 1.0:
			continue
		if forward.dot(offset.normalized()) < 0.3:
			continue
		if bool(streamer.built_cells[cell].get("complete", false)):
			counts[0] += 1
		else:
			counts[1] += 1
	for cell: Vector3i in streamer._coverage:
		var offset: Vector3 = streamer._Grid.node_pos(cell) - courier.global_position
		offset.y = 0.0
		if offset.length_squared() > 120.0 * 120.0 and offset.length_squared() > 1.0 and forward.dot(offset.normalized()) >= 0.3:
			counts[2] += 1
	return counts

func run() -> void:
	var packed := load("res://world/MainGame.tscn") as PackedScene
	var game := packed.instantiate()
	root.add_child(game)
	var streamer = game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var deadline := Time.get_ticks_msec() + 40000
	while not streamer.stream_ready and Time.get_ticks_msec() < deadline:
		await process_frame
		OS.delay_msec(1)
	if not streamer.stream_ready:
		printerr("DETAIL TIMELINE FAIL startup timeout")
		quit(1)
		return
	courier.set_physics_process(false)
	game.get_node("HUD/RootControl/DialogueModal").visible = false
	game.get_node("HUD/RootControl/LoadingPanel").visible = false
	game.get_node("HUD/RootControl/NotebookModal").visible = false
	var t0 := Time.get_ticks_msec()
	print("DETAIL TIMELINE gate_ms=%d shells=%d complete=%d queue=%d" % [t0, streamer._coverage.size(), streamer.built_cells.size(), streamer._queue.size()])
	var cam: Camera3D = courier.get_node("Head/Camera3D")
	var seq := 0
	var last_print := -1
	var snaps := [1, 3, 7, 15]
	while not streamer._queue.is_empty() and Time.get_ticks_msec() - t0 < 40000:
		await process_frame
		OS.delay_msec(1)
		var sec := (Time.get_ticks_msec() - t0) / 1000
		if snaps.has(sec):
			cam.rotation.y = PI * 0.5
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("user://turn_right_t%d.png" % sec)
			cam.rotation.y = -PI * 0.5
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("user://turn_left_t%d.png" % sec)
			cam.rotation.y = 0.0
			sec = (Time.get_ticks_msec() - t0) / 1000
		if sec != last_print:
			last_print = sec
			var f: Vector3 = -courier.get_node("Head/Camera3D").global_transform.basis.z
			f.y = 0.0
			var a: Array[int] = sector(streamer, courier, f.normalized())
			var b: Array[int] = sector(streamer, courier, Vector3(f.z, 0.0, -f.x).normalized())
			var c: Array[int] = sector(streamer, courier, -f.normalized())
			print("DETAIL TIMELINE t=%ds shells=%d queue=%d fwd[c=%d p=%d s=%d] right[c=%d p=%d s=%d] back[c=%d p=%d s=%d]" % [sec, streamer._coverage.size(), streamer._queue.size(), a[0], a[1], a[2], b[0], b[1], b[2], c[0], c[1], c[2]])
	print("DETAIL TIMELINE done_ms=%d shells=%d queue=%d" % [Time.get_ticks_msec() - t0, streamer._coverage.size(), streamer._queue.size()])
	game.queue_free()
	await process_frame
	quit(0)
