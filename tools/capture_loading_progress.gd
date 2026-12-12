extends SceneTree

var game: Node3D
var streamer: Node
var hud: CanvasLayer

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("LOADING CAPTURE FAIL: windowed renderer required")
		quit(1)
		return
	game = load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	streamer = game.get_node("WorldStreamer")
	hud = game.get_node("HUD")
	var visible_during_queue := false
	var snapshot := {}
	for i in 180:
		await process_frame
		snapshot = streamer.loading_snapshot()
		var panel := hud.get_node("RootControl/LoadingPanel") as Control
		if int(snapshot.get("pending", 0)) > 0 and panel.visible:
			visible_during_queue = true
			break
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var rendered := _has_rendered_pixels(image)
	var path := "user://acceptance_loading_progress.png"
	var result := image.save_png(path) if image != null else ERR_CANT_CREATE
	var status := "LOADING PROGRESS PASS" if visible_during_queue and rendered and result == OK else "LOADING PROGRESS FAIL"
	print("%s pending=%d progress=%.3f phase=%s rendered=%s png=%s" % [status, int(snapshot.get("pending", 0)), float(snapshot.get("progress", 0.0)), String(snapshot.get("phase", "")), str(rendered), path])
	game.queue_free()
	quit(0 if visible_during_queue and rendered and result == OK else 1)


func _has_rendered_pixels(image: Image) -> bool:
	if image == null or image.is_empty():
		return false
	for y in range(0, image.get_height(), 16):
		for x in range(0, image.get_width(), 16):
			var pixel := image.get_pixel(x, y)
			if pixel.r + pixel.g + pixel.b > 0.03:
				return true
	return false
