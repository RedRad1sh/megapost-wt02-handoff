extends SceneTree
## Старт низкого профиля и фактическое отсутствие SSAO/теней; дальний слой не блокирует игру.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if OS.get_cmdline_user_args().has("--profile-only"):
		load("res://core/GraphicsProfile.gd").apply("low", self)
		var valid := root.msaa_3d == Viewport.MSAA_2X and root.screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED and is_equal_approx(root.scaling_3d_scale, 0.75)
		print("LOW AA PASS" if valid else "LOW AA FAIL: compatibility requires supported MSAA")
		quit(0 if valid else 1)
		return
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	for i in 8:
		await process_frame
	var errors: Array[String] = []
	if absf(root.scaling_3d_scale - 0.75) > 0.001:
		errors.append("low profile must render 3D at 75 percent")
	if root.msaa_3d != Viewport.MSAA_2X or root.screen_space_aa != Viewport.SCREEN_SPACE_AA_DISABLED:
		errors.append("low profile must enable supported MSAA 2x")
	var env := (game.get_node("WorldEnvironment") as WorldEnvironment).environment
	if env.ssao_enabled or env.volumetric_fog_enabled:
		errors.append("heavy screen effects enabled in low profile")
	if (game.get_node("DirectionalLight3D") as DirectionalLight3D).shadow_enabled:
		errors.append("shadows enabled in low profile")
	var streamer := game.get_node("WorldStreamer")
	if not bool(streamer.get("low_graphics")):
		errors.append("streamer did not receive low profile")
	# The skyline is built behind the startup cover, so wait for the spawn gate rather than a fixed frame count.
	var gate_deadline := Time.get_ticks_msec() + 30000
	while not bool(streamer.get("stream_ready")) and Time.get_ticks_msec() < gate_deadline:
		await process_frame
	for i in 35:
		await process_frame
	var unique := streamer.get_node_or_null("UniqueMegastructures") as Node3D
	if unique == null or unique.get_node_or_null("PostalDistricts") == null:
		errors.append("unique horizon missing PostalDistricts skyline stream")
	else:
		for expected_name in ["HiveAbyssUnique", "CleftGateUnique"]:
			var unique_root := unique.get_node_or_null(expected_name) as Node3D
			var geom_count := 0
			if unique_root != null:
				geom_count = unique_root.find_children("*", "MeshInstance3D", true, false).size() + unique_root.find_children("*", "MultiMeshInstance3D", true, false).size()
			if unique_root == null or geom_count < 1:
				errors.append("unique horizon missing complex " + expected_name)
	if unique and (not unique.find_children("", "WorldEnvironment", true, false).is_empty() or not unique.find_children("", "DirectionalLight3D", true, false).is_empty()):
		errors.append("preview lighting leaked into the live world")
	var frame_times: Array[float] = []
	for i in 100:
		var start := Time.get_ticks_usec()
		await process_frame
		frame_times.append(float(Time.get_ticks_usec() - start) / 1000.0)
	frame_times.sort()
	var p95: float = frame_times[int(frame_times.size() * 0.95)]
	var worst: float = frame_times.back()
	print("FRAME BUDGET p95=%.1f ms worst=%.1f ms" % [p95, worst])
	if p95 > 100.0:
		errors.append("streamer p95 frame exceeds 100 ms")
	streamer.set_process(false)
	game.queue_free()
	await process_frame
	await physics_frame
	await process_frame
	print("LOW GRAPHICS PASS" if errors.is_empty() else "LOW GRAPHICS FAIL: %s" % str(errors))
	quit(0 if errors.is_empty() else 1)
