extends SceneTree
## Regression: turning the head must reorder unfinished detail toward the active view.
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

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
		printerr("CAMERA PRIORITY FAIL startup timeout")
		quit(1)
		return
	streamer.set_process(false)
	courier.set_physics_process(false)
	streamer._look_ahead = Vector3.ZERO
	streamer._cell_job = null
	var wanted: Dictionary = streamer._wanted_cells(streamer.get_player_cell(), streamer.H_RADIUS, streamer.V_RADIUS)
	var queue: Array[Vector3i] = []
	for cell in wanted.keys():
		queue.append(cell)
	streamer._queue = queue
	streamer._prioritize_cells()
	var forward_head: Vector3i = streamer._queue[0]
	courier.rotation.y += PI
	streamer._prioritize_cells()
	var reverse_head: Vector3i = streamer._queue[0]
	check(forward_head != reverse_head, "camera turn did not change the detail admission order")
	var changed := 0
	for i in range(mini(24, streamer._queue.size())):
		if streamer._queue[i] != forward_head:
			changed += 1
	check(changed >= 12, "camera turn changed only the queue head")
	print("CAMERA PRIORITY forward=%s reverse=%s reordered=%d pending=%d" % [forward_head, reverse_head, changed, streamer._queue.size()])
	game.queue_free()
	await process_frame
	print("CAMERA PRIORITY PASS" if failures.is_empty() else "CAMERA PRIORITY FAIL: " + "; ".join(failures))
	quit(0 if failures.is_empty() else 1)
