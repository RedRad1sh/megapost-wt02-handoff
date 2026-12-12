extends SceneTree
## Съёмка изменённых моделей в настоящем мире, не отдельный preview.

const SHOTS := [
	{"name": "station", "path": "indoors/ceiling_rib_arch", "camera": Vector3(0, 2.6, 23), "target": Vector3(0, 2.6, 0)},
	{"name": "conveyor", "path": "props/conveyor_belt", "camera": Vector3(1.8, -6.1, 20.2), "target": Vector3(-3.8, -7.0, 21.6)},
	{"name": "chute", "path": "indoors/ghost_drop_chute", "camera": Vector3(1.6, -14.0, 28.0), "target": Vector3(-2.1, -14.7, 28.8)},
	{"name": "pipe", "path": "props/pneumatic_pipe"},
]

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
	var library := load("res://core/MegaMeshLib.gd")
	if settled:
		var instances := game.find_children("*", "MultiMeshInstance3D", true, false)
		for shot in SHOTS:
			var entry: Dictionary = library.entry("res://assets/models/%s.glb" % shot["path"])
			# Трубы в CellBuilder используют MID: снимать их настоящий proxy, не подменять LOD.
			var displayed_mesh: Mesh = entry.get("proxy") if shot["name"] == "pipe" else entry.get("mesh")
			var nearest: MultiMeshInstance3D = null
			var nearest_distance := INF
			var model_center := Vector3.ZERO
			for node: MultiMeshInstance3D in instances:
				if node.multimesh.mesh != displayed_mesh or node.visibility_range_begin > 0.0:
					continue
				for i in node.multimesh.instance_count:
					var transform := node.global_transform * node.multimesh.get_instance_transform(i)
					var center: Vector3 = transform * displayed_mesh.get_aabb().get_center()
					var distance: float = center.distance_squared_to(shot.get("target", Vector3.ZERO))
					if distance < nearest_distance:
						nearest_distance = distance
						nearest = node
						model_center = center
			if nearest == null:
				push_error("Live full-detail model not found: " + shot["path"])
				result = 1
				continue
			camera.position = shot.get("camera", model_center + Vector3(-4.0, 0.6, -5.0))
			camera.look_at(shot.get("target", model_center))
			await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var out := "res://captures/shared_textures_%s.png" % shot["name"]
			if image == null or image.is_empty() or image.save_png(out) != OK:
				push_error("Capture failed: " + out)
				result = 1
			else:
				print("SHARED TEXTURE CAPTURE ", ProjectSettings.globalize_path(out), " model=", shot["path"], " center=", model_center, " camera=", camera.position)
	else:
		push_error("World did not settle within 90 seconds")
		result = 1
	game.queue_free()
	camera.queue_free()
	await process_frame
	await physics_frame
	await process_frame
	print("SHARED TEXTURE CAPTURES PASS" if result == 0 else "SHARED TEXTURE CAPTURES FAIL")
	quit(result)
