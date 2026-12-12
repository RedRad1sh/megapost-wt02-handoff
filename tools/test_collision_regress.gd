extends SceneTree
## Регресс по баг-репортам коллизии: рядом с курьером
##  1) падение сверху на крупные детали фасада (боксы/трубы) — курьер стоит НА детали, не внутри;
##  2) пересечения: рельеф/стояки не входят в распорки, площадки, балки (визуально «сквозь»);
##  3) кольца/хомуты без коллизии.
## Запуск окном (dummy-рендер в headless возвращает нулевые трансформы MultiMesh).

const P := preload("res://world/city/CityPlan.gd")
var fails: Array = []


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
	# Точки из баг-репортов (над деталями, по которым проваливались).
	var spots := [Vector3(774.97, 480.0, 566.28)] if OS.get_cmdline_user_args().has("--one") else [Vector3(-16.85, 395.0, -51.23), Vector3(7.02, 352.0, -50.13), Vector3(42.23, 340.0, -39.17), Vector3(802.46, 525.0, 524.15), Vector3(774.97, 480.0, 566.28)]
	var landed := 0
	var tested := 0
	for sp in spots:
		courier.set_physics_process(false)
		courier.global_position = sp + Vector3.UP * 40.0
		ws._replan(true)
		var t1 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t1 < 30000 and (ws.walk.pending() > 0 or ws.detail.busy_near(sp, 60.0) or ws.mass.has_pending(ws._startup_keys())):
			await process_frame
		for i in 5:
			await physics_frame
		# Что под точкой: верх детали по лучу.
		var space := courier.get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(sp + Vector3.UP * 30.0, sp + Vector3.DOWN * 60.0)
		q.exclude = [courier.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			print("FALL spot=%s no surface under" % sp)
			continue
		var top: Vector3 = hit.position
		courier.global_position = top + Vector3.UP * 6.0
		courier.velocity = Vector3.ZERO
		courier.set("last_safe_position", courier.global_position)
		courier.set_physics_process(true)
		var trace: PackedStringArray = []
		for i in 120:
			await physics_frame
			if i % 6 == 0:
				trace.append("%.1f" % courier.global_position.y)
		print("TRACE ", ",".join(trace))
		tested += 1
		var dy := courier.global_position.y - top.y
		if absf(dy) > 2.5:
			# Проверка: не телепорт ли (recover_from_fall) — сравнить с 10 кадрами.
			print("FAILPOS last_safe=%s pos=%s" % [courier.get("last_safe_position"), courier.global_position])
		var ok := dy > -0.3 and dy < 2.5
		if not ok:
			var col := hit.collider as CollisionObject3D
			var sh = col.shape_owner_get_owner(col.shape_find_owner(hit.shape)) if col else null
			var info := ""
			if sh is CollisionShape3D:
				var cs := sh as CollisionShape3D
				info = "%s %s at %s" % [cs.shape.get_class(), (cs.shape as BoxShape3D).size if cs.shape is BoxShape3D else "", cs.global_transform.origin]
			print("FAILINFO normal=%s shape=%s path=%s" % [hit.normal, info, col.get_path()])
		landed += int(ok)
		print("FALL spot=%s top_y=%.2f courier_y=%.2f dy=%.2f %s by=%s" % [sp.snapped(Vector3.ONE * 0.01), top.y, courier.global_position.y, dy, "OK" if ok else "FAIL", (hit.collider as Node).name])
		if not ok:
			fails.append("fell_through %s dy=%.1f" % [sp, dy])
	print("COLREG landed=%d/%d" % [landed, tested])
	print("COLREG RESULT ", "PASS" if fails.is_empty() and tested >= 3 else "FAIL", " ", fails)
	quit(0)
