class_name WalkInDeliveryRoom
extends Node3D

## Addressable entrance to a genuinely large building interior.
## The room is built from a shell plus connected ramps and balconies; it is not a
## painted doorway with a tiny box behind it.

@export var room_sector: String = "SECTOR 12-C"
@export var room_number: int = 14
@export var hard_spot_variant: int = 0
@export var spawn_rare_note: bool = false
@export_multiline var fixed_note_text: String = ""

@onready var anim_door: AnimatedDoor = $AnimatedDoor
@onready var drop_zone: DeliveryDropZone = $DeliveryDropZone

var built: bool = false
var concrete_mat: StandardMaterial3D
var dark_mat: StandardMaterial3D
var steel_mat: StandardMaterial3D
var amber_mat: StandardMaterial3D

const MODEL_TUNNEL_ARCH := "res://assets/models/indoors/tunnel_arch_portal.glb"
const MODEL_PODS := "res://assets/models/indoors/living_pod_stack.glb"
const MODEL_RIB := "res://assets/models/indoors/ceiling_rib_arch.glb"
const MODEL_RACK := "res://assets/models/indoors/archive_shelf_rack.glb"
const MODEL_LOCKER := "res://assets/models/indoors/quarantine_locker.glb"
const MODEL_DESK := "res://assets/models/indoors/bureau_desk.glb"
const MODEL_ACOUSTIC := "res://assets/models/indoors/acoustic_scanner_arch.glb"
const MODEL_GHOST_CHUTE := "res://assets/models/indoors/ghost_drop_chute.glb"
const MODEL_CONVEYOR := "res://assets/models/props/conveyor_belt.glb"
const MODEL_PIPE := "res://assets/models/props/pneumatic_pipe.glb"
const MODEL_CABLES := "res://assets/models/props/hanging_cables.glb"
const MODEL_BRIDGE := "res://assets/models/chunks/bridge_truss.glb"
const MODEL_SUPPORT := "res://assets/models/props/support_strut_bracket.glb"

func _ready() -> void:
	_build_materials()
	_build_interior()
	configure_door(room_sector, room_number)

func _build_materials() -> void:
	concrete_mat = _make_material(Color(0.48, 0.52, 0.56), 0.9, 0.14, "res://assets/textures/concrete_floor_brutalist.jpg", 0.095)
	dark_mat = _make_material(Color(0.46, 0.52, 0.58), 0.92, 0.18, "res://assets/textures/abyss_tower_facade.jpg", 0.060)
	steel_mat = _make_material(Color(0.30, 0.35, 0.39), 0.60, 0.72, "res://assets/textures/industrial_steel_truss.jpg", 0.135)
	amber_mat = StandardMaterial3D.new()
	amber_mat.albedo_color = Color(0.85, 0.48, 0.10)
	amber_mat.emission_enabled = true
	amber_mat.emission = Color(1.0, 0.32, 0.04)
	amber_mat.emission_energy_multiplier = 2.8

