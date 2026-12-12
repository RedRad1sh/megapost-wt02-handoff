extends RefCounted

const Mats = preload("res://world/WorldMaterials.gd")

## Кэш ограничен вариантами раскладки, а не координатами посещённых ячеек.
const CACHE_LIMIT := 32
static var _mesh_cache: Dictionary = {}
var _origin := Vector3.ZERO
var _commands: Array = []
var _surfaces: Dictionary = {}

## Команды задаются локально; origin переносит готовые меши без потери точности.
func set_origin(origin: Vector3) -> void:
	_origin = origin

func pylon(center: Vector3, height: float) -> void:
	_commands.append([0, center, height])

func portal(origin: Vector3, outward: Vector3) -> void:
	_commands.append([1, origin, outward])


func _emit_pylon(center: Vector3, height: float) -> void:
	var origin := center - Vector3.UP * height * 0.5
	var concrete: Material = Mats.concrete_dark()
	var steel: Material = Mats.dark_steel()
	var trim: Material = Mats.steel()
	_prism(origin, Basis.IDENTITY, Vector2(2.18, 2.18), Vector2(2.18, 2.18), height, 0.25, concrete)
	for y in [2.0, height - 0.65]:
		if y < 0.0 or y + 0.65 > height:
			continue
		_prism(origin + Vector3.UP * y, Basis.IDENTITY, Vector2(2.5, 2.5), Vector2(2.5, 2.5), 0.16, 0.18, steel)
		_prism(origin + Vector3.UP * (y + 0.16), Basis.IDENTITY, Vector2(2.5, 2.5), Vector2(2.18, 2.18), 0.49, 0.22, trim)
	for y in [10.0, 18.0]:
		if y - 0.275 < 0.0 or y + 0.275 > height:
			continue
		_prism(origin + Vector3.UP * (y - 0.275), Basis.IDENTITY, Vector2(2.85, 2.85), Vector2(2.85, 2.85), 0.55, 0.26, steel)
		for rim in [-0.275, 0.215]:
			_prism(origin + Vector3.UP * (y + rim), Basis.IDENTITY, Vector2(2.87, 2.87), Vector2(2.87, 2.87), 0.06, 0.26, trim)
	for face in 4:
		var basis := Basis(Vector3.UP, float(face) * PI * 0.5)
		if height > 1.3:
			for rib_x in [-0.78, 0.78]:
				_prism(origin + basis * Vector3(rib_x, 0.65, 1.15), basis, Vector2(0.18, 0.20), Vector2(0.18, 0.20), height - 1.3, 0.035, trim)
		for y in [2.08, 10.0, 18.0]:
			if y - 0.10 < 0.0 or y + 0.10 > height or (y < 3.0 and height < 2.65) or (y > 3.0 and y + 0.275 > height):
				continue
			for x in [-0.72, 0.72]:
				var depth := 1.415 if y > 3.0 else 1.24
				_bolt(origin + basis * Vector3(x, y, depth), basis, 0.10, trim)
		for y in [5.5, 13.5, 21.5]:
			if y + 0.055 > height:
				continue
			_prism(origin + basis * Vector3(0, y, 1.09), basis, Vector2(1.35, 0.035), Vector2(1.35, 0.035), 0.055, 0.01, steel)


func _emit_portal(origin: Vector3, outward: Vector3) -> void:
	var basis := Basis(Vector3.UP, atan2(outward.x, outward.z))
	var stone: Material = Mats.concrete_dark()
	var steel: Material = Mats.dark_steel()
	var trim: Material = Mats.steel()
	for side in [-1.0, 1.0]:
		var post := origin + basis * Vector3(side * 3.55, 0, 0)
		_prism(post, basis, Vector2(0.94, 0.76), Vector2(0.94, 0.76), 5.2, 0.14, stone)
		_prism(post + Vector3.UP * 4.6, basis, Vector2(1.1, 0.9), Vector2(1.1, 0.9), 0.6, 0.10, steel)
		_prism(post, basis, Vector2(1.1, 0.9), Vector2(1.1, 0.9), 0.18, 0.10, steel)
		_prism(post + Vector3.UP * 0.18, basis, Vector2(1.1, 0.9), Vector2(0.94, 0.76), 0.42, 0.12, trim)
		for face in [-1.0, 1.0]:
			for rib in [-0.30, 0.30]:
				_prism(post + basis * Vector3(rib, 0.6, face * 0.40), basis, Vector2(0.10, 0.08), Vector2(0.10, 0.08), 4.0, 0.02, trim)
			var front := basis * Basis(Vector3.UP, PI if face < 0 else 0.0)
			for y in [0.34, 4.85]:
				for x in [-0.29, 0.29]:
					var depth := 0.405 if y < 1.0 else 0.44
					_bolt(post + basis * Vector3(x, y, face * depth), front, 0.075, trim)
			_prism(post + basis * Vector3(0, 1.15, face * 0.39), basis, Vector2(0.48, 0.05), Vector2(0.48, 0.05), 0.65, 0.02, steel)
		var brace_start := origin + basis * Vector3(side * 3.62, 4.58, 0)
		var brace_end := origin + basis * Vector3(side * 2.75, 5.33, 0)
		var delta := basis.inverse() * (brace_end - brace_start)
		_prism(brace_start, basis * Basis(Quaternion(Vector3.UP, delta.normalized())), Vector2(0.18, 0.58), Vector2(0.18, 0.58), delta.length(), 0.035, trim)
	var horizontal := basis * Basis(Vector3.FORWARD, PI * 0.5)
	for y in [4.7, 5.4]:
		_prism(origin + basis * Vector3(-4.1, y, 0), horizontal, Vector2(0.20, 1.05), Vector2(0.20, 1.05), 8.2, 0.055, trim)
	_prism(origin + basis * Vector3(-4.1, 5.05, 0), horizontal, Vector2(0.50, 0.52), Vector2(0.50, 0.52), 8.2, 0.065, steel)
	for x in [-3.55, -1.78, 0.0, 1.78, 3.55]:
		_prism(origin + basis * Vector3(x, 4.8, 0), basis, Vector2(0.10, 0.95), Vector2(0.10, 0.95), 0.50, 0.02, trim)
	_prism(origin + basis * Vector3(-1.4, 4.54, 0), horizontal, Vector2(0.22, 0.52), Vector2(0.22, 0.52), 2.8, 0.04, steel)
	_prism(origin + basis * Vector3(-1.25, 4.44, 0), horizontal, Vector2(0.12, 0.34), Vector2(0.12, 0.34), 2.5, 0.025, Mats.emissive_amber())
	for x in [-1.1, -0.55, 0.0, 0.55, 1.1]:
		_prism(origin + basis * Vector3(x, 4.36, 0), basis, Vector2(0.035, 0.38), Vector2(0.035, 0.38), 0.14, 0.01, trim)


