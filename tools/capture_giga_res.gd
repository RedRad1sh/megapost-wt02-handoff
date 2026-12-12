extends SceneTree
## Снимки: жилой ряд (с галереи, с балкона, в открытую квартиру) и две гигаструктуры издалека.
const P := preload("res://world/city/CityPlan.gd")
const R := preload("res://world/city/CityResidential.gd")
const G := preload("res://world/city/CityGiga.gd")
const OUT := "res://captures/city_v4"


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
	var gm := root.get_node("GameManager")
	if gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	var hud := game.get_node_or_null("HUD")
	if hud:
		hud.visible = false
		for c in hud.get_children():
			if c is CanvasItem:
				(c as CanvasItem).visible = false
	courier.set_physics_process(false)
	var cam := courier.get_node("Head/Camera3D") as Camera3D
	# Жилой ряд с верхним этажом поближе к спавну.
	var row := {}
	for radius in range(0, 5):
		for dz in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if not row.is_empty() or maxi(absi(dx), absi(dz)) != radius:
					continue
				var k := Vector2i(dx, dz)
				for t in P.deck_tiers(k):
					for r in R.rows(k, t):
						if r.upper and row.is_empty() and (r.units as Array).size() >= 4:
							row = r
	var n: Vector3 = row.n
	var mid := (float(row.a) + float(row.b)) * 0.5
	var along := Vector3(0, 0, 1) if row.along_z else Vector3(1, 0, 0)
	var face := Vector3(float(row.face), float(row.y), mid) if row.along_z else Vector3(mid, float(row.y), float(row.face))
	print("ROW lot=%s t=%d side=%s at=%s" % [row.key, row.t, row.s, face])
	await _shot(ws, courier, cam, face + n * 7.0 + along * 14.0, face + along * -6.0 + Vector3.UP * 3.0, "10_res_gallery")
	await _shot(ws, courier, cam, face + n * 1.0 + Vector3.UP * (R.FLOOR2 + 0.3) + along * (float(row.b) - mid - 2.0), face + n * 0.8 + Vector3.UP * (R.FLOOR2 + 1.5) - along * 12.0, "11_res_balcony")
	await _shot(ws, courier, cam, face + n * 26.0 + Vector3.UP * 4.0, face + Vector3.UP * 3.0, "12_res_facade")
	# Открытая квартира: ближайшая дверь, смотрим внутрь.
	var u0: Array = (row.units as Array)[1]
	var dp := (Vector3(float(row.face), float(row.y), float(u0[2])) if row.along_z else Vector3(float(u0[2]), float(row.y), float(row.face)))
	courier.global_position = dp + n * 2.0
	var door: Node = null
	for i in 240:
		await process_frame
		for d in game.find_children("HomeDoor_*", "", true, false):
			if (d as Node3D).global_position.distance_to(dp) < 1.5:
				door = d
		if door:
			break
	print("DOOR found=", door != null)
	if door:
		door.call("prepare_interior")
		for i in 600:
			await process_frame
			if door.call("is_prepared"):
				break
		door.call("interact_with_courier")
		for i in 60:
			await process_frame
		print("DOOR open=", door.get("is_open"), " items=", (door.get("_items") as Array).size())
	await _shot(ws, courier, cam, dp + n * 0.9 - Vector3.UP * 0.0, dp - n * 4.0 + Vector3.UP * 1.0, "13_res_room")
	# Гигаструктуры: с галереи ~1,5 км и снизу.
	for key in G.SITES:
		var c := Vector3(float(key.x) * P.C.LOT, 0, float(key.y) * P.C.LOT)
		var dir := (Vector3.ZERO - c).normalized()
		# Вид со стартовой галереи (494 м) — как игрок впервые видит ориентир.
		var spawn: Vector3 = ws.spawn_point()
		await _shot(ws, courier, cam, spawn + Vector3(0, -1.2, 0), c + Vector3.UP * 2200.0, "14_giga_%s" % G.SITES[key])
		var near := c + dir * 1400.0 + Vector3.UP * 900.0
		await _shot(ws, courier, cam, near, c + Vector3.UP * 1600.0, "15_giga_%s_near" % G.SITES[key])
	quit(0)


func _shot(ws, courier: CharacterBody3D, cam: Camera3D, at: Vector3, look: Vector3, name: String) -> void:
	courier.global_position = at
	var d := look - (at + Vector3.UP * 1.7)
	courier.rotation.y = atan2(-d.x, -d.z)
	(courier.get_node("Head") as Node3D).rotation.x = 0.0
	cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	ws._replan(true)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 25000 and ws.pending_count() > 0:
		await process_frame
	for i in 40:
		await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var path := ProjectSettings.globalize_path("%s/%s.png" % [OUT, name])
	root.get_viewport().get_texture().get_image().save_png(path)
	print("CAPTURE ", path)
