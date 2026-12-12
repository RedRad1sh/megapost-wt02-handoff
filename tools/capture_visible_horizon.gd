extends SceneTree

const CONTRAST_THRESHOLD := 0.06
const SAMPLE_RATIO_THRESHOLD := 0.02
const REGION_HALF_SIZE := 80
const SAMPLE_STEP := 4
const CAPTURE_DIR := "res://captures"

var game: Node3D
var courier: CharacterBody3D
var streamer: Node
var camera: Camera3D

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Horizon capture requires a windowed renderer")
		quit(1)
		return
	game = load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	courier = game.get_node("PlayerCourier") as CharacterBody3D
	streamer = game.get_node("WorldStreamer")
	courier.set_physics_process(false)
	camera = courier.get_node("Head/Camera3D") as Camera3D
	var shots := [
		["horizon_ground_view", Vector3(0, 1.15, 4.5), Vector3(0, 85, -320), false, "DistantHorizon"],
		["horizon_spectator_overview", Vector3(0, 75, 0), Vector3(0, 85, -320), true, "DistantHorizon"],
		["unique_hive_visible", Vector3(-1480, 250, -1730), Vector3(-1404, 1148, -2350), true, "UniqueMegastructures/HiveAbyssUnique"],
		["unique_gate_visible", Vector3(1760, 235, -1310), Vector3(1966, 1154, -1850), true, "UniqueMegastructures/CleftGateUnique"],
	]
	if OS.get_cmdline_user_args().has("--ground-only"):
		shots.resize(1)
	var passed := true
	for shot in shots:
		if not await _capture(shot[0], shot[1], shot[2], shot[3], shot[4]):
			passed = false
	game.queue_free()
	await process_frame
	print("VISIBLE HORIZON CAPTURE PASS" if passed else "VISIBLE HORIZON CAPTURE FAIL")
	quit(0 if passed else 1)

func _settle_stream() -> bool:
	var deadline := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		await RenderingServer.frame_post_draw
		var expected_center: Vector3i = streamer.cell_for_position(courier.global_position)
		if bool(streamer.get("stream_ready")) and streamer.get("_center") == expected_center and not bool(streamer.get("_needs_refresh")) and (streamer.get("_queue") as Array).is_empty() and (streamer.get("_macro_queue") as Array).is_empty() and (streamer.get("_wall_queue") as Array).is_empty():
			return true
	push_error("World did not settle before capture")
	return false

func _capture(shot_name: String, player_position: Vector3, target: Vector3, spectator: bool, target_path: String) -> bool:
	courier.set_spectator_mode(spectator)
	courier.global_position = player_position
	camera.look_at(target, Vector3.UP)
	if not await _settle_stream():
		return false
	game.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var target_node := streamer.get_node(target_path) as Node3D
	target_node.visible = false
	await process_frame
	await RenderingServer.frame_post_draw
	var baseline := root.get_texture().get_image()
	target_node.visible = true
	if OS.get_cmdline_user_args().has("--diagnose"):
		await _diagnose_ground(image, baseline, target_node, target)
	game.process_mode = Node.PROCESS_MODE_INHERIT
	if image == null or image.is_empty() or baseline == null or baseline.is_empty():
		push_error("Empty rendered image: " + shot_name)
		return false
	var path := "%s/%s.png" % [CAPTURE_DIR, shot_name]
	var result := image.save_png(path)
	var samples := _sample_contrast(image, baseline, camera.unproject_position(target))
	print("CAPTURE %s player=%s camera=%s spectator=%s fov=%.1f size=%dx%d samples=%d result=%d" % [shot_name, str(courier.global_position), str(camera.global_position), str(courier.spectator_mode), camera.fov, image.get_width(), image.get_height(), samples, result])
	return result == OK and samples > 0

func _diagnose_ground(image: Image, baseline: Image, target_node: Node3D, target: Vector3) -> void:
	var full_hits := 0
	for y in range(0, image.get_height(), SAMPLE_STEP):
		for x in range(0, image.get_width(), SAMPLE_STEP):
			var delta: Color = image.get_pixel(x, y) - baseline.get_pixel(x, y)
			if absf(delta.r) + absf(delta.g) + absf(delta.b) > CONTRAST_THRESHOLD:
				full_hits += 1
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, target)
	ray.exclude = [courier.get_rid()]
	var hit := courier.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		print("GROUND RAY collider=%s point=%s" % [str(hit.collider.get_path()), str(hit.position)])
	else:
		print("GROUND RAY no collision")
	var cells := streamer.get_node("Cells") as Node3D
	var macros := streamer.get_node("Macroblocks") as Node3D
	var cells_visible := cells.visible
	var macros_visible := macros.visible
	for hidden_layer in [cells, macros]:
		hidden_layer.visible = false
		await process_frame
		await RenderingServer.frame_post_draw
		var layer_image := root.get_texture().get_image()
		target_node.visible = false
		await process_frame
		await RenderingServer.frame_post_draw
		var layer_baseline := root.get_texture().get_image()
		target_node.visible = true
		hidden_layer.visible = true
		print("GROUND LAYER hidden=%s roi_hits=%d" % [hidden_layer.name, _sample_contrast(layer_image, layer_baseline, camera.unproject_position(target))])
	cells.visible = false
	macros.visible = false
	await process_frame
	await RenderingServer.frame_post_draw
	var isolated := root.get_texture().get_image()
	target_node.visible = false
	await process_frame
	await RenderingServer.frame_post_draw
	var isolated_baseline := root.get_texture().get_image()
	target_node.visible = true
	cells.visible = cells_visible
	macros.visible = macros_visible
	print("GROUND DIAGNOSTIC full_frame_hits=%d isolated_roi_hits=%d" % [full_hits, _sample_contrast(isolated, isolated_baseline, camera.unproject_position(target))])

static func _sample_contrast(image: Image, baseline: Image, center: Vector2) -> int:
	var hits := 0
	var total := 0
	for y in range(int(center.y) - REGION_HALF_SIZE, int(center.y) + REGION_HALF_SIZE, SAMPLE_STEP):
		for x in range(int(center.x) - REGION_HALF_SIZE, int(center.x) + REGION_HALF_SIZE, SAMPLE_STEP):
			if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
				continue
			total += 1
			var delta: Color = image.get_pixel(x, y) - baseline.get_pixel(x, y)
			if absf(delta.r) + absf(delta.g) + absf(delta.b) > CONTRAST_THRESHOLD:
				hits += 1
	return hits if total > 0 and float(hits) / float(total) >= SAMPLE_RATIO_THRESHOLD else 0
