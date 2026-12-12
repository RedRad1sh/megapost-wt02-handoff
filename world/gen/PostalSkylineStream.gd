extends Node3D
## Визуальные кварталы за пределами детального маршрута. Поток движется только по X/Z.

const GRID := preload("res://world/gen/WorldGrid.gd")
const Biome := preload("res://world/gen/PostalBiome.gd")
const Massing := preload("res://world/gen/PostalBiomeMassing.gd")
const LOT_PITCH := 132.0
const LOTS_PER_SECTOR := 6
const SECTOR_SIZE := LOT_PITCH * LOTS_PER_SECTOR
const SECTOR_RADIUS := 9
const DETAIL_RADIUS := 3
const LOT_CLEARANCE := 55.0
const BIOME_SPAN := 5
const BUILD_BUDGET_USEC := 3200
const MAX_BUILDS_PER_FRAME := 4
## While the startup cover hides the world there is no gameplay frame to protect.
const STARTUP_BUILD_BUDGET_USEC := 14000
const STARTUP_MAX_BUILDS_PER_FRAME := 32
const SECTOR_UNSET := Vector2i(2147483647, 2147483647)

const CONCRETE := Color("#828681")
const METAL := Color("#373c42")
const DECKS: Array[float] = [152.0, 330.0, 494.0, 632.0]
const FORWARD_LOTS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN]

var _seed_value: int
var _first_visible_distance: float
var _reserved: Array[Rect2]
var _reserved_bounds := Rect2()
var _cube: BoxMesh
var _pipe_mesh: CylinderMesh
var _material: Material
var _clearance_radius := 0.0
var _center := SECTOR_UNSET
var _loaded: Dictionary = {}
var _pending: Array[Vector2i] = []
var _loaded_detail: Dictionary = {}
var _pending_detail: Array[Vector2i] = []
var startup_boost := false


func configure(seed_value: int, showcase: bool, reserved: Array[Rect2], cube: BoxMesh, material: Material, clearance_radius: float = 0.0) -> void:
	_seed_value = seed_value
	_clearance_radius = clearance_radius
	_first_visible_distance = 0.0 if (showcase or clearance_radius > 0.0) else 1700.0
	for area in reserved:
		var border := area.grow(LOT_CLEARANCE)
		_reserved_bounds = border if _reserved.is_empty() else _reserved_bounds.merge(border)
		_reserved.append(border)
	_cube = cube
	_pipe_mesh = CylinderMesh.new()
	_pipe_mesh.height = 1.0
	_pipe_mesh.top_radius = 1.0
	_pipe_mesh.bottom_radius = 1.0
	_pipe_mesh.radial_segments = 10
	_pipe_mesh.rings = 0
	if clearance_radius > 0.0 and material is ShaderMaterial:
		var stream_mat := (material as ShaderMaterial).duplicate() as ShaderMaterial
		stream_mat.set_shader_parameter("clearance_radius", clearance_radius)
		_material = stream_mat
	else:
		_material = material


func set_clearance_center(world_pos: Vector3) -> void:
	if _material is ShaderMaterial:
		(_material as ShaderMaterial).set_shader_parameter("clearance_center", world_pos)


## True once the coarse district ring around the camera is built (detail facades may still follow).
## max_distance limits the check to sectors that can actually reach the screen (camera far plane).
func is_settled(max_distance: float = INF) -> bool:
	if _center == SECTOR_UNSET:
		return false
	if is_inf(max_distance):
		return _pending.is_empty()
	var limit := max_distance / SECTOR_SIZE + 1.0
	for sector: Vector2i in _pending:
		if Vector2(sector - _center).length() <= limit:
			return false
	return true


