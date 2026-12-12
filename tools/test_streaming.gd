extends SceneTree
## Headless test for world/WorldStreamer.gd + MegaFacade (Task 3).
## Run: Godot --headless --path <project> --script res://tools/test_streaming.gd
## Prints "STREAM PASS" (exit 0) or "STREAM FAIL <reasons>" (exit 1).
## Классы проекта по имени не упоминаются: скрипт компилируется до автозагрузок.

var _fails: Array[String] = []
var Grid = null


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)


func _finish() -> void:
	if _fails.is_empty():
		print("STREAM PASS")
		quit(0)
	else:
		print("STREAM FAIL (%d) " % _fails.size(), "; ".join(_fails.slice(0, 30)))
		quit(1)


func _initialize() -> void:
	_run.call_deferred()


func _floor_hit(game: Node3D, pos: Vector3, exclude: Array[RID]) -> bool:
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 2.0, pos + Vector3.DOWN * 2.0)
	q.exclude = exclude
	return not game.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _frames(n: int) -> void:
	for _i in n:
		await physics_frame


func _stream_settled(streamer: Node) -> bool:
	return (bool(streamer.get("stream_ready"))
		and (streamer.get("_queue") as Array).is_empty()
		and (streamer.get("_macro_queue") as Array).is_empty()
		and (streamer.get("_wall_queue") as Array).is_empty()
		and streamer.get("_cell_job") == null
		and streamer.get("_macro_shell_job") == null
		and not bool(streamer.get("_needs_refresh")))


func _wait_for_stream(streamer: Node) -> bool:
	# Wait for background work, not a renderer-dependent number of physics ticks.
	var deadline := Time.get_ticks_msec() + 90000
	while not _stream_settled(streamer):
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return true


func _run() -> void:
	Grid = load("res://world/gen/WorldGrid.gd")
	_facade_unit_checks()
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	await _frames(30)
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	var streamer := game.get_node_or_null("WorldStreamer")
	var courier := game.get_node_or_null("PlayerCourier") as CharacterBody3D
	if streamer == null or not streamer.has_method("nearest_safe_node"):
		_fails.append("MainGame has no WorldStreamer with the 3D API")
		_finish()
		return
	if courier == null:
		_fails.append("no PlayerCourier")
		_finish()
		return
	for m in ["cell_for_position", "nearest_safe_node", "ensure_destination", "get_delivery_cell", "register_receiving_cell"]:
		_check(streamer.has_method(m), "WorldStreamer missing %s()" % m)
	_check(game.get_node_or_null("ChunkManager") == null, "old ChunkManager node still in MainGame")
	# Сравниваем завершённые миры, а не частичный старт через фиксированные 60 кадров.
	# Бюджет планировщика меняет длительность прогрева, но не итоговую геометрию.
	var settle_started := Time.get_ticks_msec()
	_check(await _wait_for_stream(streamer), "initial stream did not settle")
	print("STREAM settled_ms=", Time.get_ticks_msec() - settle_started)
	var ex: Array[RID] = [courier.get_rid()]
	var home: Vector3 = Grid.node_pos(Vector3i.ZERO)
	_check(_floor_hit(game, home, ex), "no floor at home node before teleport")
	_check(courier.is_on_floor(), "player not grounded at start (y=%.2f)" % courier.global_position.y)
	var sig0: String = streamer.call("signature")
	var count0: int = (streamer.get("built_cells") as Dictionary).size()
	print("STREAM initial cells=%d macros=%d" % [count0, (streamer.get("built_macros") as Dictionary).size()])

	# Телепорт: узел ~500 м по +X и на 2 яруса магистрали выше.
	var far_cell := Vector3i(20, 6, 0)
	var far_pos: Vector3 = Grid.node_pos(far_cell)
	courier.global_position = far_pos + Vector3.UP * 1.2
	courier.velocity = Vector3.ZERO
	await _frames(180)
	_check(_floor_hit(game, far_pos, ex), "no floor at far node %s" % far_cell)
	_check(absf(courier.global_position.y - far_pos.y - 1.0) < 1.5, "player fell at far node (y=%.2f, node y=%.1f)" % [courier.global_position.y, far_pos.y])
	_check(_floor_hit(game, home, ex), "home node pruned (must stay protected)")
	var built: Dictionary = streamer.get("built_cells")
	var stale := 0
	for k in built:
		var c: Vector3i = k
		if c.x < 10 and c != Vector3i.ZERO:
			stale += 1
	_check(stale == 0, "%d cells near home were not pruned" % stale)
	_check(streamer.call("cell_for_position", far_pos + Vector3(3, 1.2, -3)) == far_cell, "cell_for_position mismatch at far node")
	var safe: Vector3 = streamer.call("nearest_safe_node", far_pos + Vector3(30, -70, 20))
	await _frames(2)  # свежепостроенные тела попадают в физ. пространство на следующем шаге
	_check(_floor_hit(game, safe - Vector3.UP * 1.2, ex), "nearest_safe_node returned %s without floor" % safe)
	# Назначение защищено от выгрузки.
	var dest := Vector3i(-8, 0, 8)
	streamer.call("ensure_destination", dest)
	_check(streamer.call("get_delivery_cell") == dest, "get_delivery_cell != destination")

	# Возврат домой: подпись совпадает с первичной, кроме защищённого назначения
	# (его владелец (-8,0,8) и так входит в окно дома).
	courier.global_position = Vector3(0.0, 1.15, 4.5)
	courier.velocity = Vector3.ZERO
	await process_frame
	_check(await _wait_for_stream(streamer), "return stream did not settle")
	_check(_floor_hit(game, Grid.node_pos(dest), ex), "destination %s pruned while protected" % dest)
	var sig1: String = streamer.call("signature")
	var sig1_parts := Array(sig1.split(";"))
	var sig0_parts := Array(sig0.split(";"))
	var filtered: Array = []
	for part in sig1_parts:
		if not (str(part).begins_with(str(dest) + ":")):
			filtered.append(part)
	print("STREAM RETURN cells=", (streamer.get("built_cells") as Dictionary).size(), " macros=", (streamer.get("built_macros") as Dictionary).size(), " queue=", (streamer.get("_queue") as Array).size(), " macro_queue=", (streamer.get("_macro_queue") as Array).size(), " wall_queue=", (streamer.get("_wall_queue") as Array).size())
	var missing: Array = []
	for part in sig0_parts:
		if not filtered.has(part):
			missing.append(part)
	print("STREAM MISSING ", missing.slice(0, 12))
	_check(filtered == sig0_parts, "signature after return differs from initial (%d vs %d parts)" % [filtered.size(), sig0_parts.size()])
	_check(courier.is_on_floor(), "player not grounded after return (y=%.2f)" % courier.global_position.y)

	# Ходьба по магистрали: шаг 12 м за 4 физ. кадра (~11 м/с, вдвое быстрее спринта) — пол
	# под ногами должен успевать появиться при бюджете CELLS_PER_FRAME.
	var holes := 0
	for step in range(0, 20):
		var p := Vector3(0.0, 1.15, 4.5 - float(step) * 12.0)
		courier.global_position = p
		courier.velocity = Vector3.ZERO
		await _frames(4)
		if not _floor_hit(game, Vector3(p.x, 0.0, p.z), ex):
			holes += 1
			print("STREAM WALK MISS step=", step, " pos=", p, " center=", streamer.call("cell_for_position", p))
	_check(holes == 0, "%d of 20 walk points along -Z had no floor while streaming" % holes)
	# Остановить генерацию и освободить физические тела до завершения SceneTree.
	streamer.set_process(false)
	game.queue_free()
	await process_frame
	await physics_frame
	await process_frame
	_finish()


