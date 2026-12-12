class_name PostalFixtureKit
extends RefCounted

const _Structure := preload("res://world/gen/StructuralKit.gd")
const _Mats := preload("res://world/WorldMaterials.gd")
const MODEL_LUMINAIRE := "res://assets/models/apartment_kit/industrial_caged_sconce.glb"

static var _housing_mesh: Mesh
static var _housing_xf: Transform3D = Transform3D.IDENTITY
static var _base_materials: Array[Material] = []
static var _emissive_cache: Dictionary = {}


static func luminaire(node: Node3D, batch, origin: Vector3, normal: Vector3, color: Color, role: String) -> Light3D:
	var direction := normal.normalized()
	if direction.length_squared() < 0.001:
		direction = Vector3.DOWN
	var fixture := Node3D.new()
	fixture.name = "PostalLuminaire_%s" % role
	fixture.position = origin
	var front := direction
	var up := Vector3.RIGHT if absf(front.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var right := up.cross(front).normalized()
	up = front.cross(right).normalized()
	fixture.basis = Basis(right, up, front)
	fixture.add_to_group("postal_luminaire")
	_ensure_housing_template()
	var housing := MeshInstance3D.new()
	housing.name = "HousingMesh"
	housing.mesh = _housing_mesh
	housing.transform = Transform3D(_housing_xf.basis.scaled(Vector3.ONE * 3.0), _housing_xf.origin * 3.0)
	housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_apply_cached_emission(housing, color)
	fixture.add_child(housing)
	var mount_from := origin - direction * 0.72 + Vector3.DOWN * 0.12
	var mount_link := {"kind":"fixture_mount", "from":mount_from, "to":origin, "role":role}
	fixture.set_meta("role", role)
	fixture.set_meta("fixture_model_path", MODEL_LUMINAIRE)
	fixture.set_meta("mount_position", origin)
	fixture.set_meta("mount_link", mount_link)
	if batch != null:
		_Structure.bracket(batch, mount_from, origin - direction * 0.12, Vector2(0.12, 0.12), _Mats.dark_steel(), "fixture_mount_%s" % role)
	node.add_child(fixture)
	var light := SpotLight3D.new()
	light.name = "RealLight"
	light.light_color = color
	light.light_energy = 2.0
	light.spot_range = 10.0
	light.spot_angle = 68.0
	light.shadow_enabled = false
	light.position = Vector3(0.0, 0.0, 0.18)
	light.basis = Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD)
	fixture.add_child(light)
	fixture.set_meta("light_path", str(light.get_path()) if light.is_inside_tree() else "%s/%s" % [fixture.name, light.name])
	return light


static func _ensure_housing_template() -> void:
	if _housing_mesh != null:
		return
	var scene := load(MODEL_LUMINAIRE) as PackedScene
	var root_inst := scene.instantiate() as Node3D
	var found := root_inst as MeshInstance3D
	if found == null:
		var children := root_inst.find_children("*", "MeshInstance3D", true, false)
		if not children.is_empty():
			found = children[0] as MeshInstance3D
	if found != null and found.mesh != null:
		_housing_mesh = found.mesh
		var xf := Transform3D.IDENTITY
		var cur: Node = found
		while cur != null and cur != root_inst:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		_housing_xf = xf
		_base_materials.clear()
		for s in _housing_mesh.get_surface_count():
			_base_materials.append(found.get_active_material(s))
	root_inst.free()


static func _apply_cached_emission(housing: MeshInstance3D, color: Color) -> void:
	if _housing_mesh == null:
		return
	var color_hex := color.to_html(false)
	for s in _base_materials.size():
		var mat := _base_materials[s] as BaseMaterial3D
		if mat == null:
			continue
		if mat.emission_texture == null:
			housing.set_surface_override_material(s, mat)
			continue
		var key := "%d_%s" % [s, color_hex]
		if not _emissive_cache.has(key):
			var dup := mat.duplicate() as BaseMaterial3D
			dup.emission_enabled = true
			dup.emission = color
			dup.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			dup.emission_energy_multiplier = 2.2
			_emissive_cache[key] = dup
		housing.set_surface_override_material(s, _emissive_cache[key])

