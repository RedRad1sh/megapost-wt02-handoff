extends SceneTree
## Смоук города v4: старт, опора, стриминг по маршруту, отсутствие перестроек на месте.
## Godot --headless --path . --script res://tools/test_city_v4.gd

const P := preload("res://world/city/CityPlan.gd")
var fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, msg: String) -> void:
	if not ok:
		fails.append(msg)
		print("  fail: ", msg)


func floor_under(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP, p + Vector3.DOWN * 3.0)
	return not space.intersect_ray(q).is_empty()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	print("T loaded ", Time.get_ticks_msec() - t0, " abs ", Time.get_ticks_msec())
	root.add_child(game)
	var ws = game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	check(ws.stream_ready, "startup never finished")
	print("CITY startup_ms=%d stats=%s" % [Time.get_ticks_msec() - t0, ws.debug_stats()])
	print("PROF ", load("res://world/city/ChunkJob.gd").prof)
	print("TRACE ", load("res://world/WorldStreamer.gd").startup_trace)
	courier.set_physics_process(false)
	await physics_frame
	await physics_frame
	var space := courier.get_world_3d().direct_space_state
	check(floor_under(space, courier.global_position), "no floor at spawn %s" % courier.global_position)
	# Догрузка после старта, затем простой: ничего не должно перестраиваться.
	var settle0 := Time.get_ticks_msec()
	while not ws.is_settled() and Time.get_ticks_msec() - settle0 < 60000:
		await process_frame
	print("CITY settle_ms=%d" % (Time.get_ticks_msec() - settle0))
	var before: Dictionary = ws.debug_stats()
	var built0 := int(before.mass_stats.built) + int(before.walk_stats.built)
	for i in 120:
		await process_frame
	var after: Dictionary = ws.debug_stats()
	var settle_built := int(after.mass_stats.built) + int(after.walk_stats.built) - built0
	print("CITY idle_builds_2s=%d pending=%d" % [settle_built, ws.pending_count()])
	# Маршрут: прямо 1.5 км по X, назад, затем по Z, и вверх на 4 яруса.
	var times: Array[float] = []
	var start: Vector3 = courier.global_position
	var route: Array[Vector3] = []
	for i in 60:
		route.append(start + Vector3(25.0 * i, 0, 0))
	for i in 60:
		route.append(start + Vector3(1500.0 - 25.0 * i, 0, 0))
	for i in 60:
		route.append(start + Vector3(0, P.C.TIER_STEP * 4.0 * i / 59.0, 25.0 * i))
	for p in route:
		courier.global_position = p
		for f in 3:
			var t := Time.get_ticks_usec()
			await process_frame
			times.append(float(Time.get_ticks_usec() - t) / 1000.0)
			if OS.get_cmdline_user_args().has("--prof") and times[-1] > 18.0:
				print("PROF frame=%.1f phys=%.1f proc=%.1f work=%.1f detail=%s mjob=%s wjob=%s" % [times[-1], Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, ws.last_work_ms, ws.detail.stats, ws.mass._job.key if ws.mass._job else "-", ws.walk._job.key if ws.walk._job else "-"])
	times.sort()
	var nodes: int = game.get_tree().get_node_count()
	print("CITY route frames p50=%.1f p95=%.1f max=%.1f nodes=%d stats=%s" % [times[times.size() / 2], times[int(times.size() * 0.95)], times[-1], nodes, ws.debug_stats()])
	# Безопасная точка и назначение.
	var safe: Vector3 = ws.nearest_safe_node(Vector3(300, 200, -900))
	courier.global_position = safe
	await physics_frame
	await physics_frame
	check(floor_under(space, safe), "no floor at safe node %s" % safe)
	var dest: Vector3 = ws.ensure_destination(Vector3i(3, 2, -2))
	await physics_frame
	await physics_frame
	check(floor_under(space, dest), "no floor at destination %s" % dest)
	print("CITY RESULT %s %s" % ["PASS" if fails.is_empty() else "FAIL", fails])
	quit(0 if fails.is_empty() else 1)
