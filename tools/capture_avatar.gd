extends SceneTree
## Снимки тела-заглушки в живом мире: третье лицо (тело видно) на ходу и в подкате.
## Godot --path . --resolution 1280x720 --script res://tools/capture_avatar.gd

var game: Node3D
var courier: CharacterBody3D
var avatar: Node


func _initialize() -> void:
	game = load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	await _frames(20)
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	var streamer := game.get_node("WorldStreamer")
	var dl := Time.get_ticks_msec() + 60000
	while not bool(streamer.get("stream_ready")) and Time.get_ticks_msec() < dl:
		await process_frame
	courier = game.get_node("PlayerCourier") as CharacterBody3D
	avatar = courier.get_node_or_null("Body")
	await _frames(40)
	print("avatar ready=", avatar.call("is_ready") if avatar else "нет узла")

	# Отцепляем камеру от головы и ставим за спиной — так тело видно (третье лицо).
	avatar.call("set_first_person", false)
	var cam := courier.get_node("Head/Camera3D") as Camera3D
	cam.top_level = true
	cam.global_position = courier.global_position + Vector3(2.2, 1.6, 2.8)
	cam.look_at(courier.global_position + Vector3(0, 1.0, 0), Vector3.UP)
	await _frames(10)
	await _shot("res://captures/avatar_00_idle.png")

	# Ходьба: включаем клип напрямую, чтобы кадр был предсказуемым.
	avatar.call("play_clip", "Walk_Carry")
	await _frames(20)
	await _shot("res://captures/avatar_01_walk.png")

	# Подкат
	avatar.call("play_clip", "Slide")
	await _frames(18)
	await _shot("res://captures/avatar_02_slide.png")

	# Прыжок
	avatar.call("play_clip", "NinjaJump_Start")
	await _frames(10)
	await _shot("res://captures/avatar_03_jump.png")

	print("клип на последнем кадре=", avatar.call("current_clip"))
	quit(0)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
