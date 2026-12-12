extends Node3D

const District := preload("res://world/districts/maintenance_canyon/PostalCanyon.gd")
const Walker := preload("res://world/districts/maintenance_canyon/demo/CanyonWalker.gd")

@export var world_seed := 418273
@export_range(1, 5, 1) var section_radius := 3

var spawn: Marker3D


func _ready() -> void:
	lighting(self)
	for index in range(-section_radius, section_radius + 1):
		var result := District.build_section(self, world_seed, index)
		if index == 0:
			spawn = result.spawn
	var player := Walker.new()
	add_child(player)
	player.start_at(spawn.global_transform)
	var hint := Label.new()
	hint.position = Vector2(20, 18)
	hint.text = "WASD  Move     Mouse  Look     Esc  Release mouse     R  Return"
	hint.add_theme_color_override("font_shadow_color", Color("#131a22"))
	hint.add_theme_constant_override("shadow_offset_x", 1)
	hint.add_theme_constant_override("shadow_offset_y", 2)
	add_child(hint)


static func lighting(parent: Node3D) -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#9faeb6")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#afc2d8")
	environment.ambient_light_energy = 0.48
	environment.fog_enabled = true
	environment.fog_light_color = Color("#7c91a3")
	environment.fog_density = 0.00555
	environment.fog_sky_affect = 0.10
	world.environment = environment
	parent.add_child(world)
	var sky := DirectionalLight3D.new()
	sky.rotation_degrees = Vector3(-57.0, -45.0, 0.0)
	sky.light_energy = 0.98
	sky.light_color = Color("#e2e2d6")
	sky.shadow_enabled = true
	sky.directional_shadow_max_distance = 185.0
	parent.add_child(sky)
	var bounced := DirectionalLight3D.new()
	bounced.rotation_degrees = Vector3(-23.0, 120.0, 0.0)
	bounced.light_energy = 0.24
	bounced.light_color = Color("#a6bbd7")
	parent.add_child(bounced)
