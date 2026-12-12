extends SceneTree
## Снимки города v4 с нескольких точек. Запуск с окном:
## Godot --path . --resolution 1280x720 --script res://tools/capture_city_v4.gd

const P := preload("res://world/city/CityPlan.gd")
const OUT := "res://captures/city_v4"

# [имя, смещение от спавна, yaw (град), pitch (град)]
const SHOTS := [
	["01_spawn_forward", Vector3(0, 0, 0), 0.0, 5.0],
	["02_edge_down", Vector3(0, 0, 0), 999.0, -30.0],
	["03_look_down", Vector3(0, 0, 0), 180.0, -35.0],
	["04_look_up", Vector3(0, 0, 0), 270.0, 40.0],
	["05_canyon_high", Vector3(130, 180, -130), 45.0, -12.0],
	["06_far_low", Vector3(0, -300, 400), 0.0, 25.0],
	["07_colossus", Vector3(0, 0, 0), 888.0, 18.0],
	["08_drums_low", Vector3(0, -420, 0), 777.0, 8.0],
]


## Ближайший колосс / барабан: камера в каньоне напротив, смотрит на него.
func _aim(kind: float, base: Vector3) -> Array:
	for radius in range(1, 12):
		for dz in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				var k := Vector2i(dx, dz)
				if kind == 888.0 and P.is_colossus(k):
					var c := Vector3(k.x * P.C.LOT, base.y + 60.0, k.y * P.C.LOT)
					var from := c + Vector3(0, 0, 1).rotated(Vector3.UP, 0.6) * 420.0
					return [from, rad_to_deg(atan2(from.x - c.x, from.z - c.z))]
				if kind == 777.0:
					var d := P.drum(k)
					if not d.is_empty():
						var c: Vector3 = d.center
						var s: Vector2i = d.side
						var from := c + Vector3(s.x, 0, s.y) * 110.0 + Vector3(25, base.y - c.y, 25)
						return [from, rad_to_deg(atan2(from.x - c.x, from.z - c.z))]
	return [base, 0.0]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var ws = game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var t0 := Time.get_ticks_msec()
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	courier.set_physics_process(false)
	courier.set_process_unhandled_input(false)
	for hud_name: String in ["LegacyHUD", "CourierHUD", "PauseMenu"]:
		var hud := game.get_node_or_null(hud_name)
		if hud:
			hud.visible = false
			for c in hud.get_children():
				if c is CanvasItem:
					(c as CanvasItem).visible = false
	var base: Vector3 = courier.global_position
	if "--nolight" in OS.get_cmdline_user_args():  # NOLIGHT: проверка вклада солнца
		(game.get_node("DirectionalLight3D") as DirectionalLight3D).shadow_enabled = false
		for shot in SHOTS: pass
	var head := courier.get_node("Head") as Node3D
	var cam := courier.get_node("Head/Camera3D") as Camera3D
	for shot in SHOTS:
		courier.global_position = base + (shot[1] as Vector3)
		var yaw := float(shot[2])
		if yaw == 888.0 or yaw == 777.0:
			var aim := _aim(yaw, base + (shot[1] as Vector3))
			courier.global_position = aim[0]
			yaw = aim[1]
		elif yaw == 999.0:
			yaw = -90.0 if base.x > 0.0 else 90.0  # наружу от башни
		courier.rotation.y = deg_to_rad(yaw)
		head.rotation.x = 0.0
		cam.rotation.x = deg_to_rad(float(shot[3]))
		var s0 := Time.get_ticks_msec()
		for i in 5:
			await process_frame
		while not ws.is_settled() and Time.get_ticks_msec() - s0 < 30000:
			await process_frame
		for i in 10:
			await process_frame
		var img := root.get_texture().get_image()
		var path := "%s/%s%s.png" % [OUT, shot[0], "_noshadow" if "--nolight" in OS.get_cmdline_user_args() else ""]
		img.save_png(path)
		print("CAPTURE ", ProjectSettings.globalize_path(path))
	quit(0)
