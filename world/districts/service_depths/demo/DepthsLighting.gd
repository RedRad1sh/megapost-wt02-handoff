extends RefCounted

const Depths := preload("res://world/districts/service_depths/PostServiceDepths.gd")


static func stage(parent: Node3D, kind: Depths.Kind) -> void:
	var shaft := kind == Depths.Kind.FREIGHT_VOID
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#282b27") if shaft else Color("#181b1a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#ccd2be") if shaft else Color("#c0ccc9")
	env.ambient_light_energy = .30 if shaft else .22
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color("#747c67") if shaft else Color("#343a37")
	env.fog_density = .0016 if shaft else .0019
	env.fog_height = -70.0 if shaft else -6.0
	env.fog_height_density = .00087 if shaft else 0.0
	world.environment = env
	parent.add_child(world)
	var ambient_key := DirectionalLight3D.new()
	ambient_key.rotation_degrees = Vector3(-43.0,36.0,0)
	ambient_key.light_color = Color("#e2e2cc") if shaft else Color("#d0dad4")
	ambient_key.light_energy = .32 if shaft else .49
	ambient_key.shadow_enabled = not shaft
	ambient_key.directional_shadow_max_distance = 78.0
	parent.add_child(ambient_key)
