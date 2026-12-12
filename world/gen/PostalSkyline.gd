class_name PostalSkyline
extends RefCounted
## Визуальный горизонт. В этой геометрии нет коллизий, источников света и GLB.
## Координаты ориентиров используются также наблюдательными площадками.

const Stream := preload("res://world/gen/PostalSkylineStream.gd")
const SHADER := preload("res://world/gen/PostalSkyline.gdshader")
const HIVE_ORIGIN := Vector3(-1650, -95, -2350)
const GATE_ORIGIN := Vector3(2050, -100, -1850)
const LANDMARK_HEIGHT := 1500.0
const HIVE_TARGET := HIVE_ORIGIN + Vector3(-144, LANDMARK_HEIGHT * 0.61, 40)
const GATE_TARGET := GATE_ORIGIN + Vector3(0, LANDMARK_HEIGHT * 0.65, 24)
const TILE := 380.0
const CORE_RESERVATIONS: Array[Rect2] = [
	Rect2(-115.0, -760.0, 230.0, 412.0), # Грузовой каньон.
	Rect2(-570.0, -1585.0, 1140.0, 850.0), # Центральная почта и подход.
]

const STONE := Color("#696d6d")
const SLATE := Color("#50545a")
const DARK := Color("#343b40")
const PALE := Color("#85827b")
const IRON := Color("#403833")
const AMBER := Color("#e8a263")
const RED := Color("#ed5140")

var _tiles: Dictionary = {}
var _bounds := AABB()
var _has_bounds := false
var _instance_count := 0


static func build(parent: Node3D, seed_value: int, showcase: bool = false, playable_space: Array[Rect2] = [], clearance_radius: float = 0.0) -> Dictionary:
	var existing := parent.get_node_or_null("PostalDistricts")
	if existing != null and existing.has_meta("skyline_stats"):
		return existing.get_meta("skyline_stats")
	var material := ShaderMaterial.new()
	material.shader = SHADER
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE

	var districts := Stream.new()
	districts.name = "PostalDistricts"
	var reservations: Array[Rect2] = []
	if showcase:
		reservations.assign(CORE_RESERVATIONS)
		reservations.append_array(playable_space)
	var batches := 0
	var bounds := AABB()
	var boxes := 0
	var tops: Array[Vector3] = []
	for profile: Dictionary in [
		{"name": "HiveAbyssUnique", "origin": HIVE_ORIGIN, "gate": false},
		{"name": "CleftGateUnique", "origin": GATE_ORIGIN, "gate": true},
	]:
		var landmark := Node3D.new()
		landmark.name = profile["name"]
		parent.add_child(landmark)
		landmark.position = profile["origin"]
		var layout := new()
		var top := layout._landmark(profile["gate"])
		tops.append(landmark.position + top)
		batches += layout._commit(landmark, cube, material)
		boxes += layout._instance_count
		var landmark_bounds := Transform3D(Basis.IDENTITY, landmark.position) * layout._bounds
		bounds = landmark_bounds if tops.size() == 1 else bounds.merge(landmark_bounds)
		reservations.append(Rect2(Vector2(landmark_bounds.position.x, landmark_bounds.position.z),
			Vector2(landmark_bounds.size.x, landmark_bounds.size.z)))
	districts.configure(seed_value, showcase, reservations, cube, material, clearance_radius)
	parent.add_child(districts)
	var stats := {"batches": batches, "boxes": boxes, "bounds": bounds, "tower_tops": tops, "stream": districts}
	districts.set_meta("skyline_stats", stats)
	return stats


func _landmark(gate: bool) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = 305621 if gate else 913771
	if gate:
		# Асимметричная обменная станция. Между опорами видно небо и следующий пояс.
		var crown := _stack(Vector3(-235, 0, 5), Vector2(250, 315), 1390, SLATE, rng, 4)
		_stack(Vector3(205, 0, -32), Vector2(215, 287), 1120, STONE, rng, 3)
		_stack(Vector3(-402, 0, -58), Vector2(92, 204), 780, DARK, rng, 3)
		_stack(Vector3(357, 0, -76), Vector2(115, 210), 640, SLATE, rng, 2)
		_box(Vector3(-10, 945, -35), Vector3(460, 105, 142), DARK)
		_box(Vector3(-22, 1015, -35), Vector3(360, 38, 110), PALE)
		_box(Vector3(-22, 965, 40), Vector3(388, 5.2, 6), AMBER, 1.2, true)
		for x in [-182, -128, 128, 182]:
			_box(Vector3(x, 925, 37), Vector3(8, 80, 22), PALE)
		_box(Vector3(12, 478, -22), Vector3(395, 14, 39), IRON)
		_box(Vector3(12, 481, 1), Vector3(366, 3.0, 5), AMBER, 1.0, true)
		for x in range(-140, 161, 75):
			_box(Vector3(x, 462, -22), Vector3(9, 23, 39), DARK)
		return _mast(crown)
	# Магистраль отходит от высокого сортировочного ядра под уступами архивов.
	var crown := _stack(Vector3(-144, 0, -30), Vector2(268, 302), 1420, STONE, rng, 4)
	_stack(Vector3(120, 0, -92), Vector2(198, 271), 1140, SLATE, rng, 3)
	_stack(Vector3(-355, 0, -95), Vector2(156, 216), 810, DARK, rng, 3)
	_stack(Vector3(293, 0, -135), Vector2(150, 195), 695, STONE, rng, 3)
	_box(Vector3(-223, 1116, -32), Vector3(150, 96, 153), DARK)
	_box(Vector3(-240, 1064, -32), Vector3(118, 19, 143), IRON)
	# Под эстакадами видна тёплая щель шахты. Световые блоки разделены тёмными ярусами.
	_box(Vector3(3, 445, -153), Vector3(44, 814, 33), IRON)
	for y in [208.0, 446.0, 697.0]:
		_box(Vector3(3, y, -133), Vector3(11, 188, 10), AMBER, 0.32)
	for layer in range(3):
		var y := 360.0 + float(layer) * 198.0
		var width := 490.0 - float(layer) * 52.0
		_box(Vector3(-30, y, 66), Vector3(width, 35, 115), DARK)
		_box(Vector3(-30, y + 18.0, 66), Vector3(width * 0.87, 9, 109), PALE)
		_box(Vector3(-20, y - 4.0, 127), Vector3(width * 0.78, 4.6, 5.0), AMBER, 1.35, true)
		for index in 6:
			var x := (float(index) - 2.5) * width * 0.14 - 30.0
			_box(Vector3(x, y - 22, 110), Vector3(width * 0.045, 36, 28), SLATE)
	_box(Vector3(394, 329, -87), Vector3(270, 20, 44), IRON)
	_box(Vector3(394, 334, -61), Vector3(246, 3.0, 5.0), AMBER, 1.1, true)
	_box(Vector3(511, 160, -87), Vector3(26, 320, 38), DARK)
	_box(Vector3(-12, 910, -38), Vector3(218, 33, 85), IRON)
	_box(Vector3(-12, 916, 7), Vector3(192, 3.4, 6), AMBER, 1.0, true)
	return _mast(crown)


