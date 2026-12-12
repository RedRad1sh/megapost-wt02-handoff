extends SceneTree
## Кадр станции в действующем мире после полного прогрева очередей.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	await process_frame
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	courier.set_physics_process(false)
	courier.get_node("Head/Camera3D/HandSocket").visible = false
	(game.get_node("HUD") as CanvasLayer).visible = false
	var streamer := game.get_node("WorldStreamer")
	var frames := 0
	while frames < 2400:
		await process_frame
		frames += 1
		if bool(streamer.get("stream_ready")) and (streamer.get("_queue") as Array).is_empty() and (streamer.get("_wall_queue") as Array).is_empty() and (streamer.get("_macro_queue") as Array).is_empty():
			break
	if frames == 2400:
		push_error("Station capture did not settle")
		quit(1)
		return
	streamer.set_process(false)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.fov = 72
	camera.position = Vector3(0, 2.6, 23)
	camera.look_at(Vector3(0, 2.6, 0))
	await process_frame
	await RenderingServer.frame_post_draw
	var out := "res://captures/station_cache_world.png"
	var error := root.get_texture().get_image().save_png(out)
	print("STATION WORLD CAPTURE ", ProjectSettings.globalize_path(out), " result=", error)
	game.queue_free()
	camera.queue_free()
	await process_frame
	await physics_frame
	await process_frame
	quit(0 if error == OK else 1)
