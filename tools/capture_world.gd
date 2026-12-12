extends SceneTree
## Снимки мира для визуальной проверки генерации (не headless: нужен рендер).
## Запуск: Godot_v4.7.2-stable_win64_console.exe --path <proj> --script res://tools/capture_world.gd -- <out_dir>

const SHOTS := [
	# 6 базовых точек из captures/before:
	["01_home_eye", Vector3(-6, 1.7, -6), Vector3(40, 1.0, 40)],
	["02_span_along_x", Vector3(30, 1.7, 0), Vector3(96, 1.0, 0)],
	["03_overview_high", Vector3(-40, 60, -40), Vector3(60, -10, 60)],
	["04_down_shaft", Vector3(8, 30, 8), Vector3(9, -40, 9)],
	["05_far_overview", Vector3(-150, 120, -150), Vector3(100, -20, 100)],
	["06_local_cell", Vector3(30, 1.7, 30), Vector3(60, 1.2, 50)],
	# 4 чистых ракурса без перекрытия передней колонной:
	# - мост через КОЛОДЕЦ и мегафасады Almeida;
	# - вид с края платформы колодца на ступенчатые башни Almeida напротив;
	# - вид внутри жилой галереи (из центра пересечения галерей на фасады, двери, окна и мостики);
	# - высокая панорама квартала из открытого просвета между корпусами.
	["07_well_bridge_eye", Vector3(-34, 1.7, 0), Vector3(-92, 16.0, 46)],
	["08_well_canyon_facade", Vector3(-86, 4.0, 0), Vector3(-42, 22.0, 88)],
	["09_local_gallery_clean", Vector3(24, 1.7, 24), Vector3(48, 3.2, 48)],
	["10_district_vista_clean", Vector3(36, 30.0, 12), Vector3(64, 6.0, 64)],
]

var game: Node3D
var out_dir := "user://captures"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _run() -> void:
	game = load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	for _i in 20:
		await process_frame
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	var hud := game.get_node_or_null("HUD") as CanvasLayer
	if hud:
		hud.visible = false
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	courier.set_physics_process(false)
	var hand := courier.get_node_or_null("Head/Camera3D/HandSocket") as Node3D
	if hand:
		hand.visible = false
	var spot := courier.get_node_or_null("Head/Camera3D/SpotLight3D") as Light3D
	if spot:
		spot.visible = false
	var cam := courier.get_node("Head/Camera3D") as Camera3D
	for shot in SHOTS:
		courier.global_position = shot[1] - Vector3(0, 1.68, 0)
		courier.rotation = Vector3.ZERO
		(courier.get_node("Head") as Node3D).rotation = Vector3.ZERO
		cam.rotation = Vector3.ZERO
		for _i in 105:
			await process_frame
		cam.look_at(shot[2], Vector3.UP)
		for _i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var path: String = out_dir.path_join(str(shot[0]) + ".png")
		img.save_png(path)
		print("SHOT ", path, " ", img.get_size())
	print("CAPTURE DONE")
	quit(0)
