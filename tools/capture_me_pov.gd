extends SceneTree
## Руки и тело от первого лица на живом курьере (настоящий ввод): стойка, бег, спринт, присед, взгляд вниз. Окном.
## Godot --path . --resolution 1280x720 --script res://tools/capture_me_pov.gd -> res://captures/me_pov_*.png


func _initialize() -> void:
	_run.call_deferred()


func _box(world: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	bm.material = mat
	mi.mesh = bm
	b.add_child(mi)
	b.position = pos
	world.add_child(b)


func _shot(name: String) -> void:
	for _i in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://captures/me_pov_%s.png" % name))
	print("SHOT ", name)


func _hold(actions: Array, frames: int) -> void:
	for a in ["move_forward", "sprint", "crouch"]:
		if a in actions:
			Input.action_press(a)
		else:
			Input.action_release(a)
	for _i in frames:
		await physics_frame


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.7, 0.85)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	_box(world, Vector3(0, -0.5, -60), Vector3(40, 1, 140), Color(0.75, 0.75, 0.72))
	_box(world, Vector3(-3.0, 3, -60), Vector3(0.6, 6, 140), Color(0.35, 0.45, 0.55))
	var c := (load("res://player/PlayerCourier.tscn") as PackedScene).instantiate() as CharacterBody3D
	world.add_child(c)
	c.position = Vector3(0, 0.05, 0)
	for _i in 30:
		await physics_frame
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var cam := c.get_node("Head/Camera3D") as Camera3D
	await _hold([], 40)
	await _shot("idle")
	await _hold(["move_forward"], 50)
	await _shot("walk")
	await _hold(["move_forward", "sprint"], 100)
	await _shot("sprint")
	await _hold(["move_forward", "sprint"], 9)
	await _shot("sprint_b")
	await _hold([], 60)
	await _hold(["crouch"], 60)
	await _shot("crouch")
	await _hold([], 15)
	await _shot("crouch_up")
	await _hold([], 40)
	cam.rotation.x = deg_to_rad(-70.0)
	await _hold([], 30)
	await _shot("down")
	quit(0)
