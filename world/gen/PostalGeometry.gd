class_name PostalGeometry
extends RefCounted
## Инстансы геометрии и коллизии группируются по строительным секциям.

enum Finish { CONCRETE, PANEL, DARK, DECK, METAL, GLASS, COLD_GLASS, WARM_GLASS, RUST, PAINT }
enum Primitive { BOX, TUBE, BATTER }

const Biome := preload("res://world/gen/PostalBiome.gd")
const BIOME_SIGNAL_BASE := 10
const INTERIOR_FINISH_BASE := 30
const INTERIOR_PALETTE := [Color("#7e6852"), Color("#c8b991"), Color("#506864"), Color("#6d6d64")]
const WEATHER := preload("res://world/gen/PostalWeathering.gdshader")
const TEXTURE := preload("res://assets/materials/postal/aggregate.png")
const PALETTE := [
	Color("#686971"), Color("#7d7e83"), Color("#41444c"), Color("#65666b"), Color("#343842"),
	Color("#212836"), Color("#373b4c"), Color("#8c7255"), Color("#453938"), Color("#958260"),
]

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}
var _instances: Dictionary = {}
var _colliders: Array[Array] = []
var _count := 0


static func finish(id: int) -> Material:
	if _materials.has(id):
		return _materials[id]
	var material: Material
	if id >= INTERIOR_FINISH_BASE:
		material = weathered(INTERIOR_PALETTE[id - INTERIOR_FINISH_BASE], 3.0)
	elif id >= BIOME_SIGNAL_BASE:
		var indicator := StandardMaterial3D.new()
		var tint: Color = Biome.SIGNALS[id - BIOME_SIGNAL_BASE]
		indicator.albedo_color = tint
		indicator.emission_enabled = true
		indicator.emission = tint
		indicator.emission_energy_multiplier = 0.58
		indicator.roughness = 0.72
		material = indicator
	elif id in [Finish.GLASS, Finish.COLD_GLASS, Finish.WARM_GLASS]:
		var solid := StandardMaterial3D.new()
		solid.albedo_color = PALETTE[id]
		solid.roughness = 0.63
		solid.metallic = 0.08
		if id != Finish.GLASS:
			solid.emission_enabled = true
			solid.emission = solid.albedo_color
			solid.emission_energy_multiplier = 0.19 if id == Finish.COLD_GLASS else 0.29
		material = solid
	else:
		var kind := 0.0
		match id:
			Finish.DECK: kind = 1.0
			Finish.METAL, Finish.RUST: kind = 2.0
			Finish.DARK: kind = 3.0
			Finish.PAINT: kind = 4.0
		material = weathered(PALETTE[id], kind)
	_materials[id] = material
	return material


static func weathered(tint: Color, kind: float) -> ShaderMaterial:
	var surface := ShaderMaterial.new()
	surface.shader = WEATHER
	surface.set_shader_parameter("aggregate", TEXTURE)
	surface.set_shader_parameter("base_tint", tint)
	surface.set_shader_parameter("surface_type", kind)
	surface.set_shader_parameter("relief", 0.0025 if kind == 2.0 else (0.008 if kind == 1.0 else 0.0043))
	return surface


func box(center: Vector3, dimensions: Vector3, material: int, rotation: Basis = Basis.IDENTITY, solid: bool = false) -> void:
	_emit(Primitive.BOX, material, center, dimensions, rotation)
	if solid:
		collider(center, dimensions, rotation)


func collider(center: Vector3, dimensions: Vector3, rotation: Basis = Basis.IDENTITY) -> void:
	_colliders.append([dimensions, Transform3D(rotation, center)])


func tube(start: Vector3, end: Vector3, radius: float, material: int) -> void:
	var delta := end - start
	if delta.length_squared() < 0.0001:
		return
	var orientation := Basis(Quaternion(Vector3.UP, delta.normalized()))
	_emit(Primitive.TUBE, material, (start + end) * 0.5, Vector3(radius * 2.0, delta.length(), radius * 2.0), orientation)


func beam(start: Vector3, end: Vector3, width: float, depth: float, material: int) -> void:
	var delta := end - start
	if delta.length_squared() < 0.0001:
		return
	var direction := delta.normalized()
	var up := Vector3.RIGHT if absf(direction.y) > 0.999 else Vector3.UP
	var rotation := Basis.looking_at(direction, up, true)
	box((start + end) * 0.5, Vector3(width, depth, delta.length()), material, rotation)


func guard_collider(a: Vector3, b: Vector3, width: float, height: float) -> void:
	var delta := b - a
	var basis := Basis.looking_at(delta.normalized(), Vector3.UP, true)
	collider((a + b) * 0.5 + Vector3.UP * height * 0.5, Vector3(width, height, delta.length()), basis)


