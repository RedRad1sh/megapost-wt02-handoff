extends SceneTree
## Стенд зданий: строит ОДНО здание на пустой площадке и снимает его с 5 ракурсов.
## Запуск (нужно окно): --script res://tools/capture_building.gd -- <out_dir> <kind> <seed> [stage]
##   kind: corpus | tower | hub | stair_node
## Ракурсы: общий 3/4, фронт, сверху, изнутри (глаза на нижнем ярусе), порт-вид (взгляд из порта внутрь).



func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# load() в рантайме: Ladder/Elevator ссылаются на автозагрузки, которых нет при компиляции скрипта.
	var _Gen = load("res://world/gen/BuildingGen.gd")
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://capture_building"
	var kind: String = args[1] if args.size() > 1 else "corpus"
	var seed_value: int = int(args[2]) if args.size() > 2 else 1
	var stage: int = int(args[3]) if args.size() > 3 else 99
	DirAccess.make_dir_recursive_absolute(out_dir)
	var env := WorldEnvironment.new()
	env.environment = (load("res://world/MainGame.tscn") as PackedScene).instantiate().get_node("WorldEnvironment").environment
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 35, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(35, -150, 0)
	fill.light_energy = 0.42
	root.add_child(fill)
	var world := Node3D.new()
	root.add_child(world)
	var res: Dictionary = _Gen.build(world, kind, seed_value, Vector3.ZERO, stage)
	var size: Vector3 = res["size"]
	# Земля под пилонами (-25 м): без неё здание в пустоте «парит» и теряется масштаб.
	var gb = load("res://core/WorldBatch.gd").new()
	gb.box(Vector3(0, -25.5, 0), Vector3(400, 1, 400), load("res://world/WorldMaterials.gd").role("floor_dark", 4.0, 0.12), false)
	gb.commit(world)
	print("BUILT ", kind, " seed=", seed_value, " size=", size, " ports=", (res["ports"] as Array).size(), " ladders=", (res["ladders"] as Array).size(), " elevators=", (res["elevators"] as Array).size(), " stats=", res["stats"])
	var cam := Camera3D.new()
	cam.far = 3000.0
	cam.near = 0.1
	cam.fov = 68.0
	root.add_child(cam)
	cam.current = true
	var h := size.y
	var r := maxf(size.x, size.z)
	var fy := h * 0.4
	if kind == "hub":
		# Узел: габарит 48 м включает консоли и пилоны; кадрируем по самому кольцу и ярусам.
		r = 36.0
		fy = -2.0
	var shots := [
		["1_three_quarter", Vector3(r * 0.95, h * 0.75 + 4.0, r * 1.05), Vector3(0, fy, 0)],
		["2_front", Vector3(0, 6.0, r * 1.25), Vector3(0, h * 0.5, 0)],
		["3_top", Vector3(r * 0.35, h + r * 0.85, r * 0.55), Vector3(0, fy, 0)],
		["4_inside_low", Vector3(-r * 0.40, 1.7, -r * 0.40), Vector3(r * 0.3, 2.2, r * 0.3)],
		["5_port_view", Vector3(0, 1.7, r * 0.5 + 8.0), Vector3(0, 2.5, 0)],
		["6_side_low", Vector3(r * 1.1, 1.8, 0), Vector3(0, fy, 0)],
	]
	for _i in 6:
		await process_frame
	for sh in shots:
		cam.global_position = sh[1]
		cam.look_at(sh[2], Vector3.UP)
		for _i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var path: String = out_dir.path_join(("%s_%d_%s.png" if stage >= 99 else "%s_%d_s" + str(stage) + "_%s.png") % [kind, seed_value, sh[0]])
		img.save_png(path)
		print("SHOT ", path)
	print("CAPTURE DONE")
	quit(0)
