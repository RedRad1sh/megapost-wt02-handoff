extends SceneTree
## Изолированный фасадный стенд: два типовых блока из текущих материалов и FacadeDetailKit.
const Detail = preload("res://world/gen/FacadeDetailKit.gd")
const Mats = preload("res://world/WorldMaterials.gd")
const Batch = preload("res://core/WorldBatch.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var batch := Batch.new()
	batch.box(Vector3(0, 3, -0.65), Vector3(15, 7, 0.9), Mats.mega_concrete_board(), false)
	for i in 4:
		Detail.window(batch, Vector3(-5.2 + float(i) * 3.45, 3.4, 0), Vector3.BACK, 2.0, 2.6, i)
	var host := Node3D.new()
	root.add_child(host)
	batch.commit(host)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.09, 0.12, 0.16)
	sm.sky_horizon_color = Color(0.42, 0.46, 0.49)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.reflected_light_source = 2
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	root.add_child(we)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -30, 0)
	light.light_energy = 1.4
	root.add_child(light)
	var camera := Camera3D.new()
	camera.position = Vector3(6.5, 4.4, 14)
	camera.fov = 63
	root.add_child(camera)
	camera.look_at(Vector3(0, 3, 0), Vector3.UP)
	camera.current = true
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var out: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://facade_kit.png"
	root.get_texture().get_image().save_png(out)
	print("FACADE PREVIEW ", out)
	quit()