func _stack(base: Vector3, footprint: Vector2, height: float, stone: Color, rng: RandomNumberGenerator, tiers: int) -> Vector3:
	var deck := footprint
	var bottom := 0.0
	var center := base
	for tier in tiers:
		var fraction := 0.59 if tier == 0 else 0.41 / float(tiers - 1)
		var rise := fraction * height if tier < tiers - 1 else height - bottom
		var tone := stone.lerp(DARK if tier % 2 != 0 else PALE, 0.18)
		_box(center + Vector3.UP * (bottom + rise * 0.5), Vector3(deck.x, rise, deck.y), tone)
		_box(center + Vector3(0, bottom + rise * 0.90, 0), Vector3(deck.x + 8, rise * 0.039, deck.y + 8), DARK)
		# Контрфорсы и ленточные проёмы в масштабе секции, без сетки мелких окон.
		if tier == 0 or height > 600.0:
			for x in [-0.32, 0.30]:
				_box(center + Vector3(x * deck.x, bottom + rise * 0.46, deck.y * 0.5 + 1.0), Vector3(deck.x * 0.062, rise * 0.91, 13.0), stone)
			for y in [0.22, 0.40, 0.64, 0.82]:
				_box(center + Vector3(0, bottom + rise * y, deck.y * 0.5 + 2.8), Vector3(deck.x * 0.53, clampf(rise * 0.024, 1.6, 8.0), 6.0), DARK)
		bottom += rise
		if tier < tiers - 1:
			var next := deck * rng.randf_range(0.72, 0.86)
			var inset := (deck - next) * 0.5
			center += Vector3(inset.x * rng.randf_range(-0.95, 0.95), 0, inset.y * rng.randf_range(-0.80, 0.80))
			deck = next
	return center + Vector3.UP * height


func _mast(base: Vector3) -> Vector3:
	var height := LANDMARK_HEIGHT - base.y
	_box(base + Vector3.UP * height * 0.5, Vector3(9, height, 9), IRON)
	_box(base + Vector3.UP * (height - 3.0), Vector3(14, 6, 14), RED, 1.45)
	return Vector3(base.x, LANDMARK_HEIGHT, base.z)


func _box(center: Vector3, size: Vector3, color: Color, emission: float = 0.0, moving: bool = false) -> void:
	var key := Vector2i(floori(center.x / TILE + 0.5), floori(center.z / TILE + 0.5))
	if not _tiles.has(key):
		_tiles[key] = []
	_tiles[key].append([center, size, color, Color(emission, float(moving), fposmod(center.z * 0.005, 1.0), 0.0)])
	var bounds := AABB(center - size * 0.5, size)
	_bounds = _bounds.merge(bounds) if _has_bounds else bounds
	_has_bounds = true
	_instance_count += 1


func _commit(parent: Node3D, cube: BoxMesh, material: Material) -> int:
	for tile: Vector2i in _tiles:
		var origin := Vector3(tile.x * TILE, 0, tile.y * TILE)
		var parts: Array = _tiles[tile]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.use_custom_data = true
		multimesh.mesh = cube
		multimesh.instance_count = parts.size()
		var bounds := AABB()
		for i in parts.size():
			var part: Array = parts[i]
			var center: Vector3 = part[0] - origin
			var size: Vector3 = part[1]
			multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(size), center))
			multimesh.set_instance_color(i, part[2])
			multimesh.set_instance_custom_data(i, part[3])
			var aabb := AABB(center - size * 0.5, size)
			bounds = aabb if i == 0 else bounds.merge(aabb)
		multimesh.custom_aabb = bounds
		var visual := MultiMeshInstance3D.new()
		visual.name = "Sector_%d_%d" % [tile.x, tile.y]
		visual.position = origin
		visual.multimesh = multimesh
		visual.material_override = material
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(visual)
	return _tiles.size()
