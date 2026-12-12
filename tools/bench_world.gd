extends SceneTree
## Бенчмарк + скриншоты мира без GPU.
## Запуск (окно нужно, headless не рендерит):
##   Godot_v4.7.2-stable_win64_console.exe --path . --script res://tools/bench_world.gd -- --out=<dir> [--tag=name]
## Для каждой точки печатает: fps, draw calls, примитивы, объекты, число узлов.

var game: Node3D
var courier: CharacterBody3D
var out_dir: String = "user://bench"
var tag: String = "run"
var flags: Array[String] = []

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--tag="):
			tag = a.substr(6)
		elif a.begins_with("--off="):
			for f in a.substr(6).split(","):
				flags.append(f)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var t0 := Time.get_ticks_msec()
	game = load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	var gm := root.get_node_or_null("GameManager")
	await _wait_frames(20)
	print("BENCH load_ms=%d" % (Time.get_ticks_msec() - t0))
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	var hud := game.get_node_or_null("HUD") as CanvasLayer
	if hud:
		hud.visible = false
	_apply_flags()
	courier = game.get_node("PlayerCourier") as CharacterBody3D
	courier.set_physics_process(false)
	var shots: Array = _shot_plan()
	for s in shots:
		courier.global_position = s["pos"]
		courier.rotation_degrees = Vector3(0.0, s["yaw"], 0.0)
		(courier.get_node("Head/Camera3D") as Camera3D).rotation_degrees = Vector3(s["pitch"], 0.0, 0.0)
		await _wait_frames(40)
		var fps_acc := 0.0
		var t_start := Time.get_ticks_usec()
		for _i in range(30):
			await process_frame
		var dt := float(Time.get_ticks_usec() - t_start) / 1000000.0
		fps_acc = 30.0 / maxf(dt, 0.0001)
		var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var prim := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var objs := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
		var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		var t_proc := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var t_phys := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		var vmem := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576
		print("BENCH %s %s fps=%.1f draw=%d prims=%d objs=%d nodes=%d vmem_mb=%d proc_ms=%.1f phys_ms=%.1f" % [tag, s["name"], fps_acc, dc, prim, objs, nodes, vmem, t_proc, t_phys])
		if flags.has("dump"):
			_dump_heavy(s["name"])
		var img := root.get_texture().get_image()
		img.save_png(out_dir.path_join("%s_%s.png" % [tag, s["name"]]))
	quit()

## --off=shadow,fog,lights,labels,mm,boxes — выключает подсистему для поиска узкого места.
func _apply_flags() -> void:
	var env := (game.get_node("WorldEnvironment") as WorldEnvironment).environment
	var sun := game.get_node("DirectionalLight3D") as DirectionalLight3D
	if flags.has("shadow"):
		sun.shadow_enabled = false
	if flags.has("fog"):
		env.fog_enabled = false
	for n in game.find_children("*", "", true, false):
		if flags.has("lights") and n is OmniLight3D:
			(n as OmniLight3D).visible = false
		if flags.has("labels") and n is Label3D:
			(n as Label3D).visible = false
		if flags.has("mm") and n is MultiMeshInstance3D:
			(n as MultiMeshInstance3D).visible = false
		if flags.has("boxes") and n is MeshInstance3D and n.name.begins_with("MergedBoxes"):
			(n as MeshInstance3D).visible = false

## Топ источников треугольников в радиусе видимости (без учёта фрустума).
func _dump_heavy(shot: String) -> void:
	var cam := courier.get_node("Head/Camera3D") as Camera3D
	var tally := {}
	for n in game.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if not gi.is_visible_in_tree():
			continue
		var d := cam.global_position.distance_to(gi.global_position)
		if gi.visibility_range_end > 0.0 and d > gi.visibility_range_end:
			continue
		if d < gi.visibility_range_begin:
			continue
		var mesh: Mesh = null
		var count := 1
		if gi is MultiMeshInstance3D:
			mesh = (gi as MultiMeshInstance3D).multimesh.mesh
			count = (gi as MultiMeshInstance3D).multimesh.instance_count
		elif gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
		if mesh == null:
			continue
		var tris := 0
		for si in mesh.get_surface_count():
			var idx = mesh.surface_get_arrays(si)[Mesh.ARRAY_INDEX]
			tris += (idx as PackedInt32Array).size() / 3 if idx != null else 0
		var key := "%s:%s:%s" % [gi.get_class(), mesh.resource_path.get_file() if mesh.resource_path != "" else str(mesh.get_instance_id()), gi.get_parent().name.left(24)]
		if gi is MeshInstance3D:
			key = "MI:%s" % gi.get_parent().name.left(30)
		tally[key] = int(tally.get(key, 0)) + tris * count
	var keys := tally.keys()
	keys.sort_custom(func(a, b): return tally[a] > tally[b])
	for k in keys.slice(0, 12):
		print("HEAVY %s %s tris=%d" % [shot, k, tally[k]])

func _shot_plan() -> Array:
	var cm := game.get_node_or_null("ChunkManager")
	if cm and cm.has_method("bench_shot_plan"):
		return cm.call("bench_shot_plan")
	return [
		{"name": "01_start", "pos": Vector3(0.0, 1.15, 4.5), "yaw": 0.0, "pitch": 0.0},
		{"name": "02_up", "pos": Vector3(0.0, 1.15, -40.0), "yaw": 20.0, "pitch": 45.0},
		{"name": "03_down_edge", "pos": Vector3(9.0, 1.15, -80.0), "yaw": -60.0, "pitch": -50.0},
		{"name": "04_lower", "pos": Vector3(0.0, -40.85, -412.0), "yaw": 0.0, "pitch": 0.0},
		{"name": "05_back", "pos": Vector3(0.0, 1.15, 180.0), "yaw": 180.0, "pitch": 5.0},
	]

func _wait_frames(count: int) -> void:
	for _i in range(count):
		await process_frame
