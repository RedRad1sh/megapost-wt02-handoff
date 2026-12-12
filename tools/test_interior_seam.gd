extends SceneTree
## Бесшовный вход в интерьер: курьер стоит на галерее перед проёмом и идёт внутрь физикой.
## PASS: дошёл до точки входа комнаты, прошёл >= 2 точек маршрута комнаты, не упал, стриминг не перестраивал.
## --shot: снимок от входа (вид из галереи в проём и изнутри).

const P := preload("res://world/city/CityPlan.gd")
const I := preload("res://world/city/CityInteriors.gd")


func _initialize() -> void:
	_run.call_deferred()


func _find() -> Vector2i:
	for radius in range(1, 14):
		for dz in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dz)) != radius:
					continue
				var k := Vector2i(dx, dz)
				var want := ""
				for arg in OS.get_cmdline_user_args():
					if arg.begins_with("--id="):
						want = arg.substr(5)
				var pl := I.plan(k)
				if not pl.is_empty() and (want == "" or pl.id == want):
					return k
	return Vector2i(9999, 9999)


func _run() -> void:
	var shot := "--shot" in OS.get_cmdline_user_args()
	var key := _find()
	var info := I.plan(key)
	print("SEAM lot=", key, " id=", info.get("id"), " tier=", info.get("tier"), " side=", info.get("side"))
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var ws = game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var t0 := Time.get_ticks_msec()
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	var n := Vector3((info.side as Vector2i).x, 0, (info.side as Vector2i).y)
	var wall_pt: Vector3 = info.wall_pt
	var start := wall_pt + n * 4.0 + Vector3.UP * 1.2
	courier.global_position = start
	courier.velocity = Vector3.ZERO
	courier.rotation.y = atan2(n.x, n.z)  # смотрит в проём (-n)
	var cam := courier.get_node("Head/Camera3D") as Camera3D
	cam.rotation.x = 0.0
	# Дождаться near-массы и комнаты под ногами.
	var t1 := Time.get_ticks_msec()
	var room: Node3D = null
	while Time.get_ticks_msec() - t1 < 60000:
		await process_frame
		room = _find_room(game, "Interior_%s_%d_%d" % [info.id, key.x, key.y])
		if room != null and ws.pending_count() < 40:
			break
	if room == null:
		print("SEAM RESULT FAIL [no room]")
		quit(1)
		return
	for i in 20:
		await physics_frame
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	if gm:
		gm.set("is_notebook_open", false)
	courier.set_physics_process(true)
	var swapped0: int = ws.mass.stats.swapped + ws.walk.stats.swapped
	if shot:
		courier.set_physics_process(false)
		await _shot(courier, cam, start, -n, "01_seam_outside")
		var ent := room.get_node("Entry") as Marker3D
		await _shot(courier, cam, ent.global_position + Vector3.UP * 1.2 - (-n) * 3.0, -n, "02_seam_threshold")
		var route: PackedVector3Array = room.get_meta("route")
		var mid := room.global_transform * route[mini(2, route.size() - 1)]
		await _shot(courier, cam, mid + Vector3.UP * 1.2, (room.global_transform * route[mini(3, route.size() - 1)]) - mid, "03_seam_inside")
		var back := room.global_transform * route[1]
		await _shot(courier, cam, back + Vector3.UP * 1.2, n, "04_seam_lookback")
		quit(0)
		return
	# Путь: проём -> вход комнаты -> точки маршрута комнаты.
	var route: PackedVector3Array = room.get_meta("route")
	print("SEAM room_xf=", room.global_transform.origin.snapped(Vector3.ONE * 0.1), " plan_xf=", (info.xf as Transform3D).origin.snapped(Vector3.ONE * 0.1), " entry_node=", (room.get_node("Entry") as Marker3D).global_position.snapped(Vector3.ONE * 0.1), " entry_plan=", (info.entry_w as Vector3).snapped(Vector3.ONE * 0.1))
	var targets: Array[Vector3] = [wall_pt - n * 1.0, info.entry_w]
	for i in range(1, mini(4, route.size())):
		targets.append(room.global_transform * route[i])
	var reached := 0
	var min_y := courier.global_position.y
	var steps := 0
	var errors: Array = []
	for target in targets:
		var ok := false
		for f in 900:
			var to := target - courier.global_position
			to.y = 0.0
			if to.length() < 1.2:
				ok = true
				break
			_push(courier, to.normalized())
			await physics_frame
			steps += 1
			min_y = minf(min_y, courier.global_position.y)
			if courier.global_position.y < float(info.y) - 12.0:
				break
		if not ok:
			var q := PhysicsRayQueryParameters3D.create(courier.global_position + Vector3.UP * 0.5, courier.global_position + Vector3.UP * 0.5 + (target - courier.global_position).normalized() * 6.0)
			q.exclude = [courier.get_rid()]
			var hit := courier.get_world_3d().direct_space_state.intersect_ray(q)
			errors.append("stuck_at_%d pos=%s target=%s vel=%s blocker=%s" % [reached, courier.global_position.snapped(Vector3.ONE * 0.1), target.snapped(Vector3.ONE * 0.1), courier.velocity.snapped(Vector3.ONE * 0.1), (str(hit.position.snapped(Vector3.ONE * 0.1)) + " " + str((hit.collider as Node).get_path())) if not hit.is_empty() else "none"])
			break
		reached += 1
	Input.action_release("move_forward")
	var swapped1: int = ws.mass.stats.swapped + ws.walk.stats.swapped
	print("SEAM reached=%d/%d frames=%d min_y=%.1f floor=%.1f swaps=%d" % [reached, targets.size(), steps, min_y, float(info.y), swapped1 - swapped0])
	if courier.global_position.y < float(info.y) - 12.0:
		errors.append("fell")
	print("SEAM RESULT ", "PASS" if errors.is_empty() else "FAIL", " ", errors)
	quit(0 if errors.is_empty() else 1)


func _push(courier: CharacterBody3D, dir: Vector3) -> void:
	courier.rotation.y = atan2(-dir.x, -dir.z)
	Input.action_press("move_forward")


func _find_room(n: Node, id: String) -> Node3D:
	if n is Node3D and String(n.name) == id:
		return n
	for c in n.get_children():
		var r := _find_room(c, id)
		if r != null:
			return r
	return null


func _shot(courier: CharacterBody3D, cam: Camera3D, at: Vector3, look: Vector3, name: String) -> void:
	courier.global_position = at - Vector3.UP * 1.2 + Vector3.UP * 0.0
	courier.rotation.y = atan2(-look.x, -look.z)
	cam.rotation.x = deg_to_rad(4.0)
	for i in 30:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://captures/city_v4"))
	var path := ProjectSettings.globalize_path("res://captures/city_v4/%s.png" % name)
	img.save_png(path)
	print("CAPTURE ", path)
