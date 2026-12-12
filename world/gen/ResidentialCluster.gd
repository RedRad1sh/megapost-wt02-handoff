extends RefCounted

const Mats = preload("res://world/WorldMaterials.gd")
const Sign = preload("res://world/WorldSign.gd")
const HomeDoor = preload("res://world/interactables/ResidentialDoor.gd")
const Grid = preload("res://world/gen/WorldGrid.gd")
var _room_seed := 0
var _reference_apartment := 0
var _batch
var _host: Node3D
var _origin: Vector3
var _concrete: Material
var _steel: Material
var _pipes := SurfaceTool.new()
var _basis := Basis.IDENTITY
var _palette := 0
var _door_number := 0
var _upper_left := false
var _upper_right := false
var _upper_front := false
var _coverage := false

const DOOR_COLORS := [Color(0.24, 0.36, 0.28), Color(0.43, 0.22, 0.16), Color(0.20, 0.29, 0.40), Color(0.48, 0.39, 0.21)]

func build(host: Node3D, batch, origin: Vector3, section: Dictionary = {}, coverage: bool = false) -> void:
	_batch = batch
	_coverage = coverage
	_host = host
	_origin = origin
	_basis = Basis(Vector3.UP, float(section.get("turns", 0)) * PI * 0.5)
	_palette = int(section.get("palette", 0))
	_reference_apartment = int(section.get("reference_apartment", 0))
	_room_seed = Grid.hash3(section.get("cell", Vector3i(origin.round())), 811)
	for target: Vector3i in section.get("upper_links", []):
		var local := _basis.inverse() * Vector3(target - section.cell)
		_upper_left = _upper_left or local.x < -0.5
		_upper_right = _upper_right or local.x > 0.5
		_upper_front = _upper_front or local.z > 0.5
	if not _coverage:
		_concrete = Mats.painted_panel_variant(_palette)
		_steel = Mats.role("steel_dark", 1.0, 0.12)
		_pipes.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lower := [[-3.8, 1.7, 1.3, 1.35, "window"], [-1.1, 1.05, 1.05, 2.1, "door"], [4.4, 1.05, 1.05, 2.1, "door"], [6.4, 1.7, 1.45, 1.35, "window"]]
	if int(section.get("lower_doors", 2)) == 3:
		lower.insert(2, [1.65, 1.05, 1.05, 2.1, "door"])
	_shell(-5.1, 7.7, 0.0, 3.25, lower)
	match int(section.get("profile", 0)) if int(section.get("floors", 2)) == 2 else -1:
		0:
			_upper_volume(-1.8, 7.7, [[1.1, 1.05, 1.05, 2.1, "door"], [3.45, 1.7, 1.8, 1.35, "window"], [6.6, 1.8, 0.32, 1.45, "slit"]])
		1:
			_upper_volume(-5.1, 7.7, [[-3.5, 1.05, 1.05, 2.1, "door"], [-0.9, 1.7, 1.8, 1.35, "window"], [2.4, 1.05, 1.05, 2.1, "door"], [5.4, 1.7, 2.0, 1.35, "window"]])
		2:
			_upper_volume(-5.1, -0.6, [[-3.7, 1.05, 1.05, 2.1, "door"], [-1.9, 1.7, 1.1, 1.35, "window"]])
			_upper_volume(2.4, 7.7, [[3.7, 1.05, 1.05, 2.1, "door"], [6.0, 1.7, 1.5, 1.35, "window"]])
		3:
			_upper_volume(-1.8, 3.5, [[-0.5, 1.05, 1.05, 2.1, "door"], [1.7, 1.7, 1.6, 1.35, "window"]])
		4:
			_upper_volume(-5.1, 2.4, [[-3.5, 1.05, 1.05, 2.1, "door"], [-0.5, 1.7, 2.2, 1.35, "window"], [1.5, 1.8, 0.32, 1.45, "slit"]])
	# Фундамент сохраняет боковые и нижнюю грани, размеры и коллизию.
	# Пол оболочки приподнят на 1 см, чтобы не дублировать его верхнюю грань.
	_box(Vector3(1.25, -0.25, -5.6), Vector3(13.25, 0.5, 4.8), null if _coverage else Mats.concrete_dark(), true)
	_gallery(-5.2, 7.9, -3.4, -1.7, 0.0)
	_gallery(-6.8, 7.9, -3.4, -0.9, 3.6)
	_gallery(-8.25, -6.8, -2.0, -0.9, 3.6)
	_box(Vector3(0, -0.15, -0.75), Vector3(2.0, 0.3, 1.5), _steel, true)
	_gallery(-8.8, 8.8, -1.7, 1.7, 0.0)
	_gallery(-1.7, 1.7, 1.7, 8.8, 0.0)
	_gallery(7.8, 9.6, -9.6, -1.7, 0.0)
	_gallery(-1.7, 7.8, -9.6, -8.0, 0.0)
	_gallery(1.7, 4.5, 4.7, 6.3, 0.0)
	if section.get("vertical_down", false):
		_gallery(4.5, 4.7, 4.5, 6.5, 0.0)
		_gallery(6.3, 6.5, 4.5, 6.5, 0.0)
		_gallery(4.7, 6.3, 4.5, 4.7, 0.0)
		_gallery(4.7, 6.3, 6.3, 6.5, 0.0)
	else:
		_gallery(4.5, 6.5, 4.5, 6.5, 0.0)
	if _coverage:
		return
	_rail(Vector3(-8.8, 0, 1.65), Vector3(-1.7, 0, 1.65))
	_rail(Vector3(1.7, 0, 1.65), Vector3(8.8, 0, 1.65))
	_rail(Vector3(-8.8, 0, -1.65), Vector3(-6.6, 0, -1.65))
	_rail(Vector3(9.55, 0, -9.55), Vector3(9.55, 0, -1.7))
	_rail(Vector3(1.8, 0, -9.55), Vector3(9.55, 0, -9.55))
	_rail(Vector3(-1.65, 0, -9.55), Vector3(-1.65, 0, -8.05))
	_rail(Vector3(-1.65, 0, -8.05), Vector3(7.8, 0, -8.05))
	_rail(Vector3(-1.65, 0, 1.7), Vector3(-1.65, 0, 8.8))
	_rail(Vector3(1.65, 0, 1.7), Vector3(1.65, 0, 4.6))
	_rail(Vector3(1.65, 0, 6.4), Vector3(1.65, 0, 8.8))
	_rail(Vector3(1.7, 0, 4.75), Vector3(4.5, 0, 4.75))
	_rail(Vector3(1.7, 0, 6.25), Vector3(4.5, 0, 6.25))
	_rail(Vector3(4.5, 0, 4.55), Vector3(6.45, 0, 4.55))
	_rail(Vector3(4.5, 0, 6.45), Vector3(6.45, 0, 6.45))
	_rail(Vector3(6.45, 0, 4.55), Vector3(6.45, 0, 6.45))
	var support_bottom: float = section.get("support_bottom", -11.5)
	for x in [-4.4, 1.3, 6.8]:
		if not section.get("vertical_down", false):
			var top: float = section.get("support_top", 13.5)
			_box(Vector3(x, (support_bottom - 0.3) * 0.5, -7.3), Vector3(1.25, -0.3 - support_bottom, 1.45), Mats.concrete_dark())
			# Задняя опора частично утоплена в стену, её передняя грань не совпадает со стеной.
			_box(Vector3(x, (top - 0.3) * 0.5, -7.755), Vector3(1.25, top + 0.3, 0.39), Mats.concrete_dark())
		if section.get("vertical_down", false):
			_box(Vector3(x, -2.25, -1.9), Vector3(0.20, 4.5, 0.20), _steel)
		else:
			_segment(Vector3(x, maxf(-4.6, support_bottom), -6.6), Vector3(x, -0.45, -1.9), 0.65, Mats.concrete_dark())
		_box(Vector3(x, -0.4, -2.0), Vector3(1.3, 0.4, 1.1), _concrete)
		_box(Vector3(x, -0.8, -7.3), Vector3(1.65, 0.3, 1.8), _steel)
		_box(Vector3(x, 3.44, -4.8), Vector3(0.22, 0.28, 5.7), _steel)
	for x in [-2.0, 5.4]:
		var pipe_bottom := 0.0 if section.get("vertical_down", false) else maxf(-8.0, support_bottom)
		var pipe_top: float = section.get("pipe_top", 7.0 if section.get("vertical_down", false) else (8.0 if section.get("vertical_up", false) else 12.0))
		_pipe(Vector3(x, pipe_bottom, -8.25), Vector3(x, pipe_top, -8.25), 0.17)
		for y in [-4.0, 0.7, 4.0, 8.0]:
			if y < pipe_bottom or y > pipe_top:
				continue
			_pipe(Vector3(x, y - 0.07, -8.25), Vector3(x, y + 0.07, -8.25), 0.215)
	_pipe(Vector3(-4.0, -1.1, -6.9), Vector3(7.6, -1.1, -6.9), 0.16)
	_pipe(Vector3(7.5, 0.3, -3.2), Vector3(7.5, 6.5, -3.2), 0.06)
	_gallery(-6.55, -5.15, -2.0, -1.7, 0.0)
	_flight(Vector3(-5.85, 0, -2.0), Vector3(-5.85, 1.8, -5.6))
	_gallery(-8.25, -5.15, -7.0, -5.6, 1.8)
	_flight(Vector3(-7.5, 1.8, -5.6), Vector3(-7.5, 3.6, -2.0))
	_rail(Vector3(-8.2, 1.8, -6.95), Vector3(-5.2, 1.8, -6.95))
	_rail(Vector3(-8.2, 1.8, -6.95), Vector3(-8.2, 1.8, -5.55))
	if _upper_left or _upper_right or _upper_front:
		_gallery(-8.25, 8.8, -0.9, 0.9, 3.6)
		if _upper_front:
			_rail(Vector3(-8.2, 3.6, 0.85), Vector3(-1.05, 3.6, 0.85))
			_rail(Vector3(1.05, 3.6, 0.85), Vector3(8.75, 3.6, 0.85))
			_gallery(-1.1, 1.1, 0.9, 8.8, 3.6)
			_rail(Vector3(-1.05, 3.6, 0.9), Vector3(-1.05, 3.6, 8.8))
			_rail(Vector3(1.05, 3.6, 0.9), Vector3(1.05, 3.6, 8.8))
		else:
			_rail(Vector3(-8.2, 3.6, 0.85), Vector3(8.75, 3.6, 0.85))
		if not _upper_left:
			_rail(Vector3(-8.2, 3.6, -0.85), Vector3(-8.2, 3.6, 0.85))
		else:
			_gallery(-8.8, -8.25, -0.9, 0.9, 3.6)
		if not _upper_right:
			_rail(Vector3(8.75, 3.6, -0.85), Vector3(8.75, 3.6, 0.85))
	else:
		_rail(Vector3(-8.2, 3.6, -0.95), Vector3(7.85, 3.6, -0.95))
	_rail(Vector3(-5.0, 0, -1.45), Vector3(-1.1, 0, -1.45))
	_rail(Vector3(1.1, 0, -1.45), Vector3(7.85, 0, -1.45))
	_rail(Vector3(7.85, 3.6, -3.35), Vector3(7.85, 3.6, -0.95))
	if int(section.get("lower_doors", 2)) == 2:
		_mailboxes(Vector3(1.9, 1.25, -3.35), 3, 3)
	_connect_sections(section)
	var mesh := MeshInstance3D.new()
	mesh.name = "ResidentialPipes"
	mesh.mesh = _pipes.commit()
	mesh.material_override = Mats.pipe()
	host.add_child(mesh)

