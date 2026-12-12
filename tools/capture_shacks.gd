extends SceneTree
## Снимки: самострой на галерее (3 ракурса), открытая хижина, трущобы на дне (2), небо (2).
const P := preload("res://world/city/CityPlan.gd")
const R := preload("res://world/city/CityResidential.gd")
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
	# Крупное гнездо жилого биома поближе.
	var best := {}
	for radius in range(0, 6):
		for dz in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if not best.is_empty() or maxi(absi(dx), absi(dz)) != radius:
					continue
				var k := Vector2i(dx, dz)
				for t in P.deck_tiers(k):
					for ns in R.nests(k, t):
						if best.is_empty() and (ns.huts as Array).size() >= 4:
							best = ns
	var b: AABB = best.bounds
	var n: Vector3 = best.n
	var along := Vector3(0, 0, 1) if best.along_z else Vector3(1, 0, 0)
	var c := b.get_center()
	var gy := float(best.y)
	print("NEST lot=%s t=%d huts=%d at=%s" % [best.key, best.t, (best.huts as Array).size(), c])
	await _shot(ws, courier, cam, Vector3(c.x, gy, c.z) + n * 7.0 + along * 11.0, Vector3(c.x, gy + 2.5, c.z) - along * 2.0, "20_shack_gallery")
	await _shot(ws, courier, cam, Vector3(c.x, gy, c.z) + n * 9.0 - along * 3.0, Vector3(c.x, gy + 3.0, c.z), "21_shack_front")
	await _shot(ws, courier, cam, Vector3(c.x, gy, c.z) + n * 30.0 + Vector3.UP * 12.0, Vector3(c.x, gy + 3.0, c.z), "22_shack_far")
	# Открытая дверь первой хижины.
	var h0: Dictionary = best.huts[0]
	var hc: Vector3 = h0.c
	courier.global_position = hc + n * 3.0
	var door: Node = null
	for i in 240:
		await process_frame
		for d in game.find_children("HomeDoor_*", "", true, false):
			if (d as Node3D).global_position.distance_to(hc + n * float(h0.d) * 0.5) < 3.5:
				door = d
		if door:
			break
	if door:
		door.call("prepare_interior")
		for i in 600:
			await process_frame
			if door.call("is_prepared"):
				break
		door.call("interact_with_courier")
		for i in 60:
			await process_frame
		var dp := (door as Node3D).global_position
		await _shot(ws, courier, cam, dp + n * 1.3, dp - n * 3.0 + Vector3.UP * 1.0, "23_shack_room")
	print("DOOR found=", door != null)
	# Дно: трущобы — с уровня улицы и сверху.
	var low := Vector3(130.0, -700.0, 130.0)
	var space := courier.get_world_3d().direct_space_state
	var look_dir := Vector3(-1, 0, 0)
	var found := false
	for k in 400:
		if found:
			break
		var cand := Vector3(60.0 + float(k % 20) * 7.0, -698.3, 60.0 + float(k / 20) * 7.0)
		var pq := PhysicsPointQueryParameters3D.new()
		pq.position = cand
		if not space.intersect_point(pq, 1).is_empty():
			continue
		for dir in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
			var q := PhysicsRayQueryParameters3D.create(cand, cand + dir * 30.0)
			if space.intersect_ray(q).is_empty():
				low = Vector3(cand.x, -700.0, cand.z)
				look_dir = dir
				found = true
				break
	print("SLUM street=", low, " dir=", look_dir, " found=", found)
	await _shot(ws, courier, cam, low, low + look_dir * 40.0 + Vector3.UP * 10.0, "24_slums_street")
	await _shot(ws, courier, cam, low + Vector3(40, 120, 40), low + Vector3(-60, -40, -60), "25_slums_above")
	await _shot(ws, courier, cam, low, low + Vector3(10, 200, 10), "26_slums_up")
	# Небо: с высокой точки к солнцу и в зенит.
	var hi := Vector3(0, 2400, 0)
	var sd: Vector3 = (game.get_node("DirectionalLight3D") as Node3D).global_transform.basis.z
	await _shot(ws, courier, cam, hi, hi + Vector3(sd.x * 1000.0, sd.y * 1000.0, sd.z * 1000.0), "27_sky_sun")
	await _shot(ws, courier, cam, Vector3(0, 494, 0) + Vector3(30, 0, 0), Vector3(30, 494, 0) + Vector3(0.4, 0.8, 0.3) * 1000.0, "28_sky_up")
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
