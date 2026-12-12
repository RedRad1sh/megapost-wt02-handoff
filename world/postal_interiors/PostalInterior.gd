extends Node3D
## Mounts the GLB, then creates simple collision and lights in Godot coordinates.

@export var geometry: PackedScene
@export var location_id: String

const Profiles := preload("InteriorData.gd")

var info: Dictionary
var atmosphere: Environment


static func open(id: String) -> Node3D:
	if not Profiles.ROOMS.has(id):
		return null
	var packed := load("res://world/postal_interiors/" + id + ".tscn") as PackedScene
	if packed == null:
		push_error("Cannot load postal interior " + id)
		return null
	return packed.instantiate()


func _ready() -> void:
	info = JSON.parse_string(Profiles.ROOMS[location_id])
	var model := geometry.instantiate()
	add_child(model)
	_set_surface_sampling(model)
	_build_runtime()


func _set_surface_sampling(model: Node) -> void:
	var seen := {}
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null:
			continue
		for index in node.mesh.get_surface_count():
			var mat := node.get_active_material(index) as BaseMaterial3D
			if mat != null and not seen.has(mat):
				# Preserve high-frequency details at grazing angles along floors and walls.
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				seen[mat] = true


static func vec(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


func _build_runtime() -> void:
	var body := StaticBody3D.new()
	body.name = "EnvironmentCollision"
	add_child(body)
	for entry: Dictionary in info.colliders:
		var shape := CollisionShape3D.new()
		if entry.has("hull"):
			var hull := ConvexPolygonShape3D.new()
			var points := PackedVector3Array()
			for point: Array in entry.hull:
				points.append(vec(point))
			hull.points = points
			shape.shape = hull
		else:
			var box := BoxShape3D.new()
			box.size = vec(entry.s)
			shape.shape = box
			shape.position = vec(entry.p)
			shape.rotation.y = entry.yaw
		body.add_child(shape)

	var lighting := Node3D.new()
	lighting.name = "FixtureLighting"
	add_child(lighting)
	for entry: Dictionary in info.lights:
		var light := OmniLight3D.new()
		light.position = vec(entry.p)
		light.light_color = Color(entry.color[0], entry.color[1], entry.color[2])
		light.light_energy = entry.energy
		light.omni_range = entry.range
		light.omni_attenuation = 1.62
		light.shadow_enabled = entry.shadow
		lighting.add_child(light)

	atmosphere = Environment.new()
	atmosphere.background_mode = Environment.BG_COLOR
	atmosphere.background_color = Color("#141716")
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	atmosphere.ambient_light_color = Color("#a5b2ae") if info.id == "bureau" else Color("#b9b69d")
	atmosphere.ambient_light_energy = .18 if info.id == "bureau" else .22
	# CPU/GPU fog is optional. The current city demo uses the Compatibility renderer.
	atmosphere.fog_enabled = true
	atmosphere.fog_light_color = Color("#31404a") if info.id == "bureau" else Color("#31332a")
	atmosphere.fog_density = .013 if info.id == "archive" else .007
	if info.has("sky"):
		_build_open_air(lighting, info.sky == "courier")


func _build_open_air(lighting: Node3D, courier: bool) -> void:
	atmosphere.background_mode = Environment.BG_COLOR
	atmosphere.background_color = Color("#566775") if courier else Color("#303c3e")
	atmosphere.ambient_light_color = Color("#a3b0b3") if courier else Color("#adb9b3")
	atmosphere.ambient_light_energy = .31 if courier else .23
	atmosphere.fog_light_color = Color("#46555d") if courier else Color("#414a48")
	atmosphere.fog_density = .013 if courier else .019
	var light := DirectionalLight3D.new()
	light.name = "UpperShaftLight"
	light.rotation_degrees = Vector3(-62.0,-36.0,13.0)
	light.light_energy = .68 if courier else .57
	light.light_color = Color("#bbc7cf") if courier else Color("#c5c8bb")
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 110.0
	lighting.add_child(light)


func spawn_at() -> Vector3:
	return to_global(vec(info.spawn))


func elevator_at() -> Vector3:
	return to_global(vec(info.elevator))


func route() -> PackedVector3Array:
	if info.has("path"):
		var points := PackedVector3Array()
		for p: Array in info.path:
			points.append(to_global(vec(p)))
		return points
	return PackedVector3Array([spawn_at(), to_global(vec(info.mid)), to_global(vec(info.goal))])