func _box(position: Vector3, size: Vector3, material: Material, collision: bool = false, basis: Basis = Basis.IDENTITY) -> void:
	_batch.box(_origin + _basis * position, size, material, collision, _basis * basis)

func _connect_sections(section: Dictionary) -> void:
	if not section.has("cell"):
		return
	for direction: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var target: Vector3i = section.cell + Vector3i((_basis * direction).round())
		if section.links.has(target) or section.get("street_links", []).has(target):
			continue
		var distance := 9.55 if direction == Vector3.FORWARD else 8.75
		var middle := direction * distance
		var tangent := Vector3.BACK if absf(direction.x) > 0.5 else Vector3.RIGHT
		_rail(middle - tangent * 1.65, middle + tangent * 1.65)
	var orientation := _basis
	_basis = Basis.IDENTITY
	for level: float in [0.0, 3.6]:
		var key := "owned_links" if level == 0 else "owned_upper_links"
		for target: Vector3i in section.get(key, []):
			var direction := Vector3(target - section.cell)
			var along_x := absf(direction.x) > 0.5
			var middle := direction * 12.0 + Vector3.UP * level
			var half_width := 1.7 if level == 0 else 0.9
			if along_x:
				_gallery(middle.x - 3.3, middle.x + 3.3, -half_width, half_width, level)
			else:
				_gallery(-half_width, half_width, middle.z - 3.3, middle.z + 3.3, level)
			var tangent := Vector3.BACK if along_x else Vector3.RIGHT
			for side in [-1.0, 1.0]:
				var offset: Vector3 = tangent * side * (half_width - 0.05)
				var postal_side := Vector3(-direction.z, 0, direction.x)
				if level == 0.0 and section.get("postal_infill", false) and offset.dot(postal_side) < 0:
					_rail(middle - direction * 2.5 + offset, middle - direction * 1.05 + offset)
					_rail(middle + direction * 1.05 + offset, middle + direction * 2.5 + offset)
				else:
					_rail(middle - direction * 2.5 + offset, middle + direction * 2.5 + offset)
			_segment(middle - direction * 3.3 - Vector3.UP * 0.3, middle + direction * 3.3 - Vector3.UP * 0.3, 0.24, _steel)
	if section.get("postal_infill", false):
		for target: Vector3i in section.get("owned_links", []):
			_postal_infill(Vector3(target - section.cell), section)
	_basis = orientation

