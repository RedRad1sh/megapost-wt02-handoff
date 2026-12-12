extends SceneTree
## Стенд материалов: ряд кубов 3×3×3 м, по одному на роль CC0-материала, при том же свете и камере, что в игре.
## Запуск (нужно окно): --script res://tools/capture_materials.gd -- <out_dir> [tile_m]
## Для каждой роли снимает общий план (все кубы) и крупный план (стена куба с расстояния 2.5 м).

const ROLES := [
	"wall_dark", "wall_dark2", "wall_hero", "wall_board", "wall_panel", "pillar",
	"floor_dark", "floor_damp", "floor_worn", "ceiling",
	"steel_structural", "steel_dark", "steel_rust", "girder_sooty", "bulkhead",
	"deck_plate", "grating", "railing", "rail_worn", "conduit",
	"pipe_gunmetal", "pipe_straps", "pipe_banded",
	"corrugated_grey", "corrugated_dark", "corrugated_rust",
	"painted_panel", "painted_dirty", "rust_dark",
]

const TARGETS := {
	"wall_dark": 0.13, "wall_dark2": 0.13, "wall_hero": 0.16, "wall_board": 0.17, "wall_panel": 0.16, "pillar": 0.13,
	"floor_dark": 0.17, "floor_damp": 0.15, "floor_worn": 0.15, "ceiling": 0.11,
	"steel_structural": 0.12, "steel_dark": 0.10, "steel_rust": 0.10, "girder_sooty": 0.09, "bulkhead": 0.10,
	"deck_plate": 0.10, "grating": 0.07, "railing": 0.10, "rail_worn": 0.10, "conduit": 0.12,
	"pipe_gunmetal": 0.11, "pipe_straps": 0.12, "pipe_banded": 0.12,
	"corrugated_grey": 0.13, "corrugated_dark": 0.12, "corrugated_rust": 0.10,
	"painted_panel": 0.14, "painted_dirty": 0.12, "rust_dark": 0.08,
}


func _initialize() -> void:
	_run.call_deferred()


func _box(world: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var batch = load("res://core/WorldBatch.gd").new()
	batch.box(pos, size, mat, false)
	batch.commit(world)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://capture_materials"
	var tile: float = float(args[1]) if args.size() > 1 else 2.0
	DirAccess.make_dir_recursive_absolute(out_dir)
	var mats = load("res://world/WorldMaterials.gd")
	var main := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	var env := WorldEnvironment.new()
	env.environment = main.get_node("WorldEnvironment").environment
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 25, 0)
	sun.light_energy = 1.25
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(35, -150, 0)
	fill.light_energy = 0.42
	root.add_child(fill)
	main.free()
	var world := Node3D.new()
	root.add_child(world)
	var cols := 6
	for i in ROLES.size():
		var m: Material = mats.role(ROLES[i], tile, TARGETS.get(ROLES[i], 0.14))
		var cx := float(i % cols) * 4.0
		var cz := -float(i / cols) * 4.0
		_box(world, Vector3(cx, 1.5, cz), Vector3(3.0, 3.0, 3.0), m)
		_box(world, Vector3(cx, -0.1, cz), Vector3(3.6, 0.2, 3.6), mats.role("floor_dark", 3.0, 0.08))
	var cam := Camera3D.new()
	cam.far = 500.0
	cam.fov = 60.0
	root.add_child(cam)
	cam.current = true
	for _i in 6:
		await process_frame
	var rows := (ROLES.size() + cols - 1) / cols
	cam.global_position = Vector3(10.0, 16.0, 11.0)
	cam.look_at(Vector3(10.0, 0.5, -float(rows - 1) * 2.0), Vector3.UP)
	for _i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join("_overview.png"))
	for i in ROLES.size():
		var cx := float(i % cols) * 4.0
		var cz := -float(i / cols) * 4.0
		cam.global_position = Vector3(cx + 0.6, 1.8, cz + 4.4)
		cam.look_at(Vector3(cx, 1.6, cz + 1.5), Vector3.UP)
		for _i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out_dir.path_join("%02d_%s.png" % [i, ROLES[i]]))
		print("SHOT ", ROLES[i])
	print("CAPTURE DONE")
	quit(0)
