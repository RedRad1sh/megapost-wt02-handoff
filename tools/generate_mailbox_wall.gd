extends SceneTree
## Экспорт процедурной стены почтовых ячеек в настоящий GLB.
## Запуск:
## Godot_v4.7.2-stable_win64_console.exe --headless --path . --script tools/generate_mailbox_wall.gd

const OUTPUT_PATH := "res://assets/models/props/numbered_mailbox_wall_module.glb"
const CONCRETE_TEXTURE := "res://assets/textures/concrete_floor_brutalist.jpg"
const STEEL_TEXTURE := "res://assets/textures/industrial_steel_truss.jpg"

var root_node: Node3D
var concrete: StandardMaterial3D
var steel_blue: StandardMaterial3D
var steel_green: StandardMaterial3D
var steel_dark: StandardMaterial3D
var black: StandardMaterial3D
var plaque: StandardMaterial3D
var indicator_green: StandardMaterial3D
var indicator_amber: StandardMaterial3D
var indicator_blue: StandardMaterial3D

func _initialize() -> void:
	root_node = Node3D.new()
	root_node.name = "NumberedMailboxWallModule"
	_build_materials()
	_build_mailbox_wall()
	root.add_child(root_node)
	await process_frame

	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var result := document.append_from_scene(root_node, state)
	if result != OK:
		printerr("GLB append failed: ", result)
		quit(1)
		return
	result = document.write_to_filesystem(state, OUTPUT_PATH)
	if result != OK:
		printerr("GLB write failed: ", result)
		quit(1)
		return
	print("Generated ", OUTPUT_PATH)
	quit()

func _build_materials() -> void:
	concrete = _material(Color(0.50, 0.53, 0.54), 0.90, 0.10, CONCRETE_TEXTURE)
	steel_blue = _material(Color(0.16, 0.25, 0.31), 0.72, 0.58, STEEL_TEXTURE)
	steel_green = _material(Color(0.16, 0.29, 0.25), 0.74, 0.52, STEEL_TEXTURE)
	steel_dark = _material(Color(0.10, 0.13, 0.14), 0.78, 0.68, STEEL_TEXTURE)
	black = _material(Color(0.015, 0.020, 0.021), 0.62, 0.25, "")
	plaque = _material(Color(0.78, 0.76, 0.65), 0.62, 0.18, "")
	indicator_green = _emissive(Color(0.12, 0.62, 0.24), Color(0.08, 1.0, 0.25), 3.0)
	indicator_amber = _emissive(Color(0.78, 0.34, 0.04), Color(1.0, 0.28, 0.02), 3.0)
	indicator_blue = _emissive(Color(0.06, 0.35, 0.68), Color(0.04, 0.48, 1.0), 3.0)

