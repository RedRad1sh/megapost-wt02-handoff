extends SceneTree
## Headless-проба стриминга: ведёт курьера по маршруту (прямо, разворот туда-обратно через
## границу ячейки, подъём, резкие повороты камеры) и считает:
##   * thrash  — корень чанка исчез и снова появился (под тем же именем) меньше чем за 4 с;
##   * churn   — всего добавлений/удалений корней чанков на 100 м пути;
##   * holes   — кадры, когда под курьером нет пола (луч вниз);
##   * frame   — p50/p95/max времени кадра (headless: в основном генерация).
## Запуск: Godot --headless --path . --script res://tools/probe_stream_flicker.gd
## Пишет одну строку "FLICKER ..." и выходит с кодом 0 (или 1, если thrash/holes > 0 при --strict).

const ROOT_GROUPS := ["Cells", "BaseCoverage", "Macroblocks"]
const THRASH_WINDOW_MS := 4000

var _seen: Dictionary = {}       # name -> true (видим в прошлом кадре)
var _removed_at: Dictionary = {} # name -> msec
var _thrash := 0
var _thrash_names: Dictionary = {}
var _adds := 0
var _removes := 0
var _holes := 0
var _frame_ms: Array[float] = []


func _initialize() -> void:
	_run.call_deferred()


func _roots(streamer: Node) -> Dictionary:
	var out := {}
	for group in ROOT_GROUPS:
		var holder := streamer.get_node_or_null(group)
		if holder == null:
			continue
		for child in holder.get_children():
			if child is Node3D and (child as Node3D).visible:
				out[_chunk_key(String(child.name))] = true
	return out


## Shell_/Cell_/Macro_/MacroProxy_ одного места — один и тот же чанк для глаза игрока.
func _chunk_key(name: String) -> String:
	for prefix in ["MacroProxy_", "Macro_", "Shell_", "Cell_"]:
		if name.begins_with(prefix):
			return ("M" if prefix.begins_with("Macro") else "C") + name.trim_prefix(prefix)
	return name


var _geom_removed := 0
var _streamer_ref: Node
var _geom_where: Dictionary = {}


func _on_node_removed(node: Node) -> void:
	if node is GeometryInstance3D and _streamer_ref != null and _streamer_ref.is_ancestor_of(node):
		_geom_removed += 1
		var path := String(_streamer_ref.get_path_to(node)).split("/")
		var key := "/".join(path.slice(0, mini(2, path.size())))
		key = key.rstrip("0123456789_-")
		_geom_where[key] = int(_geom_where.get(key, 0)) + 1


func _sample(streamer: Node) -> void:
	var now := Time.get_ticks_msec()
	var current := _roots(streamer)
	for name in current:
		if not _seen.has(name):
			_adds += 1
			if _removed_at.has(name) and now - int(_removed_at[name]) < THRASH_WINDOW_MS:
				_thrash += 1
				_thrash_names[name] = int(_thrash_names.get(name, 0)) + 1
	for name in _seen:
		if not current.has(name):
			_removes += 1
			_removed_at[name] = now
	_seen = current