func _postal_infill(direction: Vector3, section: Dictionary) -> void:
	var base := _origin
	var side := Vector3(-direction.z, 0, direction.x)
	_basis = Basis(direction, Vector3.UP, side)
	_origin = base + direction * 12.0
	var paint: Material = Mats.role("painted_dirty", 1.4, 0.20, DOOR_COLORS[_palette])
	var concrete: Material = Mats.concrete_dark()
	# The upper freight volume clears the gallery and stair capsules below it.
	var freight_center := 0.35 if direction.z > 0.5 and section.get("vertical_up", false) else 1.3
	var freight_width := 9.5 if direction.z > 0.5 and section.get("vertical_up", false) else 11.4
	_box(Vector3(freight_center, 6.35, -5.6), Vector3(freight_width, 1.3, 5.0), _concrete, true)
	_box(Vector3(freight_center, 6.94, -5.6), Vector3(freight_width + 0.3, 0.12, 5.25), concrete)
	_box(Vector3(freight_center, 6.35, -3.07), Vector3(freight_width - 0.5, 0.94, 0.09), paint)
	for x: float in [-4.0, -1.3, 1.3, 4.0, 6.6]:
		if x > freight_center + freight_width * 0.5:
			continue
		_box(Vector3(x, 6.96, -5.6), Vector3(0.10, 0.07, 4.9), _steel)
	_box(Vector3(freight_center, 6.15, -3.00), Vector3(freight_width - 0.5, 0.46, 0.06), _steel)
	for i in 12:
		var x := -3.65 + i * 0.9
		if x < freight_center + freight_width * 0.5 - 0.2:
			_box(Vector3(x, 6.15, -3.02), Vector3(0.06, 0.46, 0.06), paint)
	_box(Vector3(0, -0.22, -5.3), Vector3(4.4, 0.44, 5.6), concrete, true)
	_box(Vector3(0, 1.55, -7.9), Vector3(4.4, 3.1, 0.25), _concrete, true)
	for x: float in [-2.1, 2.1]:
		_box(Vector3(x, 1.55, -5.35), Vector3(0.20, 3.1, 5.1), _concrete, true)
		_box(Vector3(x, 3.4, -5.35), Vector3(0.16, 6.8, 0.20), _steel)
	_box(Vector3(0, 3.15, -5.35), Vector3(4.4, 0.3, 5.3), concrete)
	_box(Vector3(0, 2.7, -2.72), Vector3(4.1, 0.5, 0.14), paint)
	_gallery(-1.05, 1.05, -2.6, -1.7, 0.0)
	for x: float in [-1.0, 1.0]:
		_rail(Vector3(x, 0, -2.6), Vector3(x, 0, -1.7))
	var sorting := (int(section.cell.x) + int(section.cell.z)) % 2 == 0
	if sorting:
		_box(Vector3(0, 0.75, -5.0), Vector3(1.45, 0.2, 4.2), _steel, true)
		for i in 16:
			_pipe(Vector3(-0.63, 0.88, -6.9 + i * 0.25), Vector3(0.63, 0.88, -6.9 + i * 0.25), 0.065)
		for i in 3:
			var parcel := Vector3(-0.15 + (i % 2) * 0.25, 1.12, -6.3 + i * 1.1)
			_box(parcel, Vector3(0.65, 0.42, 0.6), Mats.role("painted_panel", 1.0, 0.2, Color(0.65, 0.47, 0.28)))
			_box(parcel + Vector3(0, 0.22, 0), Vector3(0.14, 0.015, 0.61), Mats.concrete())
		for x: float in [-0.6, 0.6]:
			_box(Vector3(x, 0.35, -6.6), Vector3(0.1, 0.7, 0.1), _steel)
			_box(Vector3(x, 0.35, -3.3), Vector3(0.1, 0.7, 0.1), _steel)
	else:
		_box(Vector3(0, 1.25, -6.9), Vector3(3.6, 2.5, 1.4), _steel, true)
		for row in 3:
			for col in 4:
				var door := Vector3(-1.32 + col * 0.88, 0.45 + row * 0.78, -6.16)
				_box(door, Vector3(0.8, 0.7, 0.07), paint)
				_box(door + Vector3(0.27, 0, 0.05), Vector3(0.04, 0.16, 0.04), Mats.steel())
				_box(door + Vector3(-0.15, 0.16, 0.05), Vector3(0.23, 0.08, 0.02), Mats.concrete())
	for x: float in [-1.8, 1.8]:
		_pipe(Vector3(x, 0.4, -7.4), Vector3(x, 5.3, -7.4), 0.22)
		_pipe(Vector3(x, 5.3, -7.4), Vector3(x, 5.3, -3.0), 0.22)
		for y: float in [1.0, 2.3, 4.0]:
			_pipe(Vector3(x, y - 0.07, -7.4), Vector3(x, y + 0.07, -7.4), 0.28)
		_box(Vector3(x, 0.3, -3.0), Vector3(0.18, 0.6, 0.18), paint, true)
		_segment(Vector3(x, -3.0, -7.5), Vector3(x, -0.4, -3.0), 0.3, concrete)
	_pipe(Vector3(-4.2, 5.35, -3.15), Vector3(6.8, 5.35, -3.15), 0.20)
	for x: float in [-1.8, 1.8]:
		_pipe(Vector3(x, 1.4, -3.15), Vector3(x, 5.35, -3.15), 0.18)
		_box(Vector3(x, 1.35, -3.12), Vector3(0.52, 0.72, 0.48), paint, true)
		_box(Vector3(x, 1.4, -2.86), Vector3(0.28, 0.35, 0.06), _steel)
		for y: float in [2.0, 3.2, 4.5]:
			_pipe(Vector3(x, y - 0.06, -3.15), Vector3(x, y + 0.06, -3.15), 0.23)
	Sign.create(_host, "MAIL TRANSIT", Transform3D(_basis, _origin + _basis * Vector3(1.3, 6.45, -2.91)), Vector2(4.8, 0.65), "PostalFreight")
	Sign.create(_host, "SORTING BAY" if sorting else "PARCEL LOCKERS", Transform3D(_basis, _origin + _basis * Vector3(0, 2.72, -2.60)), Vector2(3.4, 0.43), "PostalAddress_%d_%d" % [int(direction.x), int(direction.z)])
	_box(Vector3(0, 2.42, -2.7), Vector3(2.9, 0.10, 0.24), _steel)
	for x: float in [-1.1, 1.1]:
		_box(Vector3(x, 2.49, -2.7), Vector3(0.06, 0.14, 0.10), _steel)
	_box(Vector3(0, 2.36, -2.7), Vector3(2.7, 0.025, 0.18), Mats.window_lamp())
	_origin = base
	_basis = Basis.IDENTITY

