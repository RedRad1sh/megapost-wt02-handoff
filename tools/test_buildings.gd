extends SceneTree
## Headless-тест стенда зданий (BuildingGen): детерминизм, порты, пол под каждым портом, проходимость.
## Запуск: --headless --script res://tools/test_buildings.gd ; печатает BUILDINGS PASS / BUILDINGS FAIL.
## Классы проекта по имени не упоминаются: скрипт компилируется до автозагрузок.

var _fails: Array[String] = []
var _space: PhysicsDirectSpaceState3D


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)


func _initialize() -> void:
	_run.call_deferred()


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	return _space.intersect_ray(q)


func _run() -> void:
	var gen = load("res://world/gen/BuildingGen.gd")
	var cat = load("res://world/gen/ModuleCatalog.gd")
	var world := Node3D.new()
	root.add_child(world)
	var ids: Array = (cat.MODULES as Dictionary).keys()
	for id in ids:
		_check(bool((cat.info(id) as Dictionary).get("ok", false)), "catalog module %s failed to load" % id)
	var built := {}
	var slot := 0
	for kind in gen.KINDS:
		for seed_value in [1, 2, 3, 4, 5, 6]:
			var origin := Vector3(slot * 200.0, 0, 0)
			slot += 1
			var res: Dictionary = gen.build(world, kind, seed_value, origin)
			built["%s/%d" % [kind, seed_value]] = {"res": res, "origin": origin}
			_check((res["ports"] as Array).size() >= 2, "%s/%d has < 2 ports" % [kind, seed_value])
			_check(bool(res["node"] is Node3D), "%s/%d no node" % [kind, seed_value])
	await physics_frame
	await physics_frame
	_space = root.get_world_3d().direct_space_state
	for key in built:
		var e: Dictionary = built[key]
		var origin: Vector3 = e["origin"]
		for port in (e["res"]["ports"] as Array):
			# Пол под портом: точка на 1.5 м внутрь от порта на уровне порта.
			var d: Vector3 = port["dir"]
			var p: Vector3 = origin + (port["pos"] as Vector3) - d * 1.5
			var hit := _ray(p + Vector3.UP * 1.0, p + Vector3.DOWN * 1.5)
			_check(not hit.is_empty(), "%s: no floor 1.5 m inside port %s at level %.1f" % [key, d, float(port["level"])])
			# Проём порта свободен по ходу движения на уровне груди.
			var chest := origin + (port["pos"] as Vector3) + Vector3.UP * 1.2
			var block := _ray(chest - d * 6.0, chest + d * 6.0)
			_check(block.is_empty(), "%s: port %s blocked at chest height by %s" % [key, d, block.get("collider")])
	# Детерминизм: повторная постройка с тем же seed даёт ту же статистику.
	for kind in gen.KINDS:
		var a: Dictionary = gen.build(world, kind, 3, Vector3(0, 500, 0))
		var b: Dictionary = gen.build(world, kind, 3, Vector3(0, 500, 0))
		_check(str(a["stats"]) == str(b["stats"]), "%s not deterministic: %s vs %s" % [kind, a["stats"], b["stats"]])
	# Разнообразие: корпуса с разными seed используют >= 3 разных модуля (по числу боксов/инстансов).
	var mods := {}
	for sv in [1, 2, 3, 4, 5, 6]:
		for m in ((built["corpus/%d" % sv]["res"] as Dictionary)["modules"] as Array):
			mods[str(m)] = true
	_check(mods.size() >= 5, "corpus variety too low (modules+orientations): %s" % str(mods.keys()))
	# Сшивка квартала (build_cluster) + сверхструктура: мосты на уровнях 0 и 8 м проходимы насквозь.
	var cl: Dictionary = gen.build_cluster(world, 1, Vector3(0, 1200, 0), true)
	await physics_frame
	await physics_frame
	_space = root.get_world_3d().direct_space_state
	var bridges: Array = (cl["stitch"] as Dictionary)["bridges"]
	_check(bridges.size() >= 8, "cluster stitched too few bridges: %d" % bridges.size())
	var upper_bridges := 0
	for br in bridges:
		var mid_w: Vector3 = Vector3(0, 1200, 0) + (br["mid"] as Vector3)
		var hit_m := _ray(mid_w + Vector3.UP * 1.0, mid_w + Vector3.DOWN * 1.5)
		_check(not hit_m.is_empty(), "bridge at %s has no floor at midpoint" % [br["mid"]])
		var fa: Vector3 = Vector3(0, 1200, 0) + (br["from"] as Vector3) + Vector3.UP * 1.2
		var fb: Vector3 = Vector3(0, 1200, 0) + (br["to"] as Vector3) + Vector3.UP * 1.2
		var blk := _ray(fa, fb)
		_check(blk.is_empty(), "bridge %s -> %s blocked at chest height by %s" % [br["from"], br["to"], blk.get("collider")])
		if float(br["level"]) >= 7.5:
			upper_bridges += 1
	_check(upper_bridges >= 4, "cluster has too few upper-tier (8 m) bridges: %d" % upper_bridges)
	if _fails.is_empty():
		print("BUILDINGS PASS")
		quit(0)
	else:
		print("BUILDINGS FAIL (%d) " % _fails.size(), "; ".join(_fails.slice(0, 30)))
		quit(1)