func _floor_under(game: Node3D, pos: Vector3, ex: Array[RID]) -> bool:
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.0, pos + Vector3.DOWN * 3.0)
	q.exclude = ex
	return not game.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _run() -> void:
	var strict := OS.get_cmdline_user_args().has("--strict")
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	var streamer := game.get_node("WorldStreamer")
	# A/B: --legacy подменяет стример старой версией (tools/legacy/WorldStreamerLegacy.gd).
	if OS.get_cmdline_user_args().has("--legacy"):
		streamer.set_script(load("res://tools/legacy/WorldStreamerLegacy.gd"))
		streamer.set("player", game.get_node("PlayerCourier"))
		streamer.set("world_environment", game.get_node("WorldEnvironment"))
		streamer.set("directional_light", game.get_node("DirectionalLight3D"))
	root.add_child(game)
	if OS.get_cmdline_user_args().has("--no-cache") and streamer.get("cells") != null:
		streamer.get("cells").set("cache_limit", 0)
		streamer.get("macros").set("cache_limit", 0)
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var started := Time.get_ticks_msec()
	while not bool(streamer.get("stream_ready")):
		await process_frame
		if Time.get_ticks_msec() - started > 120000:
			print("FLICKER FAIL startup timeout")
			quit(1)
			return
	var startup_ms := Time.get_ticks_msec() - started
	if streamer.has_method("debug_stats"):
		print("FLICKER startup_stats=", streamer.call("debug_stats"))
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	# Даём миру устояться, затем ведём курьера сами (физика игрока отключена — двигаем вручную).
	for i in 120:
		await process_frame
	courier.set_physics_process(false)
	courier.set_process_unhandled_input(false)
	var head := courier.get_node_or_null("Head") as Node3D
	var start := Vector3.ZERO
	# Маршрут: [смещение от старта, скорость м/с]. Узлы магистрали — каждые 96 м по X/Z.
	var route: Array = [
		[Vector3(0, 0, 0), 0.0],
		[Vector3(60, 0, 0), 6.0],      # вдоль пролёта
		[Vector3(84, 0, 0), 6.0],
		[Vector3(60, 0, 0), 6.0],      # туда-обратно через границу ячейки (x=72 -> 3/4 ячейки)
		[Vector3(84, 0, 0), 6.0],
		[Vector3(60, 0, 0), 6.0],
		[Vector3(96, 0, 0), 6.0],      # до следующего узла
		[Vector3(96, 0, 96), 9.0],     # бег вдоль Z
		[Vector3(96, 24, 96), 3.0],    # подъём на ярус (лестница)
		[Vector3(0, 24, 96), 9.0],
		[Vector3(0, 0, 0), 9.0],
	]
	_seen = _roots(streamer)
	_streamer_ref = streamer
	node_removed.connect(_on_node_removed)
	var ex: Array[RID] = [courier.get_rid()]
	var travelled := 0.0
	var pos := start
	var yaw := 0.0
	var last := Time.get_ticks_usec()
	for i in range(1, route.size()):
		var target: Vector3 = start + (route[i][0] as Vector3)
		var speed: float = route[i][1]
		while pos.distance_to(target) > 0.05:
			var dt := 1.0 / 60.0
			var step := minf(speed * dt, pos.distance_to(target))
			pos = pos.move_toward(target, step)
			travelled += step
			courier.global_position = pos + Vector3.UP * 1.1
			# Резкие повороты головы: проверка, что разворот камеры не рушит постройку.
			yaw += dt * 2.4
			if head:
				courier.rotation.y = sin(yaw) * PI
			await process_frame
			var now := Time.get_ticks_usec()
			_frame_ms.append(float(now - last) / 1000.0)
			last = now
			_sample(streamer)
			# Пол проверяем только на узлах/пролётах (y кратно ярусу, на трассе маршрута).
			var node_xz := Vector2(snappedf(pos.x, 96.0), snappedf(pos.z, 96.0))
			if absf(fposmod(pos.y, 24.0)) < 0.01 and Vector2(pos.x, pos.z).distance_to(node_xz) < 3.0:
				if not _floor_under(game, pos + Vector3.UP * 0.2, ex):
					_holes += 1
	var walk_geom := _geom_removed
	print("FLICKER walk_removed_by=", _geom_where)
	if streamer.has_method("debug_stats"):
		print("FLICKER walk_stats=", streamer.call("debug_stats"))
	# Ждём, пока стример доделает очередь (если умеет об этом сообщать), затем стоим 3 с:
	# устоявшийся мир не должен ничего пересобирать.
	var settle_start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - settle_start < 30000:
		if streamer.has_method("is_settled"):
			if streamer.call("is_settled"):
				break
		elif Time.get_ticks_msec() - settle_start > 5000:
			break
		await process_frame
		_sample(streamer)
	print("FLICKER settle_after_walk_ms=", Time.get_ticks_msec() - settle_start)
	_geom_where.clear()
	var idle_adds := _adds
	var idle_removes := _removes
	var idle_geom_start := _geom_removed
	for i in 180:
		await process_frame
		_sample(streamer)
	var idle_churn := (_adds - idle_adds) + (_removes - idle_removes) + (_geom_removed - idle_geom_start)
	var geometry := 0
	var triangles_hint := 0
	for node in streamer.find_children("*", "GeometryInstance3D", true, false):
		if (node as GeometryInstance3D).is_visible_in_tree():
			geometry += 1
	print("FLICKER end_geometry_nodes=%d mem_mb=%.0f nodes=%d" % [geometry, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	if streamer.has_method("debug_stats"):
		print("FLICKER end_stats=", streamer.call("debug_stats"))
	var sorted := _frame_ms.duplicate()
	sorted.sort()
	var p50: float = sorted[int(sorted.size() * 0.5)]
	var p95: float = sorted[int(sorted.size() * 0.95)]
	var worst: float = sorted[sorted.size() - 1]
	var top_thrash: Array = _thrash_names.keys()
	top_thrash.sort_custom(func(a, b): return int(_thrash_names[a]) > int(_thrash_names[b]))
	print("FLICKER startup_ms=%d path_m=%.0f thrash=%d churn_per_100m=%.1f geom_removed_per_100m=%.1f idle_churn=%d holes=%d frame_p50=%.1f p95=%.1f max=%.1f" % [
		startup_ms, travelled, _thrash, float(_adds + _removes) * 100.0 / maxf(travelled, 1.0), float(walk_geom) * 100.0 / maxf(travelled, 1.0), idle_churn, _holes, p50, p95, worst])
	print("FLICKER idle_removed_by=", _geom_where)
	if not top_thrash.is_empty():
		print("FLICKER thrash_examples=", top_thrash.slice(0, 8))
	quit(1 if strict and (_thrash > 0 or _holes > 0 or idle_churn > 0) else 0)