func _upper_volume(left: float, right: float, openings: Array) -> void:
	_shell(left, right, 3.6, 3.1, openings)
	var center := (left + right) * 0.5
	_box(Vector3(center, 6.82, -5.1), Vector3(right - left + 0.55, 0.36, 5.2), _concrete)
	_box(Vector3(center, 6.54, -2.62), Vector3(right - left + 0.55, 0.6, 0.35), _concrete)
	_box(Vector3(right + 0.1, 6.3, -4.35), Vector3(0.35, 1.05, 3.8), _concrete)
	if not _coverage:
		_mailboxes(Vector3(left + 0.45, 4.85, -3.35), 2, 2)

func _segment(start: Vector3, end: Vector3, width: float, material: Material) -> void:
	var delta := end - start
	_box((start + end) * 0.5, Vector3(width, delta.length(), width), material, false, Basis(Quaternion(Vector3.UP, delta.normalized())))

func _shell(left: float, right: float, floor_y: float, height: float, openings: Array) -> void:
	var center := (left + right) * 0.5
	if is_zero_approx(floor_y):
		# Визуальный пол на 1 см выше фундамента; коллизия остаётся на исходной высоте.
		_box(Vector3(center, floor_y - 0.12, -5.6), Vector3(right - left + 0.4, 0.26, 4.7), _concrete)
		_box(Vector3(center, floor_y - 0.13, -5.6), Vector3(right - left + 0.4, 0.26, 4.7), null, true)
	else:
		_box(Vector3(center, floor_y - 0.13, -5.6), Vector3(right - left + 0.4, 0.26, 4.7), _concrete, true)
	_box(Vector3(center, floor_y + height + 0.12, -5.6), Vector3(right - left + 0.5, 0.24, 4.7), _concrete, true)
	_box(Vector3(center, floor_y + height * 0.5, -7.7), Vector3(right - left, height, 0.3), _concrete, true)
	for x in [left, right]:
		_box(Vector3(x, floor_y + height * 0.5, -5.6), Vector3(0.35, height, 4.5), _concrete, true)
	if _coverage:
		# Panel only; the temporary exterior has no collision or furnished rooms.
		_box(Vector3(center, floor_y + height * 0.5, -3.65), Vector3(right - left, height, 0.5), null)
		return
	var doors: Array[float] = []
	for opening in openings:
		if opening[4] == "door":
			doors.append(opening[0])
	var partitions: Array[float] = [left]
	for i in range(1, doors.size()):
		var split := (doors[i - 1] + doors[i]) * 0.5
		for opening in openings:
			var edge_left: float = opening[0] - opening[2] * 0.5 - 0.14
			var edge_right: float = opening[0] + opening[2] * 0.5 + 0.14
			if split > edge_left and split < edge_right:
				split = edge_left if split - edge_left < edge_right - split else edge_right
		partitions.append(split)
		_box(Vector3(split, floor_y + height * 0.5, -5.7), Vector3(0.18, height, 3.7), _concrete, true)
	partitions.append(right)
	var door_index := 0
	var cursor := left
	for opening in openings:
		var x: float = opening[0]
		var y: float = opening[1]
		var width: float = opening[2]
		var h: float = opening[3]
		var edge := x - width * 0.5
		_box(Vector3((cursor + edge) * 0.5, floor_y + height * 0.5, -3.65), Vector3(edge - cursor, height, 0.5), _concrete, true)
		var bottom := y - h * 0.5
		if bottom > 0.01:
			_box(Vector3(x, floor_y + bottom * 0.5, -3.65), Vector3(width, bottom, 0.5), _concrete, true)
		var top := y + h * 0.5
		_box(Vector3(x, floor_y + (top + height) * 0.5, -3.65), Vector3(width, height - top, 0.5), _concrete, true)
		if opening[4] == "door":
			_door_number += 1
			var left_margin := 0.20 if door_index == 0 else 0.10
			var right_margin := 0.20 if door_index == doors.size() - 1 else 0.10
			var room := {"left": partitions[door_index] + left_margin - x, "right": partitions[door_index + 1] - right_margin - x, "back": -3.87, "front": -0.22, "height": height, "seed": Grid.hash3(Vector3i(_door_number, _palette, _room_seed), 823)}
			_door(Vector3(x, floor_y, -3.68), DOOR_COLORS[(_door_number - 1 + _palette) % DOOR_COLORS.size()], "%02d" % _door_number, room)
			door_index += 1
		elif opening[4] == "window":
			_window(Vector3(x, floor_y + y, -3.65), width, h)
		elif opening[4] == "slit":
			_box(Vector3(x, floor_y + y, -3.82), Vector3(width, h, 0.05), Mats.window_dark())
		cursor = x + width * 0.5
	_box(Vector3((cursor + right) * 0.5, floor_y + height * 0.5, -3.65), Vector3(right - cursor, height, 0.5), _concrete, true)
	for seam in range(1, int((right - left) / 2.0)):
		var x := left + float(seam) * 2.0
		_box(Vector3(x, floor_y + height - 0.18, -3.39), Vector3(0.018, 0.20, 0.012), Mats.dark_steel())

