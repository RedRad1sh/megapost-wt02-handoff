extends SceneTree
## Cold start, then turn the actual courier camera without allowing more streaming work.
## The windowed run compares the rendered frame with and without the coverage layer.
const Grid := preload("res://world/gen/WorldGrid.gd")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func capture() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func run() -> void:
	var started := Time.get_ticks_msec()
	var packed := load("res://world/MainGame.tscn") as PackedScene
	if packed == null:
		quit(1)
		return
	var game := packed.instantiate()
	root.add_child(game)
	var s = game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var cover := game.get_node("HUD/RootControl/StartupCover") as ColorRect
	var input_lock_seen := false
	var deadline := started + 15000
	while not s.stream_ready and Time.get_ticks_msec() < deadline:
		await process_frame
		if not s.stream_ready and not courier.is_processing_unhandled_input() and not courier.is_physics_processing():
			input_lock_seen = cover.visible
		OS.delay_msec(1)
	if not s.stream_ready:
		printerr("SPAWN COVER FAIL: spawn timed out")
		quit(1)
		return
	var elapsed := Time.get_ticks_msec() - started
	s.set_process(false)
	check(input_lock_seen and courier.is_physics_processing() and courier.is_processing_unhandled_input() and not cover.visible, "startup cover/controls did not follow readiness")
	courier.set_physics_process(false)
	var origin: Vector3i = s.get_player_cell()
	var wanted: Dictionary = s._wanted_cells(origin, s.H_RADIUS, s.V_RADIUS)
	var missing := 0
	var shell_count := 0
	var air_count := 0
	for cell: Vector3i in wanted:
		var entry: Dictionary = s.built_cells.get(cell, {})
		if entry.get("complete", false):
			check(is_instance_valid(entry.get("node")) and not s._coverage.has(cell), "detailed cell overlaps its shell: %s" % [cell])
		elif not s._coverage.has(cell):
			missing += 1
		elif s._coverage[cell] == null:
			air_count += 1
		else:
			var mesh := s._coverage[cell] as MultiMeshInstance3D
			check(mesh.is_visible_in_tree() and mesh.multimesh.instance_count > 0 and mesh.get_child_count() == 0, "shell lacks geometry or has unintended children: %s" % [cell])
			shell_count += 1
	check(missing == 0 and shell_count > 0 and s._queue.size() > 0, "play opened with a coverage gap or waited for full detail")
	print("SPAWN COVER ms=%d target=%d complete=%d mesh=%d air=%d missing=%d pending_detail=%d startup_detail=%d" % [elapsed, wanted.size(), wanted.size() - s._queue.size(), shell_count, air_count, missing, s._queue.size(), s._startup_detail_built])
	if DisplayServer.get_name() != "headless":
		var camera := courier.get_node("Head/Camera3D") as Camera3D
		check(camera.current, "not testing the active camera")
		var initial_yaw := courier.rotation.y
		for angle: int in [90, -90, 180]:
			courier.rotation.y = initial_yaw + deg_to_rad(angle)
			var with_shell := await capture()
			s._coverage_root.hide()
			var without_shell := await capture()
			s._coverage_root.show()
			var changed := 0
			var samples := 0
			for y in range(0, with_shell.get_height(), 4):
				for x in range(0, with_shell.get_width(), 4):
					var a := with_shell.get_pixel(x, y)
					var b := without_shell.get_pixel(x, y)
					if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.12:
						changed += 1
					samples += 1
			check(changed > samples / 100, "coverage didn't reach the rendered view at yaw %d" % angle)
			print("SPAWN VIEW yaw=%d coverage_changes=%.1f%%" % [angle, 100.0 * changed / samples])
			if "--capture" in OS.get_cmdline_user_args():
				var path := "user://spawn_turn_%d.png" % angle
				check(with_shell.save_png(path) == OK, "capture failed: " + path)
				print(ProjectSettings.globalize_path(path))
	var target: Vector3i = s._queue[0] if not s._queue.is_empty() else Vector3i(1, 0, 0)
	var shell = s._coverage.get(target)
	check(is_instance_valid(shell), "no shell available for the replacement check")
	var start_detail := Time.get_ticks_usec()
	var replaced := false
	while Time.get_ticks_usec() - start_detail < 5000000:
		if s._advance_cell(target, Time.get_ticks_usec() + 2500):
			replaced = true
			break
		check(is_instance_valid(shell) and shell.is_visible_in_tree(), "shell disappeared during a partial detail commit")
		await process_frame
	var detail: Dictionary = s.built_cells.get(target, {})
	check(replaced and detail.get("complete", false) and not detail.get("visuals", []).is_empty() and detail.node.is_visible_in_tree() and not is_instance_valid(shell), "shell was not replaced by the completed visible geometry")
	game.queue_free()
	await process_frame
	if failures.is_empty():
		print("SPAWN COVER PASS")
	else:
		printerr("SPAWN COVER FAIL: " + "; ".join(failures))
	quit(0 if failures.is_empty() else 1)
