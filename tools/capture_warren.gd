extends SceneTree
## Снимки сот: фасад с выемкой и балконом, мост, упирающийся в выемку, вход, комнаты лабиринта.
const P := preload("res://world/city/CityPlan.gd")
const W := preload("res://world/city/CityWarren.gd")
const OUT := "res://captures/city_v4"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var ws = game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var t0 := Time.get_ticks_msec()
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 90000:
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
	var total := 0
	var with_bridge := 0
	var best := {}
	var best_b := {}
	for radius in range(0, 10):
		for dz in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dz)) != radius:
					continue
				for wr in W.plan(Vector2i(dx, dz)):
					total += 1
					if wr.bridge:
						with_bridge += 1
						if best_b.is_empty():
							best_b = wr
					if best.is_empty() and wr.res and int(wr.wc) * int(wr.dc) >= 6:
						best = wr
	print("WARREN total=%d bridge=%d" % [total, with_bridge])
	for pair in [[best, "30_warren"], [best_b, "31_warren_bridge"]]:
		var wr: Dictionary = pair[0]
		if wr.is_empty():
			continue
		var n: Vector3 = wr.n
		var cu := float(wr.cu)
		var nd := float(wr.nd)
		print("WARREN %s lot=%s t=%d %dx%d at=%s" % [pair[1], wr.key, wr.t, wr.wc, wr.dc, W.pt(wr, cu, 0.0, 0.0)])
		var front := W.pt(wr, cu, 0.0, 0.0)
		await _shot(ws, courier, cam, front + n * 22.0 + Vector3.UP * 3.0, front + Vector3.UP * 5.0, pair[1] + "_facade")
		await _shot(ws, courier, cam, front + n * 3.0, W.pt(wr, cu, nd, 1.5), pair[1] + "_mouth")
		# Внутри: из входной комнаты вглубь и вбок.
		var inside := W.pt(wr, cu, nd + 1.0, 0.0)
		await _shot(ws, courier, cam, inside, W.pt(wr, cu, nd + float(wr.rd), 1.2), pair[1] + "_in_a")
		await _shot(ws, courier, cam, inside, W.pt(wr, float(wr.ru0) + float(wr.rw) * 0.5 + 9.0, nd + 3.0, 1.2), pair[1] + "_in_b")
		await _shot(ws, courier, cam, W.pt(wr, cu, nd + 0.5, 3.4), W.pt(wr, float(wr.ru0) + float(wr.rw) * 0.8, nd + float(wr.rd) * 0.8, 0.0), pair[1] + "_in_top")
	# Квартира: дверь рядом с входом в соты, открыть и заглянуть.
	if not best.is_empty():
		var inside2 := W.pt(best, float(best.cu), float(best.nd) + 2.0, 0.0)
		courier.global_position = inside2
		var door: Node3D = null
		for i in 300:
			await process_frame
			var bestd := 1e9
			for d in game.find_children("HomeDoor_*", "", true, false):
				var dd := (d as Node3D).global_position.distance_to(inside2)
				if dd < bestd and dd < 20.0:
					bestd = dd
					door = d
			if door:
				break
		print("APT door=", door != null)
		if door:
			door.call("prepare_interior")
			for i in 900:
				await process_frame
				if door.call("is_prepared"):
					break
			door.call("interact_with_courier")
			for i in 60:
				await process_frame
			var dz: Vector3 = (door as Node3D).global_transform.basis.z
			var dp := (door as Node3D).global_position
			await _shot(ws, courier, cam, dp + dz * 1.6 - Vector3.UP * 0.0, dp - dz * 3.0 + Vector3.UP * 1.0, "32_apartment")
			await _shot(ws, courier, cam, dp - dz * 0.6 + (door as Node3D).global_transform.basis.x * 0.4, dp - dz * 3.5 - (door as Node3D).global_transform.basis.x * 1.5 + Vector3.UP * 0.8, "33_apartment_in")
	# Дно: вид сверху на участок (трущоб стало мало).
	var low := Vector3(260.0, -700.0, 260.0)
	await _shot(ws, courier, cam, low + Vector3(60, 90, 60), low + Vector3(-40, 0, -40), "34_bottom_above")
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
	print("CAPTURE ", name)
