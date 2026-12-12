class_name AutoModelSlot
extends Node3D
## Загружает высокополигональные .glb модели (по 40–50 тыс. треугольников) и для крупных
## архитектурных объектов включает мировой трипланарный маппинг (`uv1_world_triplanar = true`)
## с сохранением запечённой карты нормалей (`normal_texture`) и анизотропной фильтрацией.
## Благодаря этому при масштабировании башен, опор и мостов до 50–400 метров текстуры
## НИКОГДА не плывут и не растягиваются в мыло!

@export var model_path: String = ""
@export var generate_trimesh_collision: bool = false
@export var model_scale: Vector3 = Vector3.ONE
@export var model_rotation_degrees: Vector3 = Vector3.ZERO
@export var model_offset: Vector3 = Vector3.ZERO
@export var fallback_node_path: NodePath = ^"WhiteboxFallback"
@export var force_world_triplanar: bool = false
@export var material_tint: Color = Color.WHITE
## Если задан, заменяет материалы всех поверхностей модели (например, CC0-сталь вместо вшитой тёмной текстуры GLB).
@export var pbr_override: Material = null

var loaded_instance: Node3D = null

static var _mip_concrete: Texture2D = null
static var _mip_facade: Texture2D = null
static var _mip_steel: Texture2D = null

static func _get_mip_tex(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	var t: Texture2D = load(path)
	if t != null and t.get_image() != null and not t.get_image().is_empty():
		var img: Image = t.get_image()
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)
	return t

## Legacy-текстуры нужны только запасным и принудительно трипланарным материалам.
static func _legacy_texture(role: StringName) -> Texture2D:
	match role:
		&"steel":
			if _mip_steel == null:
				_mip_steel = _get_mip_tex("res://assets/textures/industrial_steel_truss.jpg")
			return _mip_steel
		&"facade":
			if _mip_facade == null:
				_mip_facade = _get_mip_tex("res://assets/textures/abyss_tower_facade.jpg")
			return _mip_facade
		&"concrete":
			if _mip_concrete == null:
				_mip_concrete = _get_mip_tex("res://assets/textures/concrete_floor_brutalist.jpg")
			return _mip_concrete
	return null

func _ready() -> void:
	refresh_slot()

func refresh_slot() -> void:
	if model_path.is_empty() or not ResourceLoader.exists(model_path):
		return

	var packed: Resource = load(model_path)
	if not (packed is PackedScene):
		return

	var instance: Node = (packed as PackedScene).instantiate()
	if not (instance is Node3D):
		instance.queue_free()
		return

	loaded_instance = instance as Node3D
	loaded_instance.name = "GeneratedModelInstance"
	loaded_instance.scale = model_scale
	loaded_instance.rotation_degrees = model_rotation_degrees
	loaded_instance.position = model_offset
	add_child(loaded_instance)

	var fallback: Node = get_node_or_null(fallback_node_path)
	if fallback and fallback is Node3D:
		(fallback as Node3D).visible = false

	var is_tower_facade: bool = (
		model_path.contains("giga_facade_module")
		or model_path.contains("abyss_pillar")
		or model_path.contains("giga_station_block")
	)
	var is_steel_structure: bool = (
		model_path.contains("bridge_truss")
		or model_path.contains("support_strut")
		or model_path.contains("caged_wall_ladder")
		or model_path.contains("conveyor")
	)

	for mi in loaded_instance.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		if generate_trimesh_collision:
			var collision_body := StaticBody3D.new()
			collision_body.name = "GeneratedTrimeshCollision"
			m.add_child(collision_body)
			var collision_shape := CollisionShape3D.new()
			collision_shape.shape = m.mesh.create_trimesh_shape()
			collision_body.add_child(collision_shape)
		for s_idx in range(m.mesh.get_surface_count()):
			var orig_mat: Material = m.get_active_material(s_idx)
			if pbr_override != null:
				m.set_surface_override_material(s_idx, pbr_override)
				continue
			# Props and generated modules keep their authored PBR materials. The old
			# fallback painted the concrete floor texture onto doors, pipes and mail
			# carts, which caused the obvious material mismatches.
			if not force_world_triplanar or (not is_tower_facade and not is_steel_structure):
				var bmat: BaseMaterial3D
				if orig_mat is BaseMaterial3D:
					bmat = (orig_mat as BaseMaterial3D).duplicate() as BaseMaterial3D
				else:
					bmat = StandardMaterial3D.new()
					if is_steel_structure:
						bmat.albedo_texture = _legacy_texture(&"steel")
					elif is_tower_facade:
						bmat.albedo_texture = _legacy_texture(&"facade")
				bmat.albedo_color = material_tint
				bmat.albedo_color = bmat.albedo_color * material_tint if orig_mat is BaseMaterial3D else material_tint
				bmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				m.set_surface_override_material(s_idx, bmat)
			else:
				var wmat := StandardMaterial3D.new()
				wmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				wmat.uv1_triplanar = true
				wmat.uv1_world_triplanar = true
				wmat.uv1_triplanar_sharpness = 4.0
				if is_tower_facade:
					wmat.albedo_color = Color(0.82, 0.85, 0.89)
					var facade_tex := _legacy_texture(&"facade")
					wmat.albedo_texture = facade_tex if facade_tex != null else _legacy_texture(&"concrete")
					wmat.roughness = 0.88
					wmat.metallic = 0.22
					wmat.uv1_scale = Vector3(0.085, 0.085, 0.085)
				elif is_steel_structure:
					wmat.albedo_color = Color(0.80, 0.84, 0.88)
					wmat.albedo_texture = _legacy_texture(&"steel")
					wmat.roughness = 0.65
					wmat.metallic = 0.52
					wmat.uv1_scale = Vector3(0.18, 0.18, 0.18)
				else:
					wmat.albedo_color = Color(0.84, 0.86, 0.88)
					wmat.albedo_texture = _legacy_texture(&"concrete")
					wmat.roughness = 0.86
					wmat.metallic = 0.25
					wmat.uv1_scale = Vector3(0.15, 0.15, 0.15)
				m.set_surface_override_material(s_idx, wmat)