func _window(center: Vector3, width: float, height: float) -> void:
	_box(center + Vector3(0, 0, -0.11), Vector3(width - 0.06, height - 0.06, 0.012), Mats.window_glass_clear(), true)
	for side in [-1.0, 1.0]:
		_box(center + Vector3(side * (width * 0.5 - 0.025), 0, 0.02), Vector3(0.05, height, 0.18), _steel)
		_box(center + Vector3(0, side * (height * 0.5 - 0.025), 0.02), Vector3(width, 0.05, 0.18), _steel)
	_box(center + Vector3(0, 0, 0.025), Vector3(0.055, height, 0.18), _steel)
	_box(center + Vector3(0, -height * 0.5 - 0.07, 0.13), Vector3(width + 0.22, 0.12, 0.40), _concrete)

func _door(position: Vector3, color: Color, number: String, room: Dictionary) -> void:
	if int(number) == _reference_apartment:
		room["interior_set"] = "reference"
		var gallery := load("res://world/gen/ReferenceGallery.gd").new() as Node3D
		gallery.name = "ReferenceGallery"
		gallery.transform = Transform3D(_basis, _origin + _basis * position)
		_host.add_child(gallery)
	var door := HomeDoor.new()
	door.name = "HomeDoor" + number
	door.transform = Transform3D(_basis, _origin + _basis * position)
	door.configure(room, color, number)
	_host.add_child(door)
	for side in [-1.0, 1.0]:
		_box(position + Vector3(side * 0.55, 1.08, 0.08), Vector3(0.08, 2.16, 0.30), _steel)
	_box(position + Vector3(0, 2.15, 0.08), Vector3(1.18, 0.12, 0.30), _steel)
	_box(position + Vector3(0.68, 1.3, 0.22), Vector3(0.12, 0.22, 0.07), _steel)
	_box(position + Vector3(0, 2.52, 0.14), Vector3(0.64, 0.18, 0.40), _steel)
	_box(position + Vector3(0, 2.43, 0.20), Vector3(0.51, 0.035, 0.25), Mats.window_lamp())
	if _batch.batch_detail and _batch.micro_detail:
		var light := OmniLight3D.new()
		light.set_meta("micro_detail_visual", true)
		light.position = _origin + _basis * (position + Vector3(0, 2.3, 0.6))
		light.light_color = Color(1.0, 0.66, 0.35)
		light.light_energy = 0.8
		light.omni_range = 3.0
		_host.add_child(light)
	var marker := Marker3D.new()
	marker.name = "HomeEntry" + number
	marker.position = _origin + _basis * (position + Vector3(0, 0, 1.23))
	_host.add_child(marker)

