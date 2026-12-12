extends RefCounted

const SURFACE := preload("res://world/districts/service_depths/DepthSurface.gdshader")
static var _box_mesh: BoxMesh
static var _pipe_mesh: CylinderMesh
static var _material: ShaderMaterial

var _boxes: Array = []
var _pipes: Array = []
var _colliders: Array = []


func box(center: Vector3, size: Vector3, tint: Color, basis := Basis.IDENTITY, solid := false,
		treatment := 0.0, emission := 0.0) -> void:
	_boxes.append([Transform3D(basis.scaled_local(size), center), tint, Color(treatment, emission, 0.0)])
	if solid:
		collider(center, size, basis)


func collider(center: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	_colliders.append([Transform3D(basis, center), size])


func beam(a: Vector3, b: Vector3, width: float, depth: float, tint: Color, solid := false) -> void:
	var delta := b - a
	if delta.length_squared() < 0.00001:
		return
	var forward := delta.normalized()
	var up := Vector3.RIGHT if absf(forward.y) > 0.995 else Vector3.UP
	box(a.lerp(b, 0.5), Vector3(width, depth, delta.length()),
		tint, Basis.looking_at(forward, up, true), solid, 0.58)


func tube(a: Vector3, b: Vector3, radius: float, tint: Color) -> void:
	var run := b - a
	if run.length_squared() < 0.00001:
		return
	var basis := Basis(Quaternion(Vector3.UP, run.normalized()))
	_pipes.append([Transform3D(basis.scaled_local(Vector3(radius, run.length(), radius)), a.lerp(b, 0.5)),
		tint, Color(0.64, 0.0, 0.0)])


func commit(parent: Node3D, with_collision: bool, shadows := true) -> Dictionary:
	_resources()
	_batch(parent, "ConcreteAndSteel", _box_mesh, _boxes, shadows)
	_batch(parent, "DuctsAndCables", _pipe_mesh, _pipes, shadows)
	if with_collision and not _colliders.is_empty():
		var body := StaticBody3D.new()
		body.name = "ServiceDepthsCollision"
		parent.add_child(body)
		for spec: Array in _colliders:
			var shape := CollisionShape3D.new()
			var box_shape := BoxShape3D.new()
			box_shape.size = spec[1]
			shape.shape = box_shape
			shape.transform = spec[0]
			body.add_child(shape)
	return {"boxes": _boxes.size(), "pipes": _pipes.size(),
		"colliders": _colliders.size() if with_collision else 0}


static func _resources() -> void:
	if _material != null:
		return
	_box_mesh = BoxMesh.new()
	_box_mesh.size = Vector3.ONE
	_pipe_mesh = CylinderMesh.new()
	_pipe_mesh.top_radius = 1.0
	_pipe_mesh.bottom_radius = 1.0
	_pipe_mesh.height = 1.0
	_pipe_mesh.radial_segments = 24
	_pipe_mesh.rings = 0
	_material = ShaderMaterial.new()
	_material.shader = SURFACE


static func _batch(parent: Node3D, label: String, mesh: Mesh, parts: Array, shadows: bool) -> void:
	if parts.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = parts.size()
	var bounds := AABB()
	var unit := mesh.get_aabb()
	for index in parts.size():
		var part: Array = parts[index]
		var pose: Transform3D = part[0]
		multi.set_instance_transform(index, pose)
		multi.set_instance_color(index, part[1])
		multi.set_instance_custom_data(index, part[2])
		var box_bounds := pose * unit
		bounds = box_bounds if index == 0 else bounds.merge(box_bounds)
	multi.custom_aabb = bounds
	var batch := MultiMeshInstance3D.new()
	batch.name = label
	batch.multimesh = multi
	batch.material_override = _material
	if not shadows:
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(batch)