func pending_sectors() -> int:
	return _pending.size() + (1 if _center == SECTOR_UNSET else 0)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var position_in_city := to_local(camera.global_position)
	var next_center := Vector2i(floori(position_in_city.x / SECTOR_SIZE), floori(position_in_city.z / SECTOR_SIZE))
	if next_center != _center:
		_center = next_center
		_update_window()
	var deadline := Time.get_ticks_usec() + (STARTUP_BUILD_BUDGET_USEC if startup_boost else BUILD_BUDGET_USEC)
	for i in (STARTUP_MAX_BUILDS_PER_FRAME if startup_boost else MAX_BUILDS_PER_FRAME):
		if not _pending_detail.is_empty() and _loaded.has(_pending_detail.back()):
			var sector: Vector2i = _pending_detail.pop_back()
			_loaded_detail[sector] = _build_sector(sector, true)
		elif not _pending.is_empty():
			var sector: Vector2i = _pending.pop_back()
			_loaded[sector] = _build_sector(sector, false)
		else:
			break
		if Time.get_ticks_usec() >= deadline:
			break


func _update_window() -> void:
	_pending.clear()
	_pending_detail.clear()
	for sector: Vector2i in _loaded.keys():
		# Выгрузка на кольцо дальше загрузки: переход через границу сектора туда-обратно
		# не пересобирает дальние кварталы.
		if not _in_window(sector, 1):
			_unload(_loaded, sector)
	for sector: Vector2i in _loaded_detail.keys():
		if (sector - _center).length_squared() > (DETAIL_RADIUS + 1) * (DETAIL_RADIUS + 1):
			_unload(_loaded_detail, sector)
	for z in range(-SECTOR_RADIUS, SECTOR_RADIUS + 1):
		for x in range(-SECTOR_RADIUS, SECTOR_RADIUS + 1):
			var offset := Vector2i(x, z)
			var sector := _center + offset
			if _in_window(sector) and not _loaded.has(sector):
				_pending.append(sector)
			if offset.length_squared() <= DETAIL_RADIUS * DETAIL_RADIUS and not _loaded_detail.has(sector):
				_pending_detail.append(sector)
	_pending.sort_custom(_near_first)
	_pending_detail.sort_custom(_near_first)


func _near_first(a: Vector2i, b: Vector2i) -> bool:
	return (_center - a).length_squared() > (_center - b).length_squared()


func _unload(sectors: Dictionary, key: Vector2i) -> void:
	var node: MultiMeshInstance3D = sectors[key]
	sectors.erase(key)
	remove_child(node)
	node.queue_free()


func _in_window(sector: Vector2i, extra: int = 0) -> bool:
	# Внешнее кольцо учитывает переход через угол сектора.
	var radius := SECTOR_RADIUS + extra
	return (sector - _center).length_squared() <= radius * radius + radius


func _biome_coordinates(key: Vector2i) -> Vector2i:
	# Одна зона охватывает несколько кварталов. Дрейф изгибает её границы.
	return key + Vector2i(roundi(sin(float(key.y) * 0.17) * 1.5), roundi(sin(float(key.x) * 0.13) * 1.5))


func _biome_cell(warped: Vector2i) -> Vector3i:
	var block := Vector2i(floori(float(warped.x) / BIOME_SPAN), floori(float(warped.y) / BIOME_SPAN))
	var sample := Vector2(block * BIOME_SPAN + Vector2i(2, 2)) * LOT_PITCH
	return Vector3i(roundi(sample.x / GRID.CELL_SIZE.x), 36, roundi(sample.y / GRID.CELL_SIZE.z))


