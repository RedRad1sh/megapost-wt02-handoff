extends SceneTree
## Windowed capture of a real generated district boundary, including both district labels.
## Run: Godot --path <project> --script res://tools/capture_district_boundary.gd -- user://district_boundary.png

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("DISTRICT BOUNDARY CAPTURE FAIL: windowed renderer required")
		quit(1)
		return
	var grid = load("res://world/gen/WorldGrid.gd")
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	for _i in 60:
		await process_frame
	var gm := root.get_node_or_null("GameManager")
	if gm != null:
		gm.call("close_dialogue")
	var hud := game.get_node_or_null("HUD") as CanvasLayer
	if hud != null:
		hud.visible = false
	var streamer := game.get_node("WorldStreamer")
	var boundary := Vector3i.ZERO
	var step := Vector3i.ZERO
	var found := false
	for x in range(-12, 13, 4):
		for z in range(-12, 13, 4):
			var candidate := Vector3i(x, 0, z)
			for candidate_step in [Vector3i(-4, 0, 0), Vector3i(0, 0, -4)]:
				if grid.district(candidate) != grid.district(candidate + candidate_step):
					boundary = candidate
					step = candidate_step
					found = true
					break
			if found:
				break
		if found:
			break
	if not found:
			print("DISTRICT BOUNDARY CAPTURE FAIL: no boundary")
			game.queue_free()
			quit(1)
			return
	streamer.ensure_destination(boundary)
	streamer.ensure_destination(boundary + step)
	for _i in 1200:
		await process_frame
		await RenderingServer.frame_post_draw
		if streamer.built_cells.has(boundary) and streamer.built_cells.has(boundary + step):
			break
	var np: Vector3 = grid.node_pos(boundary)
	var entrance := Vector3(step.x, 0.0, step.z).normalized() * 3.55
	var camera := Camera3D.new()
	camera.far = 1200.0
	camera.fov = 68.0
	root.add_child(camera)
	var forward := Vector3(step.x, 0.0, step.z).normalized()
	var side := Vector3(0.0, 0.0, 1.0) if step.x != 0 else Vector3(1.0, 0.0, 0.0)
	camera.global_position = np + entrance + forward * 8.0 + side * 2.0 + Vector3.UP * 3.0
	camera.look_at(np + entrance + side * 2.0 + Vector3.UP * 7.0, Vector3.UP)
	camera.current = true
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var args := OS.get_cmdline_user_args()
	var path := args[0] if not args.is_empty() else "user://district_boundary.png"
	var result := image.save_png(path) if image != null else ERR_CANT_CREATE
	print("DISTRICT BOUNDARY CAPTURE cell=%s source=%s destination=%s step=%s png=%s result=%d" % [boundary, grid.district(boundary), grid.district(boundary + step), step, path, result])
	game.queue_free()
	quit(0 if result == OK else 1)