func batter(center: Vector3, dimensions: Vector3, outward: Vector3, material: int) -> void:
	_emit(Primitive.BATTER, material, center, dimensions, Basis(Vector3.UP, atan2(outward.x, outward.z)))


func _emit(primitive: int, material: int, center: Vector3, dimensions: Vector3, rotation: Basis) -> void:
	var key := Vector2i(primitive, material)
	if not _instances.has(key):
		_instances[key] = []
	_instances[key].append(Transform3D(rotation * Basis.from_scale(dimensions), center))
	_count += 1


func commit(parent: Node3D) -> Dictionary:
	for key: Vector2i in _instances:
		var entries: Array = _instances[key]
		var multi := MultiMesh.new()
		multi.mesh = _unit_mesh(key.x)
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.instance_count = entries.size()
		var bounds := AABB()
		for i in entries.size():
			var xf: Transform3D = entries[i]
			multi.set_instance_transform(i, xf)
			var extent := xf * AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
			bounds = extent if i == 0 else bounds.merge(extent)
		multi.custom_aabb = bounds
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multi
		instance.material_override = finish(key.y)
		if key.y in [Finish.GLASS, Finish.COLD_GLASS, Finish.WARM_GLASS, Finish.PAINT]:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(instance)
	if not _colliders.is_empty():
		var body := StaticBody3D.new()
		for command: Array in _colliders:
			var node := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = command[0]
			node.shape = shape
			node.transform = command[1]
			body.add_child(node)
		parent.add_child(body)
	return {"boxes": _count, "models": 0, "shapes": _colliders.size(), "batches": _instances.size()}


static func _unit_mesh(primitive: int) -> Mesh:
	if _meshes.has(primitive):
		return _meshes[primitive]
	var mesh: Mesh
	match primitive:
		Primitive.TUBE:
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.5
			cylinder.bottom_radius = 0.5
			cylinder.height = 1.0
			cylinder.radial_segments = 12
			cylinder.rings = 0
			mesh = cylinder
		Primitive.BATTER:
			var lower := PackedVector3Array([Vector3(-.5,-.5,-.5), Vector3(-.5,-.5,.5), Vector3(.5,-.5,.5), Vector3(.5,-.5,-.5)])
			var upper := PackedVector3Array([Vector3(-.5,.5,-.5), Vector3(-.5,.5,-.13), Vector3(.5,.5,-.13), Vector3(.5,.5,-.5)])
			mesh = _prism(lower, upper)
		_:
			var cube := BoxMesh.new()
			cube.size = Vector3.ONE
			mesh = cube
	_meshes[primitive] = mesh
	return mesh


static func slab(parent: Node3D, surface: PackedVector3Array, support: PackedVector3Array, thickness: float, material: int) -> void:
	var underside := PackedVector3Array()
	for corner in surface:
		underside.append(corner + Vector3.DOWN * thickness)
	var instance := MeshInstance3D.new()
	instance.mesh = _prism(underside, surface)
	instance.material_override = finish(material)
	parent.add_child(instance)
	var hull := ConvexPolygonShape3D.new()
	var points := support.duplicate()
	for corner in support:
		points.append(corner + Vector3.DOWN * thickness)
	hull.points = points
	var collider_node := CollisionShape3D.new()
	collider_node.shape = hull
	var body := StaticBody3D.new()
	body.add_child(collider_node)
	parent.add_child(body)


static func _prism(lower: PackedVector3Array, upper: PackedVector3Array) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_face(surface, upper, Vector3.UP)
	_face(surface, lower, Vector3.DOWN)
	var center := Vector3.ZERO
	for point in lower:
		center += point
	center /= float(lower.size())
	for i in lower.size():
		var j := (i + 1) % lower.size()
		var polygon := PackedVector3Array([lower[i], lower[j], upper[j], upper[i]])
		var normal := (polygon[1] - polygon[0]).cross(polygon[3] - polygon[0]).normalized()
		var radial := (lower[i] + lower[j]) * 0.5 - center
		if normal.dot(radial) < 0.0:
			normal = -normal
		_face(surface, polygon, normal)
	return surface.commit()


static func _face(surface: SurfaceTool, points: PackedVector3Array, normal: Vector3) -> void:
	var reverse := (points[1] - points[0]).cross(points[2] - points[0]).dot(normal) > 0.0
	for i in range(1, points.size() - 1):
		var a := points[i + (1 if reverse else 0)]
		var b := points[i + (0 if reverse else 1)]
		for point in [points[0], a, b]:
			surface.set_normal(normal)
			surface.add_vertex(point)
