extends SceneTree
## Реальный игровой мир после оптимизации: локальная галерея и вид квартала.

const SHOTS := [
	["gallery_after_batch", Vector3(24, 1.7, 24), Vector3(48, 3.2, 48)],
	["district_after_batch", Vector3(36, 30, 12), Vector3(64, 6, 64)],
]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	await process_frame
	var player := game.get_node("PlayerCourier") as CharacterBody3D
	player.set_physics_process(false)
	player.get_node("Head/Camera3D/HandSocket").visible = false
	for light in player.find_children("*", "Light3D", true, false):
		light.visible = false
	(game.get_node("HUD") as CanvasLayer).visible = false
	var streamer := game.get_node("WorldStreamer")
	var settled := false
	var deadline := Time.get_ticks_msec() + 90000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if bool(streamer.get("stream_ready")) and (streamer.get("_queue") as Array).is_empty() and (streamer.get("_wall_queue") as Array).is_empty() and (streamer.get("_macro_queue") as Array).is_empty() and not bool(streamer.get("_needs_refresh")):
			settled = true
			break
	streamer.set_process(false)
	var result := 0
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.fov = 72
	if not settled:
		push_error("World did not settle within 90 seconds")
		result = 1
	else:
		for shot: Array in SHOTS:
			camera.position = shot[1]
			camera.look_at(shot[2])
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var out := "res://captures/%s.png" % shot[0]
			if image == null or image.is_empty() or image.save_png(out) != OK:
				push_error("Capture failed: " + out)
				result = 1
			else:
				print("BATCH WORLD SHOT ", ProjectSettings.globalize_path(out), " size=", image.get_size())
	game.queue_free()
	camera.queue_free()
	await process_frame
	await physics_frame
	await process_frame
	print("BATCH WORLD CAPTURES PASS" if result == 0 else "BATCH WORLD CAPTURES FAIL")
	quit(result)
