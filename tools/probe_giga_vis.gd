extends SceneTree
## Видно ли гигаструктуры: рендер со спавна в их сторону с маской — узел гигаструктур
## включён / выключен; разница пикселей = доля кадра, которую они занимают (и не перекрыты).
const G := preload("res://world/city/CityGiga.gd")
const C := preload("res://world/city/CityConfig.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var ws = game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var t0 := Time.get_ticks_msec()
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	courier.set_physics_process(false)
	var hud := game.get_node_or_null("HUD")
	if hud:
		hud.visible = false
		for c in hud.get_children():
			if c is CanvasItem:
				(c as CanvasItem).visible = false
	var giga := ws.get_node("Gigastructures") as Node3D
	var cam := courier.get_node("Head/Camera3D") as Camera3D
	for key in G.SITES:
		var c := Vector3(float(key.x) * C.LOT, 2000.0, float(key.y) * C.LOT)
		for view in [["spawn", ws.spawn_point()], ["high", Vector3(0, 1600, 0)], ["over", Vector3(0, 3400, 0)]]:
			courier.global_position = view[1]
			var d: Vector3 = c - (view[1] as Vector3) - Vector3.UP * 1.7
			courier.rotation.y = atan2(-d.x, -d.z)
			cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
			ws._replan(true)
			t0 = Time.get_ticks_msec()
			while Time.get_ticks_msec() - t0 < 20000 and ws.pending_count() > 0:
				await process_frame
			for i in 20:
				await process_frame
			var on := root.get_viewport().get_texture().get_image()
			giga.visible = false
			for i in 6:
				await process_frame
			var off := root.get_viewport().get_texture().get_image()
			giga.visible = true
			var diff := 0
			var total := 0
			for y in range(0, on.get_height(), 4):
				for x in range(0, on.get_width(), 4):
					total += 1
					var a := on.get_pixel(x, y)
					var b := off.get_pixel(x, y)
					if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.06:
						diff += 1
			on.save_png(ProjectSettings.globalize_path("res://captures/city_v4/16_giga_%s_%s.png" % [G.SITES[key], view[0]]))
			print("GVIS %s from=%s visible=%.1f%% dist=%.0f" % [G.SITES[key], view[0], 100.0 * diff / total, Vector2(d.x, d.z).length()])
	quit(0)