func _make_material(color: Color, roughness: float, metallic: float, texture_path: String, tile_scale: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if ResourceLoader.exists(texture_path):
		mat.albedo_texture = load(texture_path)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_triplanar_sharpness = 3.0
	mat.uv1_scale = Vector3(tile_scale, tile_scale, tile_scale)
	return mat

func _build_interior() -> void:
	if built:
		return
	built = true
	var shell := Node3D.new()
	shell.name = "BuildingShellAndInteriorRoute"
	add_child(shell)

	# A 34-metre atrium shell gives the doorway a real volume. The front is split
	# into wings, leaving a door opening instead of a solid wall in front of it.
	_add_block(shell, "EntryWingLeft", Vector3(-10.0, 14.0, -0.8), Vector3(10.0, 29.0, 1.4), concrete_mat, true)
	_add_block(shell, "EntryWingRight", Vector3(10.0, 14.0, -0.8), Vector3(10.0, 29.0, 1.4), concrete_mat, true)
	_add_block(shell, "AtriumLeftWall", Vector3(-15.0, 16.0, -55.0), Vector3(1.4, 32.0, 110.0), dark_mat, true)
	_add_block(shell, "AtriumRightWall", Vector3(15.0, 16.0, -55.0), Vector3(1.4, 32.0, 110.0), dark_mat, true)
	_add_block(shell, "AtriumBackWall", Vector3(0.0, 16.0, -111.0), Vector3(30.0, 32.0, 1.4), dark_mat, true)
	_add_block(shell, "AtriumCeiling", Vector3(0.0, 33.0, -55.0), Vector3(30.0, 0.8, 112.0), dark_mat, true)

	# Connected route: lower hall, rising ramp, upper catwalk and a far landing.
	_add_walkable(shell, "EntryLanding", Vector3(0.0, -0.4, -8.0), Vector3(22.0, 0.8, 18.0), concrete_mat, Vector3.ZERO)
	_add_walkable(shell, "LowerProcessFloor", Vector3(0.0, -0.4, -30.0), Vector3(22.0, 0.8, 30.0), concrete_mat, Vector3.ZERO)
	_add_walkable(shell, "RisingServiceRamp", Vector3(0.0, 2.0, -52.0), Vector3(5.8, 0.8, 28.0), steel_mat, Vector3(deg_to_rad(8.0), 0.0, 0.0))
	_add_walkable(shell, "UpperLanding", Vector3(0.0, 4.0, -69.0), Vector3(10.0, 0.8, 12.0), concrete_mat, Vector3.ZERO)
	_add_walkable(shell, "UpperCatwalk", Vector3(0.0, 5.0, -84.0), Vector3(6.0, 0.8, 24.0), steel_mat, Vector3.ZERO)
	_add_walkable(shell, "FarDeliveryLanding", Vector3(0.0, 5.0, -101.0), Vector3(9.0, 0.8, 12.0), concrete_mat, Vector3.ZERO)

	# Rails, pillars and a service ladder make the route read as infrastructure.
	_add_block(shell, "LowerRailLeft", Vector3(-10.6, 1.0, -29.0), Vector3(0.22, 2.4, 34.0), steel_mat, true)
	_add_block(shell, "LowerRailRight", Vector3(10.6, 1.0, -29.0), Vector3(0.22, 2.4, 34.0), steel_mat, true)
	_add_block(shell, "UpperRailLeft", Vector3(-3.1, 6.2, -84.0), Vector3(0.22, 2.4, 24.0), steel_mat, true)
	_add_block(shell, "UpperRailRight", Vector3(3.1, 6.2, -84.0), Vector3(0.22, 2.4, 24.0), steel_mat, true)
	_add_block(shell, "LandingRailFront", Vector3(0.0, 6.2, -106.2), Vector3(9.0, 2.4, 0.22), steel_mat, true)
	_add_block(shell, "AtriumPillarLeft", Vector3(-10.5, 0.0, -55.0), Vector3(1.8, 32.0, 1.8), concrete_mat, true)
	_add_block(shell, "AtriumPillarRight", Vector3(10.5, 0.0, -55.0), Vector3(1.8, 32.0, 1.8), concrete_mat, true)
	_add_block(shell, "HighBalconyLeft", Vector3(-10.2, 11.5, -47.0), Vector3(8.0, 0.7, 32.0), steel_mat, false)
	_add_block(shell, "HighBalconyRight", Vector3(10.2, 15.5, -78.0), Vector3(8.0, 0.7, 28.0), steel_mat, false)
	_add_block(shell, "HighBalconyBeamLeft", Vector3(-10.2, 10.0, -31.0), Vector3(8.0, 1.0, 0.8), steel_mat, false)
	_add_block(shell, "HighBalconyBeamRight", Vector3(10.2, 14.0, -64.0), Vector3(8.0, 1.0, 0.8), steel_mat, false)
	for z in [-15.0, -27.0, -39.0, -51.0, -63.0, -75.0, -87.0, -99.0]:
		_add_block(shell, "AtriumServiceLightLeft", Vector3(-14.0, 10.0, z), Vector3(0.22, 3.8, 0.22), amber_mat, false)
		_add_block(shell, "AtriumServiceLightRight", Vector3(14.0, 10.0, z - 5.0), Vector3(0.22, 3.8, 0.22), amber_mat, false)

	# Use the imported interior objects as a working building: sleeping cells,
	# sorting hardware, archive racks and quarantine lockers fill the volume.
	_spawn_model(shell, MODEL_TUNNEL_ARCH, Vector3(0.0, 0.0, -1.2), Vector3(1.55, 1.55, 1.55))
	_spawn_model(shell, MODEL_PODS, Vector3(-11.5, 1.0, -16.0), Vector3(1.15, 1.35, 1.15), Vector3(0, 90, 0))
	_spawn_model(shell, MODEL_PODS, Vector3(11.5, 1.0, -25.0), Vector3(1.15, 1.35, 1.15), Vector3(0, -90, 0))
	_spawn_model(shell, MODEL_CONVEYOR, Vector3(7.8, 0.8, -34.0), Vector3(1.2, 1.2, 1.2), Vector3(0, 90, 0))
	_spawn_model(shell, MODEL_RACK, Vector3(-10.8, 0.0, -42.0), Vector3(1.15, 1.15, 1.15), Vector3(0, 90, 0))
	_spawn_model(shell, MODEL_LOCKER, Vector3(10.8, 0.0, -49.0), Vector3(1.15, 1.15, 1.15), Vector3(0, -90, 0))
	_spawn_model(shell, MODEL_ACOUSTIC, Vector3(0.0, 0.0, -58.0), Vector3(1.15, 1.15, 1.15))
	_spawn_model(shell, MODEL_DESK, Vector3(-7.5, 4.4, -70.0), Vector3(1.1, 1.1, 1.1), Vector3(0, 180, 0))
	_spawn_model(shell, MODEL_GHOST_CHUTE, Vector3(9.6, 4.5, -84.0), Vector3(1.05, 1.05, 1.05), Vector3(0, 90, 0))
	_spawn_model(shell, MODEL_RACK, Vector3(-8.0, 4.4, -94.0), Vector3(0.9, 0.9, 0.9), Vector3(0, 90, 0))
	_spawn_model(shell, MODEL_PIPE, Vector3(11.5, 12.0, -38.0), Vector3(1.1, 1.6, 1.1), Vector3(0, 90, 0))
	_spawn_model(shell, MODEL_PIPE, Vector3(-11.5, 18.0, -74.0), Vector3(1.1, 1.6, 1.1), Vector3(0, -90, 0))
	_spawn_model(shell, MODEL_CABLES, Vector3(7.0, 17.0, -92.0), Vector3(1.3, 2.8, 1.3), Vector3(0, 20, 0))
	_spawn_model(shell, MODEL_BRIDGE, Vector3(0.0, 11.0, -61.0), Vector3(1.0, 1.0, 2.0), Vector3(0, 90, 0))
	_spawn_model(shell, MODEL_SUPPORT, Vector3(-8.0, 5.0, -100.0), Vector3(1.0, 1.0, 1.0), Vector3(0, 90, 0))

	for z in [-18.0, -43.0, -67.0, -91.0, -106.0]:
		_spawn_model(shell, MODEL_RIB, Vector3(0.0, 27.5, z), Vector3(1.35, 1.35, 1.35))

	_add_light(shell, "EntryInteriorLight", Vector3(0.0, 6.0, -8.0), Color(0.48, 0.70, 1.0), 2.7, 22.0)
	_add_light(shell, "ProcessAmberLight", Vector3(8.0, 4.0, -37.0), Color(1.0, 0.42, 0.12), 2.2, 18.0)
	_add_light(shell, "UpperColdLight", Vector3(0.0, 13.0, -75.0), Color(0.34, 0.62, 1.0), 2.3, 25.0)
	_add_light(shell, "AtriumDepthLight", Vector3(0.0, 18.0, -48.0), Color(0.28, 0.52, 0.88), 2.0, 32.0)
	_add_light(shell, "DropBeacon", Vector3(0.0, 7.5, -100.0), Color(1.0, 0.48, 0.10), 2.8, 16.0)
	_add_label(shell, "InteriorScaleSign", Vector3(0.0, 9.0, -8.0), "ВНУТРЕННИЙ ОБЪЁМ БЛОКА\nПРОЙДИТЕ К ПАЛЛЕТУ НА ВЕРХНЕМ ЯРУСЕ", 0.010, Color(0.92, 0.78, 0.42), Vector3.ZERO)
	_add_label(shell, "DeepDeliverySign", Vector3(0.0, 7.8, -100.4), "ПРИЁМНЫЙ ПАЛЛЕТ\nНЕ СМОТРЕТЬ В ШАХТУ", 0.010, Color(1.0, 0.60, 0.18), Vector3.ZERO)

	if spawn_rare_note:
		_spawn_note(shell)

func _spawn_note(parent: Node3D) -> void:
	var note := StaticBody3D.new()
	note.name = "InteriorRareNote"
	note.set_script(load("res://world/interactables/RareNoteAndNPC.gd"))
	note.set("interactable_kind", StoryInteractable.Kind.RARE_NOTE)
	note.set("custom_title", "Записка на верхнем обслуживающем ярусе")
	note.set("custom_text", fixed_note_text if not fixed_note_text.is_empty() else GameManager.RARE_SHORT_NOTES.pick_random())
	note.position = Vector3(-6.6, 5.8, -91.0)
	parent.add_child(note)
	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.8, 0.4, 0.5)
	shape_node.shape = shape
	note.add_child(shape_node)
	var note_mesh := BoxMesh.new()
	note_mesh.size = Vector3(0.8, 0.04, 0.5)
	var visual := MeshInstance3D.new()
	visual.mesh = note_mesh
	visual.material_override = amber_mat
	visual.position.y = 0.23
	note.add_child(visual)

