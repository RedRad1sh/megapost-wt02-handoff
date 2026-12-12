extends SceneTree
## Проверка уникальных runtime-мегаструктур: присутствие, мировые координаты, отсутствие дублей.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	for i in 30:
		await process_frame
	var streamer := game.get_node("WorldStreamer")
	var horizon := streamer.get_node_or_null("UniqueMegastructures")
	var errors: Array[String] = []
	if horizon == null:
		errors.append("unique horizon missing")
	else:
		if horizon.get_child_count() != 2:
			errors.append("expected exactly two unique megastructures")
		var hive := horizon.get_node_or_null("HiveAbyssUnique")
		var gate := horizon.get_node_or_null("CleftGateUnique")
		if hive == null or gate == null:
			errors.append("unique node missing")
		else:
			if hive.global_position.distance_to(Vector3(-1650, -95, -2350)) > 0.01:
				errors.append("hive moved from world coordinate")
			if gate.global_position.distance_to(Vector3(2050, -100, -1850)) > 0.01:
				errors.append("gate moved from world coordinate")
	var hud := game.get_node_or_null("HUD") as CanvasLayer
	if hud:
		hud.visible = false
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	courier.set_physics_process(false)
	courier.get_node("Head/Camera3D/HandSocket").visible = false
	var camera := Camera3D.new()
	camera.far = 8000
	camera.fov = 74
	root.add_child(camera)
	camera.current = true
	camera.position = Vector3(-1480, 250, -1730)
	camera.look_at(Vector3(-1404, 1148, -2350), Vector3.UP)
	if OS.get_cmdline_user_args().size() > 1 and OS.get_cmdline_user_args()[1] == "gate":
		camera.position = Vector3(1760, 235, -1310)
		camera.look_at(Vector3(1966, 1154, -1850), Vector3.UP)
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var out: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://unique_hive.png"
	root.get_texture().get_image().save_png(out)
	print("UNIQUE HORIZON PASS" if errors.is_empty() else "UNIQUE HORIZON FAIL: %s" % str(errors))
	print("UNIQUE PREVIEW ", out)
	quit(0 if errors.is_empty() else 1)
