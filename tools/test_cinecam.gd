extends SceneTree
## Проверка CineCam: вкл, полёт, все пресеты атмосферы (снимки), пыль, ключи и пролёт, выкл.
const OUT := "res://captures/city_v4"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	current_scene = game
	var ws = game.get_node("WorldStreamer")
	var t0 := Time.get_ticks_msec()
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 90000:
		await process_frame
	var cine = root.get_node("CineCam")
	var player := game.get_node("PlayerCourier") as CharacterBody3D
	var p0 := player.global_position
	cine.set_active(true)
	print("CINE active=", cine.active, " cam_current=", root.get_viewport().get_camera_3d().name)
	Input.action_press("ui_up")
	cine._yaw_t += 0.6
	cine._pitch_t = 0.15
	for i in 60:
		await process_frame
	cine._keys.clear()
	cine._keys.append({"p": cine._cam.global_position, "q": cine._cam.global_basis.get_rotation_quaternion(), "fov": 70.0})
	cine._cam.global_position += Vector3(40, 15, -30)
	cine._keys.append({"p": cine._cam.global_position, "q": Quaternion(Vector3.UP, 1.2), "fov": 50.0})
	cine._cam.global_position += Vector3(30, -5, -40)
	cine._keys.append({"p": cine._cam.global_position, "q": Quaternion(Vector3.UP, 2.0), "fov": 70.0})
	cine._play_len = 1.5
	cine._play = true
	cine._play_t = 0.0
	for i in 200:
		await process_frame
		if not cine._play:
			break
	print("CINE path_done=", not cine._play, " cam=", cine._cam.global_position.snapped(Vector3.ONE * 0.1), " player_follow=", player.global_position.distance_to(cine._cam.global_position) < 3.0)
	cine._set_dust(true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for i in cine.PRESETS.size():
		cine.set_preset(i)
		for f in 20:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path("%s/40_atmo_%d.png" % [OUT, i]))
		print("CINE preset %d %s mean=%.3f" % [i, cine.PRESETS[i].name, _mean(img)])
	cine.set_active(false)
	for i in 10:
		await process_frame
	print("CINE off cam=", root.get_viewport().get_camera_3d().name, " physics=", player.is_physics_processing())
	quit(0)


func _mean(img: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(0, img.get_height(), 16):
		for x in range(0, img.get_width(), 16):
			s += img.get_pixel(x, y).get_luminance()
			n += 1
	return s / float(n)