func configure_door(sec: String, num: int) -> void:
	room_sector = sec
	room_number = num
	if anim_door:
		anim_door.set_room_title("ОТСЕК МЕГАСТРУКТУРЫ: %s // УЗЕЛ #%d" % [sec, num])
		anim_door.reset_open_state()
	var sign := get_node_or_null("RoomAddressSign") as Label3D
	if sign:
		sign.text = "%s // ОТСЕК #%d\nВХОД ВНУТРЬ ЗДАНИЯ [E]" % [sec, num]

func reset_for_new_route() -> void:
	if anim_door:
		anim_door.reset_open_state()
	if drop_zone:
		drop_zone.reset_visual_state()

func _spawn_model(parent: Node3D, model_path: String, pos: Vector3, scale: Vector3, rot: Vector3 = Vector3.ZERO) -> Node3D:
	var slot := AutoModelSlot.new()
	slot.model_path = model_path
	slot.model_scale = scale
	slot.model_rotation_degrees = rot
	slot.generate_trimesh_collision = false
	slot.position = pos
	parent.add_child(slot)
	return slot

func _add_walkable(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, mat: Material, rot: Vector3) -> void:
	_add_block(parent, node_name, pos, size, mat, true, rot)

func _add_block(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, mat: Material, with_collision: bool, rot: Vector3 = Vector3.ZERO) -> Node3D:
	var holder := Node3D.new()
	holder.name = node_name
	holder.position = pos
	holder.rotation = rot
	parent.add_child(holder)
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.name = "Visual"
	visual.mesh = mesh
	visual.material_override = mat
	holder.add_child(visual)
	if with_collision:
		var body := StaticBody3D.new()
		body.name = "Collision"
		holder.add_child(body)
		var shape_node := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		shape_node.shape = shape
		body.add_child(shape_node)
	return holder

func _add_light(parent: Node3D, node_name: String, pos: Vector3, color: Color, energy: float, range_m: float) -> void:
	var light := OmniLight3D.new()
	light.name = node_name
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_m
	parent.add_child(light)

func _add_label(parent: Node3D, node_name: String, pos: Vector3, label_text: String, pixel_size: float, color: Color, rot: Vector3) -> Label3D:
	var label := Label3D.new()
	label.name = node_name
	label.position = pos
	label.rotation_degrees = rot
	label.pixel_size = pixel_size
	label.modulate = color
	label.text = label_text
	label.font_size = 24
	label.outline_size = 8
	parent.add_child(label)
	return label
