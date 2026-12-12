extends SceneTree
## Снимки дрона-сканера с разных сторон: понять ориентацию модели и как лежат текстуры.
## Godot --path . --resolution 800x600 --script res://tools/capture_scanner_model.gd

const SCENE := "res://assets/models/scanner/service/scanner_service.gltf"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.10, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.66, 0.75)
	env.ambient_light_energy = 1.6
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38.0, 40.0, 0.0)
	key.light_energy = 2.0
	stage.add_child(key)

	var drone: Node3D = (load(SCENE) as PackedScene).instantiate() as Node3D
	stage.add_child(drone)
	var anim: AnimationPlayer = drone.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim != null:
		anim.play("Drone_Hover_Scan")
		anim.seek(1.0, true)
	await process_frame

	var cam := Camera3D.new()
	cam.fov = 40.0
	stage.add_child(cam)
	cam.current = true

	var views := [
		[Vector3(0, 0.5, 2.6), "model_front_minus_z.png"],   # смотрим с +Z
		[Vector3(0, 0.5, -2.6), "model_back.png"],
		[Vector3(2.6, 0.5, 0), "model_side_x.png"],
		[Vector3(0, 2.4, 0.01), "model_top.png"],
	]
	for v in views:
		cam.global_position = v[0]
		cam.look_at(Vector3(0, 0.5, 0), Vector3.UP if abs(v[0].y - 2.4) > 0.1 else Vector3.FORWARD)
		for _i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("res://captures/" + String(v[1]))
		print("saved ", v[1])
	quit(0)