func _lot(key: Vector2i, rng: RandomNumberGenerator) -> Dictionary:
	rng.seed = GRID.hash3(Vector3i(key.x, _seed_value, key.y), 7297)
	var phase := float(_seed_value % 997) * 0.013
	var x := float(key.x)
	var z := float(key.y)
	# Оси кварталов плавно сходятся к отдельным шахтам. Разрывы между группами шире.
	var grouping := Vector2(posmod(key.x + 2 * floori(z / 14.0), 7),
		posmod(key.y + floori(x / 11.0), 6)) - Vector2(3.0, 2.5)
	var bend := Vector2(sin(z * 0.21 + phase) * 33.0 + cos(x * 0.34) * 18.0,
		sin(x * 0.18 - phase) * 38.0 + sin(z * 0.28) * 14.0)
	var point := Vector2(key) * LOT_PITCH - grouping * 10.0 + bend
	point += Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
	if _reserved_bounds.has_point(point):
		for reservation in _reserved:
			if reservation.has_point(point):
				return {}
	var warped := _biome_coordinates(key)
	var district_cell := _biome_cell(warped)
	var district := GRID.district(district_cell)
	var biome := Biome.at_cell(district_cell, district)
	var well := biome == Biome.Kind.WELL
	var canyon := sin(x * 0.37 + z * 0.18 + phase) + sin(x * 0.12 - z * 0.49 - phase)
	if (well and posmod(warped.x, BIOME_SPAN) == 2) or canyon > 1.88 or rng.randf() < 0.016:
		return {}
	var color: Color = Biome.TINTS[biome]
	var platform := sin(x * 0.14 + z * 0.10 + phase)
	var base_y := -113.0 + 90.0 * platform + rng.randf_range(-32.0, 32.0)
	var angle := sin(z * 0.22 - x * 0.15 + phase) * 0.19 + rng.randf_range(-0.10, 0.10)
	var height := float(rng.randi_range(855, 980) if rng.randf() < 0.10 else rng.randi_range(540, 898))
	var footprint := Vector2(rng.randf_range(72.0, 94.0), rng.randf_range(71.0, 94.0))
	var projection := (absf(cos(angle)) * footprint + absf(sin(angle)) * Vector2(footprint.y, footprint.x)) * 0.66
	footprint *= minf(1.0, 51.0 / maxf(projection.x, projection.y))
	return {
		"base": Vector3(point.x, base_y, point.y),
		"height": height,
		"width": footprint.x,
		"depth": footprint.y,
		"color": color.lerp(CONCRETE if well else METAL, rng.randf_range(0.0, 0.25)),
		"district": district,
		"biome": biome,
		"basis": Basis(Vector3.UP, angle),
		"hand": -1.0 if rng.randf() < 0.5 else 1.0,
	}


func _build_sector(sector: Vector2i, detailed: bool) -> MultiMeshInstance3D:
	var origin := Vector3(sector.x * SECTOR_SIZE, 0.0, sector.y * SECTOR_SIZE)
	var first := sector * LOTS_PER_SECTOR
	var parts: Array = []
	var pipes: Array = []
	var rng := RandomNumberGenerator.new()
	var lots: Dictionary = {}
	# Внешний ряд нужен для мостов, пересекающих границу сектора.
	var sample_count := LOTS_PER_SECTOR if detailed else LOTS_PER_SECTOR + 2
	for z in sample_count:
		for x in sample_count:
			var key := first + Vector2i(x, z)
			lots[key] = _lot(key, rng)
	for z in LOTS_PER_SECTOR:
		for x in LOTS_PER_SECTOR:
			var key := first + Vector2i(x, z)
			var lot: Dictionary = lots[key]
			if lot.is_empty():
				continue
			Massing.emit(parts, pipes, lot, detailed)
			if detailed:
				continue
			for step: Vector2i in FORWARD_LOTS:
				var neighbor: Dictionary = lots[key + step]
				if not neighbor.is_empty():
					_crossings(parts, pipes, key, step, lot, neighbor, false)
				elif lot.biome == Biome.Kind.WELL:
					var across: Dictionary = lots[key + step * 2]
					if across.is_empty() or across.biome != Biome.Kind.WELL:
						continue
					var trench := _biome_coordinates(key + step)
					if posmod(trench.x, BIOME_SPAN) == 2 and GRID.district(_biome_cell(trench)) == GRID.DISTRICT_WELL:
						_crossings(parts, pipes, key, step, lot, across, true)
	var label := ("Facade_%d_%d" if detailed else "District_%d_%d") % [sector.x, sector.y]
	var node := _batch(parts, _cube, origin)
	node.name = label
	node.position = origin
	if not pipes.is_empty():
		var ducts := _batch(pipes, _pipe_mesh, origin)
		ducts.name = "PneumaticDucts"
		node.add_child(ducts)
	add_child(node)
	return node


