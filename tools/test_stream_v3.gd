extends SceneTree
## Функциональный тест стриминга v3 (world/stream/*). Только публичный API стримера.
## Запуск: Godot --headless --path . --script res://tools/test_stream_v3.gd
## Печатает "STREAM3 PASS" (код 0) или "STREAM3 FAIL ..." (код 1).

var _fails: Array[String] = []
var Grid = null
var Layer = null


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)
		print("  fail: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _floor_hit(game: Node3D, pos: Vector3, exclude: Array[RID]) -> bool:
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 2.0, pos + Vector3.DOWN * 2.0)
	q.exclude = exclude
	return not game.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _wait_settled(streamer: Node, limit_ms: int = 90000) -> bool:
	var deadline := Time.get_ticks_msec() + limit_ms
	while not bool(streamer.call("is_settled")):
		if Time.get_ticks_msec() > deadline:
			return false
		await process_frame
	return true


func _cell_signatures(sig: String) -> Dictionary:
	var out := {}
	for part in sig.split(";", false):
		var colon := part.rfind(":")
		out[part.substr(0, colon)] = part.substr(colon + 1)
	return out


func _lod_unit_checks() -> void:
	var enter: Array[float] = [10.0, 20.0, 30.0]
	var margin := 5.0
	_check(Layer.pick_lod(5.0, 3, enter, margin) == 0, "pick_lod near -> FULL")
	_check(Layer.pick_lod(12.0, 3, enter, margin) == 1, "pick_lod 12 from NONE -> SIMPLE")
	_check(Layer.pick_lod(12.0, 0, enter, margin) == 0, "pick_lod 12 keeps FULL (hysteresis)")
	_check(Layer.pick_lod(16.0, 0, enter, margin) == 1, "pick_lod 16 leaves FULL")
	_check(Layer.pick_lod(32.0, 2, enter, margin) == 2, "pick_lod 32 keeps SHELL")
	_check(Layer.pick_lod(32.0, 3, enter, margin) == 3, "pick_lod 32 from NONE stays NONE")
	_check(Layer.pick_lod(36.0, 1, enter, margin) == 3, "pick_lod 36 -> NONE")


func _run() -> void:
	Grid = load("res://world/gen/WorldGrid.gd")
	Layer = load("res://world/stream/StreamLayer.gd")
	_lod_unit_checks()
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	var streamer := game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var t0 := Time.get_ticks_msec()
	while not bool(streamer.get("stream_ready")):
		if Time.get_ticks_msec() - t0 > 120000:
			_check(false, "startup timeout")
			break
		await process_frame
	print("STREAM3 startup_ms=", Time.get_ticks_msec() - t0)
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	for i in 30:
		await physics_frame
	var ex: Array[RID] = [courier.get_rid()]
	var home: Vector3 = Grid.node_pos(Vector3i.ZERO)
	_check(_floor_hit(game, home, ex), "no floor at home node after startup")
	_check(courier.is_on_floor(), "courier not grounded at start (y=%.2f)" % courier.global_position.y)
	_check(await _wait_settled(streamer), "initial stream did not settle")
	var sig0: Dictionary = _cell_signatures(streamer.call("signature"))
	print("STREAM3 settled cells=%d macros=%d stats=%s" % [(streamer.get("built_cells") as Dictionary).size(), (streamer.get("built_macros") as Dictionary).size(), streamer.call("debug_stats")])

	# 1. Устоявшийся мир ничего не перестраивает, пока игрок стоит.
	var cells_layer: Object = streamer.get("cells")
	var transitions_before := int(cells_layer.get("stats")["transitions"])
	for i in 180:
		await process_frame
	_check(int(cells_layer.get("stats")["transitions"]) == transitions_before, "cells changed while standing still")

	# 2. Телепорт: пол под ногами есть сразу (синхронная опора), а не через секунды.
	courier.set_physics_process(false)
	var far_cell := Vector3i(20, 6, 0)
	var far_pos: Vector3 = Grid.node_pos(far_cell)
	courier.global_position = far_pos + Vector3.UP * 1.2
	await process_frame
	await physics_frame
	await physics_frame
	_check(_floor_hit(game, far_pos, ex), "no floor right after teleport to %s" % far_cell)
	_check((streamer.get("built_cells") as Dictionary).has(Grid.snap_backbone(far_cell)), "support cell not built after teleport")
	_check(await _wait_settled(streamer), "stream did not settle at far node")
	_check((streamer.get("built_cells") as Dictionary).has(Vector3i.ZERO), "home cell unloaded (must stay protected)")
	var stale := 0
	for k: Vector3i in (streamer.get("built_cells") as Dictionary):
		if k.x < 10 and k != Vector3i.ZERO:
			stale += 1
	_check(stale == 0, "%d cells near home still built after leaving" % stale)

	# 3. nearest_safe_node и назначение.
	var safe: Vector3 = streamer.call("nearest_safe_node", far_pos + Vector3(30, -70, 20))
	await physics_frame
	await physics_frame
	_check(_floor_hit(game, safe - Vector3.UP * 1.2, ex), "nearest_safe_node returned %s without floor" % safe)
	var dest := Vector3i(-8, 0, 8)
	streamer.call("ensure_destination", dest)
	_check(streamer.call("get_delivery_cell") == dest, "get_delivery_cell != destination")
	_check((streamer.get("built_cells") as Dictionary).has(dest), "destination not built synchronously")

	# 4. Возврат домой: из кэша, та же геометрия (детерминизм + кэш не портят мир).
	var hits_before := int(cells_layer.get("stats")["cache_hits"])
	courier.global_position = home + Vector3.UP * 1.2
	_check(await _wait_settled(streamer), "stream did not settle after return")
	var hits := int(cells_layer.get("stats")["cache_hits"]) - hits_before
	print("STREAM3 cache_hits_on_return=", hits)
	_check(hits > 0, "no cache hits when returning home")
	var sig1: Dictionary = _cell_signatures(streamer.call("signature"))
	var compared := 0
	var mismatched: Array[String] = []
	for key in sig0:
		if sig1.has(key):
			compared += 1
			if sig1[key] != sig0[key]:
				mismatched.append("%s %s!=%s" % [key, sig0[key], sig1[key]])
	_check(compared > 50, "too few chunks to compare (%d)" % compared)
	_check(mismatched.is_empty(), "%d chunks differ after return: %s" % [mismatched.size(), mismatched.slice(0, 5)])
	print("STREAM3 compared=%d" % compared)
	_check(_floor_hit(game, home, ex), "no floor at home after return")

	# 5. Нет утечек: кэш вне дерева освобождается вместе со стримером.
	game.queue_free()
	await process_frame
	await process_frame
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	print("STREAM3 orphans_after_free=", orphans)
	_check(orphans < 50, "orphan nodes after freeing the world: %d" % orphans)

	if _fails.is_empty():
		print("STREAM3 PASS")
		quit(0)
	else:
		print("STREAM3 FAIL (%d) " % _fails.size(), "; ".join(_fails))
		quit(1)