func _gallery(left: float, right: float, back: float, front: float, y: float, collision: bool = true) -> void:
	if _coverage:
		_box(Vector3((left + right) * 0.5, y - 0.09, (back + front) * 0.5), Vector3(right - left, 0.18, front - back), null)
		return
	if collision:
		_box(Vector3((left + right) * 0.5, y - 0.09, (back + front) * 0.5), Vector3(right - left, 0.18, front - back), null, true)
	if not _batch.batch_detail:
		_box(Vector3((left + right) * 0.5, y - 0.09, (back + front) * 0.5), Vector3(right - left, 0.18, front - back), Mats.grating())
		return
	if not _batch.micro_detail:
		for z in [back, front]:
			_box(Vector3((left + right) * 0.5, y - 0.13, z), Vector3(right - left, 0.25, 0.12), _steel)
		var width_steps := maxi(1, ceili((right - left) / 1.5))
		for i in width_steps:
			_box(Vector3(left + (float(i) + 0.5) * (right - left) / width_steps, y - 0.025, (back + front) * 0.5), Vector3(0.035, 0.05, front - back), _steel)
		return
	for z in [back, front]:
		_box(Vector3((left + right) * 0.5, y - 0.13, z), Vector3(right - left, 0.25, 0.12), _steel)
	var count := ceili((right - left) / 0.12)
	for i in count:
		_box(Vector3(left + (float(i) + 0.5) * (right - left) / count, y - 0.025, (back + front) * 0.5), Vector3(0.025, 0.05, front - back), _steel)
	for z in range(1, ceili((front - back) / 0.3)):
		_box(Vector3((left + right) * 0.5, y - 0.045, back + float(z) * 0.3), Vector3(right - left, 0.035, 0.025), _steel)

