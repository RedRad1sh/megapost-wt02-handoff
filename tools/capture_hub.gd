extends SceneTree
## Снимки хаба в игре: вход с галереи, зал от входа, портал туннеля. Плюс проверка коллизии пола и пустых коллизий.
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
	var hud := game.get_node_or_null("HUD")
	if hud:
		hud.visible = false
	courier.set_physics_process(false)
	var cam := courier.get_node("Head/Camera3D") as Camera3D
	var hub := {}
	for wr in W.plan(Vector2i(-1, 0)):
		if String(wr.get("kind", "")) == "hub":
			hub = wr
	if hub.is_empty():
		print("HUBSHOT none")
		quit(1)
		return
	var cu := float(hub.cu)
	var nd := float(hub.nd)
	var hd := float(hub.rd)
	var hw := float(hub.rw)
	await _shot(ws, courier, cam, W.pt(hub, cu, -8.0, 2.0), W.pt(hub, cu, nd, 3.0), "50_hub_entrance")
	await _shot(ws, courier, cam, W.pt(hub, cu - hw * 0.35, nd + 1.0, float(hub.hh) * 0.55), W.pt(hub, cu + hw * 0.3, nd + hd * 0.6, 1.0), "51_hub_hall")
	var tsg := 1.0 if bool(hub.t_right) else -1.0
	var tv := float(hub.t_v)
	await _shot(ws, courier, cam, W.pt(hub, cu - tsg * hw * 0.2, tv - 2.0, 3.0), W.pt(hub, cu + tsg * (hw * 0.5 + 6.0), tv, 1.0), "52_hub_portal")
	# Пол зала твёрдый, в проходах нет невидимых коллизий.
	var space := courier.get_world_3d().direct_space_state
	var floor_ok := 0
	var blocked := 0
	var total := 0
	for i in 40:
		var p := W.pt(hub, cu - hw * 0.45 + hw * 0.9 * float(i % 8) / 7.0, nd + 1.0 + (hd - 2.0) * float(i / 8) / 4.0, 0.0)
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p - Vector3.UP * 0.5)
		floor_ok += int(not space.intersect_ray(q).is_empty())
		total += 1
		var pq := PhysicsPointQueryParameters3D.new()
		pq.position = p + Vector3.UP * 2.6
		blocked += int(not space.intersect_point(pq, 1).is_empty())
	print("HUBSHOT floor=%d/%d blocked_at_2.6m=%d" % [floor_ok, total, blocked])
	quit(0)


func _shot(ws, courier: CharacterBody3D, cam: Camera3D, at: Vector3, look: Vector3, name: String) -> void:
	courier.global_position = at
	var d := look - (at + Vector3.UP * 1.7)
	courier.rotation.y = atan2(-d.x, -d.z)
	cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	ws._replan(true)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000 and ws.pending_count() > 0:
		await process_frame
	for i in 90:
		await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("%s/%s.png" % [OUT, name]))
	print("CAPTURE ", name)
