extends SceneTree
## Проверка биомных технических поясов и дальнего горизонта без преднамеренно закрытых ракурсов.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	for i in 30:
		await process_frame
	var hud := game.get_node_or_null("HUD") as CanvasLayer
	if hud:
		hud.visible = false
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	courier.set_physics_process(false)
	var cam := Camera3D.new()
	cam.far = 6000
	cam.fov = 76
	root.add_child(cam)
	cam.current = true
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if not args.is_empty() else "user://biome_horizon.png"
	cam.position = Vector3(-92, 112, -155)
	cam.look_at(Vector3(90, 40, 160), Vector3.UP)
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("HORIZON PREVIEW ", out)
	quit()
