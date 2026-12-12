extends SceneTree
## Снимает отдельный render-preview экспортированного mailbox-wall.glb.

const MODEL_PATH := "res://assets/models/props/numbered_mailbox_wall_module.glb"
const OUTPUT_PATH := "res://docs/previews/mailbox_wall_demo.png"

func _initialize() -> void:
	var world := Node3D.new()
	world.name = "MailboxWallPreview"
	root.add_child(world)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.018, 0.025, 0.032)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.48, 0.55)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env_node.environment = env
	world.add_child(env_node)

	var model := load(MODEL_PATH).instantiate() as Node3D
	world.add_child(model)
	model.position = Vector3(0.0, -2.55, 0.0)

	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(16.0, 0.18, 4.5)
	var floor := MeshInstance3D.new()
	floor.mesh = floor_mesh
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.075, 0.09, 0.10)
	floor_mat.roughness = 0.86
	floor.material_override = floor_mat
	floor.position = Vector3(0.0, -2.65, 0.25)
	world.add_child(floor)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-28.0, -32.0, 0.0)
	key.light_color = Color(0.76, 0.86, 1.0)
	key.light_energy = 1.4
	key.shadow_enabled = true
	world.add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.0, 3.0, -4.0)
	fill.light_color = Color(1.0, 0.42, 0.16)
	fill.light_energy = 2.0
	fill.omni_range = 9.0
	world.add_child(fill)

	var camera := Camera3D.new()
	camera.fov = 43.0
	camera.position = Vector3(0.0, 1.4, -13.2)
	camera.rotation_degrees = Vector3(-6.0, 180.0, 0.0)
	world.add_child(camera)
	await process_frame
	camera.current = true

	for _i in range(12):
		await process_frame
	var viewport_texture := root.get_texture()
	if viewport_texture == null:
		printerr("Preview viewport texture is unavailable")
		quit(1)
		return
	var image := viewport_texture.get_image()
	image.save_png(OUTPUT_PATH)
	print("Saved ", OUTPUT_PATH)
	quit()
