extends RefCounted

# [fog tint, ambient tint, density, height density, ambient, key energy, key angle]
const PROFILES := {
	"ribwell": [Color("#56615b"),Color("#c9d3c9"),.0040,.0014,.30,.48,Vector3(-38,28,0)],
	"transfer": [Color("#9aabba"),Color("#d2e2ee"),.0034,.0012,.34,.47,Vector3(-58,-36,0)],
	"slit": [Color("#5c6054"),Color("#d4d6c5"),.0038,.0011,.26,.40,Vector3(-44,-31,0)],
	"balance": [Color("#5f5852"),Color("#d9c3ab"),.0034,.0015,.23,.54,Vector3(-36,41,0)],
	"relay": [Color("#777c68"),Color("#d3dcca"),.0045,.0022,.24,.37,Vector3(-53,-48,0)],
}


static func build(parent: Node3D, kind: String) -> void:
	var profile: Array = PROFILES[kind]
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = profile[0]
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = profile[1]
	env.ambient_light_energy = profile[4]
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = profile[0]
	env.fog_density = profile[2]
	env.fog_height = -30.0
	env.fog_height_density = profile[3]
	world.environment = env
	parent.add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = profile[6]
	key.light_color = profile[1].lightened(.38)
	key.light_energy = profile[5]
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 67.0
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	parent.add_child(key)
