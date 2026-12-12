extends SceneTree
## Стенд сшивки зданий (build_cluster), процедурных вариаций по Almeida (variations),
## крупных структур (colossus_*) и мегаструктуры масштаба мини-города (megacity).
## Запуск (нужно окно):
##   --script res://tools/capture_cluster.gd -- <out_dir> cluster [seed]
##   --script res://tools/capture_cluster.gd -- <out_dir> megacity [seed]
##   --script res://tools/capture_cluster.gd -- <out_dir> variations [seed]
##   --script res://tools/capture_cluster.gd -- <out_dir> <colossus_kind> [seed]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var _Gen = load("res://world/gen/BuildingGen.gd")
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://capture_cluster"
	var mode: String = args[1] if args.size() > 1 else "cluster"
	var seed_value: int = int(args[2]) if args.size() > 2 else 1
	DirAccess.make_dir_recursive_absolute(out_dir)

	var env := WorldEnvironment.new()
	env.environment = (load("res://world/MainGame.tscn") as PackedScene).instantiate().get_node("WorldEnvironment").environment
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-36, 46, 0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 1600.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_bias = 0.03
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(28, -142, 0)
	fill.light_energy = 0.28
	root.add_child(fill)

	var world := Node3D.new()
	root.add_child(world)
	var gb = load("res://core/WorldBatch.gd").new()
	var floor_y := -25.5 if mode != "megacity" else -165.0
	gb.box(Vector3(0, floor_y, 0), Vector3(1600, 1, 1600), load("res://world/WorldMaterials.gd").role("floor_dark", 4.0, 0.12), false)
	gb.commit(world)

	var cam := Camera3D.new()
	cam.far = 4500.0
	cam.near = 0.1
	cam.fov = 68.0
	root.add_child(cam)
	cam.current = true

	var shots: Array = []
	if mode == "cluster":
		var res: Dictionary = _Gen.build_cluster(world, seed_value, Vector3.ZERO, true)
		print("CLUSTER BUILT buildings=", (res["buildings"] as Array).size(), " bridges=", res["stitch"]["bridges"].size(), " sealed=", res["stitch"]["sealed_ports"])
		shots = [
			["cluster_1_overview", Vector3(68.0, 58.0, 78.0), Vector3(8.0, 16.0, 14.0)],
			["cluster_2_top_stitching", Vector3(18.0, 114.0, 26.0), Vector3(14.0, 6.0, 14.0)],
			["cluster_3_bridge_closeup", Vector3(21.0, 11.5, 22.0), Vector3(0.0, 5.5, 0.0)],
			["cluster_4_stair_node_fixed", Vector3(28.0, 22.0, 62.0), Vector3(0.0, 11.0, 45.0)],
			["cluster_5_eye_upper_bridge", Vector3(24.0, 9.75, 0.0), Vector3(-12.0, 9.2, 0.0)],
			["cluster_6_colossus_lookup", Vector3(22.0, 2.2, 22.0), Vector3(0.0, 58.0, 0.0)],
		]
	elif mode == "megacity":
		env.environment.fog_enabled = true
		env.environment.fog_density = 0.0012
		var mc: Dictionary = _Gen.build_megacity(world, seed_value, Vector3.ZERO)
		print("MEGACITY BUILT megatowers=", mc["megatowers"], " stats=", mc["stats"])
		shots = [
			# 1. Взгляд муравья: камера в 5 м за спиной курьера (рост 1.85 м) на верхней консоли узла (y = 8 м, z = -18.5 м), смотрящего на 580-метровую стену мегагорода!
			["megacity_1_ant_courier_pov", Vector3(0.0, 10.1, -13.2), Vector3(0.0, 34.0, -110.0)],
			# 2. Широкая панорама каньона с уровня человеческой галереи (+12 м) сквозь Круглый Узел и Надвратный Колос на мегабашни:
			["megacity_2_canyon_human_scale", Vector3(32.0, 11.0, 42.0), Vector3(-10.0, 145.0, -120.0)],
			# 3. Общий эпический план всего мини-города (ширина 560 м, высота до 580 м):
			["megacity_3_epic_overview", Vector3(210.0, 185.0, 225.0), Vector3(0.0, 140.0, -85.0)],
			# 4. Вертикальное головокружение — взгляд со дна каньона почти вертикально вверх на нависающие тетрис-секции и мосты:
			["megacity_4_vertigo_lookup", Vector3(-18.0, 4.0, -18.0), Vector3(0.0, 280.0, -125.0)],
			# 5. Средний ярус (+135 м): паутина небесных мостов, висячих ротонд и по-кирпичиковых фасадов Almeida:
			["megacity_5_midtier_skybridges", Vector3(0.0, 135.0, 35.0), Vector3(0.0, 165.0, -120.0)],
		]
	elif mode == "megastructure":
		# ЦЕЛЬНАЯ УЖАСАЮЩАЯ МЕГАСТРУКТУРА «ПОЧТА» (по двум референсам): атмосферный грозовой свет + широкоугольная перспектива FOV 82–86°!
		env.environment.fog_enabled = true
		env.environment.fog_density = 0.0014
		env.environment.fog_light_color = Color(0.22, 0.25, 0.30)
		sun.light_energy = 0.95
		var ms: Dictionary = _Gen.build_megastructure(world, seed_value, Vector3.ZERO)
		print("MEGASTRUCTURE MONOLITH BUILT size=", ms["size"], " stats=", ms["stats"])
		shots = [
			# 1. Точный кадр редкого бастиона без надписей (FOV = 82°):
			["megastructure_1_reference_pov", Vector3(-2.6, 1.38, 76.2), Vector3(0.0, 114.0, -85.0), 82.0],
			# 2. Широкоугольная перспектива (FOV = 86°):
			["megastructure_2_wide_fov86", Vector3(-6.2, 1.45, 75.5), Vector3(6.0, 128.0, -85.0), 86.0],
			# 3. Взгляд ближе к чреву портала (FOV = 78°):
			["megastructure_3_portal_maw", Vector3(-12.0, 4.2, 18.0), Vector3(2.0, 88.0, -90.0), 78.0],
			# 4. Общий 3/4 план редкого бастиона (FOV = 74°):
			["megastructure_4_monolith_overview", Vector3(148.0, 56.0, 88.0), Vector3(0.0, 165.0, -115.0), 74.0],
		]
	elif mode == "hive_abyss":
		# МЕГАСТРУКТУРА 1: «Циклопический Улей-Бездна над бесконечным городом» (Референс 1)
		env.environment.fog_enabled = true
		env.environment.fog_density = 0.0011
		env.environment.fog_light_color = Color(0.24, 0.26, 0.30)
		sun.light_energy = 1.05
		var ha: Dictionary = _Gen.build_megastructure_hive_abyss(world, seed_value, Vector3.ZERO)
		print("HIVE ABYSS BUILT size=", ha["size"], " stats=", ha["stats"])
		shots = [
			# 1. Точный кадр по Референсу 1 (FOV = 82°): с мокрой крыши (y = 30.15 м) за спиной курьера (1.80 м) у ржавых перил, через бесконечное море зданий на 660-метровый Улей-Бездну!
			["hive_abyss_1_reference_pov", Vector3(-2.2, 30.15, 101.6), Vector3(10.0, 152.0, -285.0), 82.0],
			# 2. Широкоугольный взгляд от края крыши (FOV = 86°): контраст мокрой крыши, плотного кластера внизу и нависающего правого бастиона с виадуком:
			["hive_abyss_2_wide_rooftop_fov86", Vector3(2.4, 30.05, 101.2), Vector3(-2.0, 168.0, -285.0), 86.0],
			# 3. Взгляд над самым морем крыш кластера (FOV = 78°) на огненно-янтарную расщелину, ржавые трубы и миллионы ячеек-сот:
			["hive_abyss_3_city_sea_and_fissure", Vector3(-35.0, 56.0, -15.0), Vector3(12.0, 225.0, -285.0), 78.0],
			# 4. Крупный план верхней короны, асимметричного правого висячего бастиона на мостах-распорках и сплетения ржавых пневмотруб:
			["hive_abyss_4_crown_and_pipes_closeup", Vector3(95.0, 185.0, -75.0), Vector3(15.0, 355.0, -285.0), 74.0],
		]
	elif mode == "cleft_gate":
		# МЕГАСТРУКТУРА 3: «Рассечённый Монолит-Арка / Путевые Врата Бездны» (Референс 3)
		env.environment.fog_enabled = true
		env.environment.fog_density = 0.0013
		env.environment.fog_light_color = Color(0.25, 0.27, 0.31)
		sun.light_energy = 1.02
		var cg: Dictionary = _Gen.build_megastructure_cleft_gate(world, seed_value, Vector3.ZERO)
		print("CLEFT GATE BUILT size=", cg["size"], " stats=", cg["stats"])
		shots = [
			# 1. Точный кадр по Референсу 3 (FOV = 84°): строго по оси мокрого проспекта за спиной курьера (1.80 м) на нависающие челюсти Рассечённого Монолита и скрытые за аркой шпили!
			["cleft_gate_1_reference_pov", Vector3(0.0, 1.48, 76.5), Vector3(0.0, 155.0, -210.0), 84.0],
			# 2. Экстремальная широкоугольная перспектива снизу вверх (FOV = 86°): эффект «Хребтов Безумия» и нависающих ячеистых зубьев арки:
			["cleft_gate_2_wide_fov86", Vector3(-3.8, 1.42, 74.5), Vector3(0.0, 185.0, -210.0), 86.0],
			# 3. Взгляд ближе к створу ужасающей арки (FOV = 78°): ржавые фермы-мосты в поднебесье и призрачные шпили запретного города за расщелиной:
			["cleft_gate_3_arch_throat_mystery", Vector3(0.0, 8.5, -25.0), Vector3(0.0, 175.0, -220.0), 78.0],
			# 4. Панорамный диагональный ракурс над крышами каньона на готическо-бруталистские ступенчатые крылья и нависающую арку:
			["cleft_gate_4_monolith_wings", Vector3(-16.0, 52.0, 68.0), Vector3(0.0, 235.0, -210.0), 76.0],
		]
	elif mode == "variations":
		# Строим ряд из 4 разных seed для corpus, 4 разных seed для tower и 3 разных seed для stair_node:
		for i in 4:
			_Gen.build(world, "corpus", i + 1, Vector3(float(i - 1.5) * 34.0, 0.0, 0.0))
			_Gen.build(world, "tower", i + 1, Vector3(float(i - 1.5) * 38.0, 0.0, -56.0))
		for j in 3:
			_Gen.build(world, "stair_node", j + 1, Vector3(float(j - 1) * 34.0, 0.0, 56.0))
		shots = [
			["variations_1_corpus_row", Vector3(0.0, 28.0, 46.0), Vector3(0.0, 16.0, 0.0), 68.0],
			["variations_2_tower_row", Vector3(0.0, 42.0, -2.0), Vector3(0.0, 24.0, -56.0), 68.0],
			["variations_3_tetris_closeup", Vector3(-28.0, 26.0, 26.0), Vector3(-51.0, 22.0, 0.0), 68.0],
			["variations_4_stair_node_row", Vector3(0.0, 22.0, 96.0), Vector3(0.0, 8.0, 56.0), 68.0],
			["variations_5_stair_doors_closeup", Vector3(-16.0, 12.5, 74.0), Vector3(-34.0, 5.5, 55.0), 65.0],
		]
	else:
		var col: Dictionary = _Gen.build_colossus(world, mode, seed_value, Vector3.ZERO)
		_Gen.build(world, "corpus", seed_value, Vector3(0.0, 0.0, 44.0))
		var sz: Vector3 = col["size"]
		var r := maxf(sz.x, sz.z)
		var h := sz.y
		print("COLOSSUS BUILT ", mode, " size=", sz, " stats=", col["stats"])
		shots = [
			["%s_1_hero" % mode, Vector3(r * 0.92, h * 0.52, r * 1.05), Vector3(0.0, h * 0.38, 0.0)],
			["%s_2_low_lookup" % mode, Vector3(18.0, 2.2, 38.0), Vector3(0.0, h * 0.55, 0.0)],
			["%s_3_side_scale" % mode, Vector3(r * 1.15, 18.0, 22.0), Vector3(0.0, h * 0.35, 12.0)],
		]

	for _i in 6:
		await process_frame
	for sh in shots:
		cam.fov = float(sh[3]) if sh.size() > 3 else 68.0
		cam.global_position = sh[1]
		cam.look_at(sh[2], Vector3.UP)
		for _i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var path: String = out_dir.path_join("%s.png" % sh[0])
		img.save_png(path)
		print("SHOT ", path)
	print("CAPTURE DONE")
	quit(0)
