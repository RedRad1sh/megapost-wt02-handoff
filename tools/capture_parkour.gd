extends SceneTree
## Оконный прогон на живом мире: спринт, прыжок, подкат, вид камеры после переноса углов в ParkourMotor.
## Godot_v4.7.2-stable_win64_console.exe --path . --resolution 1280x720 --script res://tools/capture_parkour.gd

var game: Node3D
var courier: CharacterBody3D


func _initialize() -> void:
	game = load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	await _frames(20)
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	var hud := game.get_node_or_null("HUD") as CanvasLayer
	if hud:
		hud.visible = false
	courier = game.get_node("PlayerCourier") as CharacterBody3D
	var streamer := game.get_node("WorldStreamer")
	var deadline := Time.get_ticks_msec() + 60000
	while not bool(streamer.get("stream_ready")) and Time.get_ticks_msec() < deadline:
		await process_frame
	await _frames(40)
	print("stream_ready=", bool(streamer.get("stream_ready")), " pos=", courier.global_position)

	await _shot("res://captures/parkour_00_spawn.png")

	# Спринт по прямой
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(70)
	print("sprint speed=", Vector2(courier.velocity.x, courier.velocity.z).length())
	await _shot("res://captures/parkour_01_sprint.png")

	# Прыжок в воздухе
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	await _frames(12)
	print("air state=", courier.get("parkour").state, " y=", courier.global_position.y)
	await _shot("res://captures/parkour_02_jump.png")
	await _frames(60)

	# Подкат
	Input.action_press("crouch")
	await _frames(12)
	print("slide state=", courier.get("parkour").state)
	await _shot("res://captures/parkour_03_slide.png")
	Input.action_release("crouch")
	await _frames(60)

	# Поворот мышью-эмуляцией: углы больше не пишутся в rotation напрямую
	var m = courier.get("parkour")
	m.add_look(deg_to_rad(45.0), deg_to_rad(-10.0))
	await _frames(10)
	print("yaw=", rad_to_deg(m.yaw_rad), " rot.y=", rad_to_deg(courier.rotation.y), " cam.x=", rad_to_deg(courier.camera.rotation.x))
	await _shot("res://captures/parkour_04_look.png")

	Input.action_release("move_forward")
	Input.action_release("sprint")
	quit(0)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(path)
	print("saved ", path)
