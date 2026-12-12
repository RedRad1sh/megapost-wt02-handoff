extends SceneTree
## Два ракурса действующего мира после оптимизации загрузки материалов моделей.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	await process_frame
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	courier.set_physics_process(false)
	courier.get_node("Head/Camera3D/HandSocket").visible = false
	for light in courier.find_children("*", "Light3D", true, false):
		light.visible = false
	(game.get_node("HUD") as CanvasLayer).visible = false
	var streamer := game.get_node("WorldStreamer")
	var settled := false
	for frame in 2400:
		await process_frame
		if bool(streamer.get("stream_ready")) and (streamer.get("_queue") as Array).is_empty() and (streamer.get("_wall_queue") as Array).is_empty() and (streamer.get("_macro_queue") as Array).is_empty():
			settled = true
			break
	streamer.set_process(false)
	var result := 0
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.fov = 72
	if settled:
		for shot in [
			["station", Vector3(0, 2.6, 23), Vector3(0, 2.6, 0)],
			["ladder", Vector3(4.2, 3.0, 13), Vector3(8, 4.5, 8)],
		]:
			camera.position = shot[1]
			camera.look_at(shot[2])
			await process_frame
			await RenderingServer.frame_post_draw
			var out := "res://captures/model_loading_%s.png" % shot[0]
			var image := root.get_texture().get_image()
			if image == null or image.is_empty():
				push_error("Empty capture")
				result = 1
				break
			var error := image.save_png(out)
			print("MODEL LOADING CAPTURE ", ProjectSettings.globalize_path(out), " result=", error)
			if error != OK:
				result = 1
	else:
		push_error("World did not settle before capture")
		result = 1
	game.queue_free()
	camera.queue_free()
	await process_frame
	await physics_frame
	await process_frame
	quit(result)
