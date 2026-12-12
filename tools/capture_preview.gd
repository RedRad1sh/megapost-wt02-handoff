extends SceneTree
## Запускать без видеокарты:
## Godot_v4.7.2-stable_win64.exe --path . --script tools/capture_preview.gd --rendering-method gl_compatibility --quit-after 240

var game: Node3D
var courier: CharacterBody3D
var game_manager: Node

func _initialize() -> void:
	game = load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	game_manager = root.get_node_or_null("GameManager")
	await _wait_frames(18)
	if game_manager and game_manager.get("is_dialogue_open"):
		game_manager.call("close_dialogue")
	var hud := game.get_node_or_null("HUD") as CanvasLayer
	if hud:
		hud.visible = false
	courier = game.get_node("PlayerCourier") as CharacterBody3D

	await _save_view("res://docs/previews/01_continuous_habitat.png")

	courier.global_position = Vector3(0.0, -40.85, -412.0)
	courier.rotation_degrees = Vector3(0.0, 0.0, 0.0)
	courier.get_node("Head").rotation_degrees = Vector3.ZERO
	await _wait_frames(10)
	await _save_view("res://docs/previews/02_transit_canyon.png")

	var room: Node3D = null
	for candidate in game.find_children("*", "WalkInDeliveryRoom", true, false):
		if candidate.get("room_number") == 14:
			room = candidate as Node3D
			break
	if room:
		courier.global_position = room.to_global(Vector3(0.0, 1.4, -5.0))
		courier.look_at(room.to_global(Vector3(0.0, 1.4, -30.0)), Vector3.UP)
	courier.get_node("Head").rotation_degrees = Vector3.ZERO
	courier.get_node("Head/Camera3D").rotation_degrees = Vector3.ZERO
	await _wait_frames(10)
	await _save_view("res://docs/previews/03_gigabuilding_interior.png")

	courier.global_position = Vector3(0.0, 1.15, 180.0)
	courier.look_at(Vector3(0.0, 12.0, 70.0), Vector3.UP)
	await _wait_frames(10)
	await _save_view("res://docs/previews/04_streamed_world_behind.png")
	quit()

func _wait_frames(count: int) -> void:
	for _i in range(count):
		await process_frame

func _save_view(path: String) -> void:
	await process_frame
	var image := root.get_texture().get_image()
	image.save_png(path)