## MegaFacade: детерминизм, филлеры/секции, отсутствие коллизии.
func _facade_unit_checks() -> void:
	var facade = load("res://world/gen/MegaFacade.gd")
	var modules = load("res://world/gen/FacadeModules.gd")
	if facade == null or modules == null:
		_fails.append("could not load MegaFacade.gd / FacadeModules.gd")
		return
	_check((modules.MODULES as Array).size() >= 4, "FacadeModules.MODULES too short")
	var holder := Node3D.new()
	root.add_child(holder)
	var a: Dictionary = facade.build(holder, Vector3.ZERO, 1234, Vector2(72, 48), 1.0)
	var b: Dictionary = facade.build(holder, Vector3.ZERO, 1234, Vector2(72, 48), 1.0)
	var c: Dictionary = facade.build(holder, Vector3.ZERO, 999, Vector2(72, 48), -1.0)
	for k in ["sections", "towers", "fillers", "modules", "glb_modules"]:
		_check(a[k] == b[k], "MegaFacade not deterministic on %s (%s vs %s)" % [k, a[k], b[k]])
	_check(int(a["sections"]) >= 2, "MegaFacade built < 2 sections")
	_check(int(a["towers"]) >= 3, "MegaFacade built < 3 towers")
	_check(int(a["modules"]) >= 10, "MegaFacade placed < 10 modules")
	_check(int(a["shapes"]) == 0 and int(c["shapes"]) == 0, "MegaFacade has collision shapes")
	var total_fillers := 0
	var total_glb := 0
	for s in range(20):
		var r: Dictionary = facade.build(holder, Vector3.ZERO, 5000 + s, Vector2(72, 48), 1.0)
		total_fillers += int(r["fillers"])
		total_glb += int(r["glb_modules"])
	_check(total_fillers > 0, "no filler towers across 20 seeds")
	_check(total_glb > 0, "no GLB facade modules across 20 seeds")
	holder.queue_free()