func _batch(parts: Array, mesh: Mesh, origin: Vector3) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = parts.size()
	var bounds := AABB()
	var unit_bounds := mesh.get_aabb()
	for i in parts.size():
		var part: Array = parts[i]
		var transform: Transform3D = part[0]
		transform.origin -= origin
		multimesh.set_instance_transform(i, transform)
		multimesh.set_instance_color(i, part[1])
		multimesh.set_instance_custom_data(i, part[2])
		var box := transform * unit_bounds
		bounds = box if i == 0 else bounds.merge(box)
	multimesh.custom_aabb = bounds
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = _material
	node.visibility_range_begin = _first_visible_distance
	node.visibility_range_begin_margin = 180.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _crossings(parts: Array, pipes: Array, key: Vector2i, step: Vector2i, lot: Dictionary, neighbor: Dictionary, well_crossing: bool) -> void:
	var sample := GRID.hash3(Vector3i(key.x, key.y, _seed_value), 106 + step.x)
	var start: Vector3 = lot["base"]
	var finish: Vector3 = neighbor["base"]
	var offset := Vector3(finish.x - start.x, 0.0, finish.z - start.z)
	var span := offset.length()
	if span > (313.0 if well_crossing else 207.0):
		return
	var trace := Rect2(Vector2(start.x, start.z), Vector2(offset.x, offset.z)).abs().grow(6.5)
	if _reserved_bounds.intersects(trace):
		for reserved in _reserved:
			if reserved.intersects(trace):
				return
	var basis := Basis(Vector3.UP, atan2(-offset.z, offset.x))
	var freight: bool = lot.biome == Biome.Kind.SORTING or neighbor.biome == Biome.Kind.SORTING or sample % 4 == 0
	var lower_roof := minf(start.y + float(lot.height), finish.y + float(neighbor.height)) - 28.0
	var usable: Array[float] = []
	for band in DECKS:
		if band + 16.0 < lower_roof:
			usable.append(band)
	if usable.is_empty():
		return
	var level := usable[sample % usable.size()]
	var center := Vector3(start.x, level, start.z) + offset * 0.5
	_box(parts, center, Vector3(span, 6.0 if freight else 3.8, 12.5 if freight else 7.5), basis, METAL)
	_box(parts, center + Vector3.UP * 3.1, Vector3(span, 1.3, 10.8 if freight else 6.2), basis, CONCRETE)
	for side in [-1.0, 1.0]:
		var abutment: Vector3 = center + basis.x * span * 0.42 * side - Vector3.UP * 34.0
		var bearing: Vector3 = center + basis.x * span * 0.18 * side - Vector3.UP * 3.0
		var brace := abutment - bearing
		var frame := basis * Basis(Vector3.BACK, atan2(brace.dot(basis.x), -brace.y))
		_box(parts, abutment.lerp(bearing, 0.5), Vector3(5.5, brace.length(), 8.0), frame, METAL)
	if well_crossing:
		for side in [-1.0, 1.0]:
			var rail: Vector3 = center + basis.z * float(side) * 3.8 + Vector3.UP * 5.1
			_box(parts, rail, Vector3(span, 0.84, 0.48), basis, METAL)
	else:
		if freight:
			_box(parts, center - Vector3.UP * 16.5 + basis.z * 3.7, Vector3(span, 3.6, 3.6), basis, METAL)
		if lot.biome == Biome.Kind.MONOLITH and neighbor.biome == Biome.Kind.MONOLITH:
			_box(parts, center + Vector3.UP * 7.8, Vector3(span, 8.3, 11.0), basis, lot.color)
		elif lot.biome == Biome.Kind.PNEUMATIC and neighbor.biome == Biome.Kind.PNEUMATIC:
			var pipe_basis := basis * Basis(Vector3.BACK, PI * 0.5)
			_box(pipes, center - Vector3.UP * 8.0 + basis.z * 5.4, Vector3(2.5, span, 2.5), pipe_basis, lot.color)



func _box(parts: Array, center: Vector3, size: Vector3, basis: Basis, color: Color, facade: float = 0.0, emission: float = 0.0) -> void:
	parts.append([Transform3D(basis.scaled_local(size), center), color, Color(emission, 0.0, 0.0, facade)])