func _material(color: Color, roughness: float, metallic: float, texture_path: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if not texture_path.is_empty() and ResourceLoader.exists(texture_path):
		mat.albedo_texture = load(texture_path)
	return mat

func _emissive(color: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var mat := _material(color, 0.36, 0.15, "")
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = energy
	return mat

func _build_mailbox_wall() -> void:
	const columns := 12
	const rows := 8
	const cell_width := 0.82
	const cell_height := 0.59
	const gap := 0.045
	const frame := 0.28
	const wall_width := columns * cell_width + (columns - 1) * gap + frame * 2.0
	const wall_height := rows * cell_height + (rows - 1) * gap + frame * 2.0
	const wall_depth := 0.72
	const front_z := -wall_depth * 0.5 - 0.035

	# Rear slab and a concrete perimeter make this a wall module, not a floating
	# collection of boxes. Side mounting tabs are included for snapping into bays.
	_box("ConcreteRearSlab", Vector3(0.0, wall_height * 0.5, 0.10), Vector3(wall_width, wall_height, 0.28), concrete)
	_box("ConcreteTopCap", Vector3(0.0, wall_height + 0.18, 0.0), Vector3(wall_width + 0.36, 0.36, wall_depth + 0.18), concrete)
	_box("ConcreteBottomCap", Vector3(0.0, -0.18, 0.0), Vector3(wall_width + 0.36, 0.36, wall_depth + 0.18), concrete)
	_box("ConcreteLeftEdge", Vector3(-wall_width * 0.5 - 0.18, wall_height * 0.5, 0.0), Vector3(0.36, wall_height, wall_depth + 0.18), concrete)
	_box("ConcreteRightEdge", Vector3(wall_width * 0.5 + 0.18, wall_height * 0.5, 0.0), Vector3(0.36, wall_height, wall_depth + 0.18), concrete)

	for mount_y in [0.75, wall_height * 0.5, wall_height - 0.75]:
		_box("LeftMountingBracket", Vector3(-wall_width * 0.5 - 0.42, mount_y, 0.10), Vector3(0.48, 0.18, 0.18), steel_dark)
		_box("RightMountingBracket", Vector3(wall_width * 0.5 + 0.42, mount_y, 0.10), Vector3(0.48, 0.18, 0.18), steel_dark)

	for row in range(rows):
		for column in range(columns):
			var x := -wall_width * 0.5 + frame + cell_width * 0.5 + float(column) * (cell_width + gap)
			var y := frame + cell_height * 0.5 + float(row) * (cell_height + gap)
			var metal := steel_blue if column % 3 == 1 else steel_green
			if (row + column) % 7 == 0:
				metal = steel_dark
			_box("MailboxBody_%02d_%02d" % [row, column], Vector3(x, y, 0.0), Vector3(cell_width, cell_height, wall_depth), metal)
			_box("MailboxDoor_%02d_%02d" % [row, column], Vector3(x, y, front_z), Vector3(cell_width - 0.045, cell_height - 0.045, 0.075), metal)

			# Mail slot: a dark horizontal recess, not painted text.
			_box("LetterSlot_%02d_%02d" % [row, column], Vector3(x, y + 0.105, front_z - 0.045), Vector3(cell_width * 0.54, 0.035, 0.022), black)
			_box("NumberPlaque_%02d_%02d" % [row, column], Vector3(x - 0.13, y - 0.13, front_z - 0.052), Vector3(0.22, 0.105, 0.024), plaque)
			_box("Handle_%02d_%02d" % [row, column], Vector3(x + 0.25, y - 0.07, front_z - 0.060), Vector3(0.14, 0.045, 0.035), steel_dark)
			var lamp := indicator_green if (row + column) % 5 != 0 else (indicator_amber if column % 2 == 0 else indicator_blue)
			_box("StatusLamp_%02d_%02d" % [row, column], Vector3(x + 0.285, y + 0.16, front_z - 0.060), Vector3(0.065, 0.065, 0.035), lamp)

	# Visible vertical and horizontal service rails bind the repeated cells together.
	for column in range(columns + 1):
		var x := -wall_width * 0.5 + frame + float(column) * (cell_width + gap) - gap * 0.5
		_box("VerticalFrame_%02d" % column, Vector3(x, wall_height * 0.5, front_z - 0.075), Vector3(0.055, wall_height - 0.14, 0.08), steel_dark)
	for row in range(rows + 1):
		var y := frame + float(row) * (cell_height + gap) - gap * 0.5
		_box("HorizontalFrame_%02d" % row, Vector3(0.0, y, front_z - 0.080), Vector3(wall_width - 0.16, 0.055, 0.08), steel_dark)

	# Left-side wiring trunk and a small service box make the module read as live
	# infrastructure when repeated down a corridor.
	_box("VerticalPowerTrunk", Vector3(-wall_width * 0.5 - 0.08, wall_height * 0.5, -0.28), Vector3(0.12, wall_height - 0.3, 0.12), steel_dark)
	_box("PowerServiceBox", Vector3(-wall_width * 0.5 - 0.12, 0.58, -0.28), Vector3(0.30, 0.42, 0.25), steel_dark)

func _box(node_name: String, position: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	root_node.add_child(instance)
	return instance