func commit(parent: Node3D) -> void:
	if _commands.is_empty():
		return
	# Локальные координаты дают повторное использование между станциями.
	# UV привязаны к станции: перенос меша не меняет размер/плотность текстуры.
	var key := var_to_bytes(_commands).hex_encode()
	if not _mesh_cache.has(key):
		for command in _commands:
			if command[0] == 0:
				_emit_pylon(command[1], command[2])
			else:
				_emit_portal(command[1], command[2])
		var meshes: Array = []
		for material in _surfaces:
			var surface: SurfaceTool = _surfaces[material]
			surface.generate_tangents()
			meshes.append([surface.commit(), material])
		_surfaces.clear()
		if _mesh_cache.size() >= CACHE_LIMIT:
			_mesh_cache.erase(_mesh_cache.keys()[0])
		_mesh_cache[key] = meshes
	for item in _mesh_cache[key]:
		var visual := MeshInstance3D.new()
		visual.name = "StationProfiles"
		visual.mesh = item[0]
		visual.material_override = item[1]
		visual.position = _origin
		parent.add_child(visual)
	_commands.clear()


func _prism(origin: Vector3, basis: Basis, bottom: Vector2, top: Vector2, height: float, bevel: float, material: Material) -> void:
	var lower := _outline(bottom, bevel)
	var upper := _outline(top, bevel)
	var lo: Array[Vector3] = []
	var hi: Array[Vector3] = []
	for i in 8:
		lo.append(origin + basis * Vector3(lower[i].x, 0, lower[i].y))
		hi.append(origin + basis * Vector3(upper[i].x, height, upper[i].y))
	for i in 8:
		var next := (i + 1) % 8
		var normal := (hi[i] - lo[i]).cross(lo[next] - lo[i]).normalized()
		_face([lo[i], hi[i], hi[next], lo[next]], normal, material)
	_face(lo, -basis.y, material)
	_face(hi, basis.y, material)


func _outline(size: Vector2, bevel: float) -> Array[Vector2]:
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, h.y) * 0.8)
	return [Vector2(-h.x + b, -h.y), Vector2(h.x - b, -h.y), Vector2(h.x, -h.y + b), Vector2(h.x, h.y - b), Vector2(h.x - b, h.y), Vector2(-h.x + b, h.y), Vector2(-h.x, h.y - b), Vector2(-h.x, -h.y + b)]


func _bolt(center: Vector3, basis: Basis, radius: float, material: Material) -> void:
	var ring: Array[Vector3] = []
	var back: Array[Vector3] = []
	for i in 6:
		var a := TAU * float(i) / 6.0
		var offset := Vector3(cos(a) * radius, sin(a) * radius, 0)
		back.append(center + basis * offset)
		ring.append(center + basis * (offset + Vector3(0, 0, 0.07)))
	_face(ring, basis.z, material)
	for i in 6:
		var next := (i + 1) % 6
		var normal := ((ring[i] + ring[next]) * 0.5 - center - basis.z * 0.07).normalized()
		_face([back[i], ring[i], ring[next], back[next]], normal, material)


func _face(points: Array[Vector3], normal: Vector3, material: Material) -> void:
	if not _surfaces.has(material):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces[material] = surface
	var surface: SurfaceTool = _surfaces[material]
	var dominant := normal.abs().max_axis_index()
	var u := Vector3.BACK if dominant == Vector3.AXIS_X else Vector3.RIGHT
	var v := Vector3.BACK if dominant == Vector3.AXIS_Y else Vector3.UP
	for i in range(1, points.size() - 1):
		var triangle: Array[Vector3] = [points[0], points[i], points[i + 1]]
		if (triangle[1] - triangle[0]).cross(triangle[2] - triangle[0]).dot(normal) > 0:
			triangle.reverse()
		for point in triangle:
			surface.set_normal(normal)
			surface.set_uv(Vector2(point.dot(u), -point.dot(v)) * 0.085)
			surface.set_color(Color.WHITE)
			surface.add_vertex(point)