func _flight(start: Vector3, end: Vector3) -> void:
	var rise := end - start
	var side := Vector3.RIGHT
	var basis := Basis(Vector3.RIGHT, -atan(rise.y / rise.z))
	_box((start + end) * 0.5 - basis.y * 0.06, Vector3(1.3, 0.12, rise.length()), null, true, basis)
	for i in 10:
		var t := float(i + 1) / 10.0
		var center := start.lerp(end, t)
		_gallery(center.x - 0.65, center.x + 0.65, center.z - 0.21, center.z + 0.21, center.y, false)
	for s in [-1.0, 1.0]:
		_segment(start + side * s * 0.61 - Vector3.UP * 0.16, end + side * s * 0.61 - Vector3.UP * 0.16, 0.12, _steel)
		_rail(start + side * s * 0.65, end + side * s * 0.65)

func _rail(start: Vector3, end: Vector3) -> void:
	var delta := end - start
	var length := delta.length()
	var steps := maxi(1, ceili(length / 1.2))
	for i in range(steps + 1):
		var position := start.lerp(end, float(i) / steps)
		_box(position + Vector3.UP * 0.55, Vector3(0.055, 1.1, 0.055), _steel)
	_segment(start + Vector3.UP * 1.1, end + Vector3.UP * 1.1, 0.06, _steel)
	_segment(start + Vector3.UP * 0.15, end + Vector3.UP * 0.15, 0.04, _steel)
	var panels := 0
	if _batch.batch_detail:
		panels = maxi(2 if not _batch.micro_detail else 1, ceili(length / (1.2 if not _batch.micro_detail else 0.22)))
	for i in panels:
		var p := start.lerp(end, float(i) / panels)
		var q := start.lerp(end, minf(1.0, float(i + 2) / panels))
		_segment(p + Vector3.UP * 0.17, q + Vector3.UP * 1.05, 0.012, _steel)
		_segment(p + Vector3.UP * 1.05, q + Vector3.UP * 0.17, 0.012, _steel)
	var horizontal := delta
	horizontal.y = 0
	var along := delta.normalized()
	var side := Vector3.UP.cross(horizontal.normalized())
	var basis := Basis(side, along.cross(side), along)
	_box((start + end) * 0.5 + Vector3.UP * 0.55, Vector3(0.065, 1.1, length), null, true, basis)

func _mailboxes(center: Vector3, rows: int, columns: int) -> void:
	_box(center, Vector3(columns * 0.31 + 0.08, rows * 0.24 + 0.08, 0.18), _steel)
	for row in rows:
		for col in columns:
			var position := center + Vector3((float(col) - (columns - 1) * 0.5) * 0.31, (float(row) - (rows - 1) * 0.5) * 0.24, 0.105)
			_box(position, Vector3(0.28, 0.21, 0.035), Mats.panel_painted())
			_box(position + Vector3(0, 0.04, 0.025), Vector3(0.17, 0.015, 0.025), _steel)
			_box(position + Vector3(0.09, -0.05, 0.025), Vector3(0.025, 0.025, 0.025), Mats.steel())

func _pipe(start: Vector3, end: Vector3, radius: float) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = start.distance_to(end)
	cylinder.radial_segments = 16
	var rotation := Basis(Quaternion(Vector3.UP, (end - start).normalized()))
	_pipes.append_from(cylinder, 0, Transform3D(_basis * rotation, _origin + _basis * ((start + end) * 0.5)))
