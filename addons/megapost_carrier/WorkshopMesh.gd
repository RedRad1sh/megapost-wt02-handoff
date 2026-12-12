extends Node3D
var _materials := {}
var _boxes: Dictionary[Material, SurfaceTool] = {}
var _unit_box: BoxMesh

func _material(color: Color, metal: float) -> Material:
	var key := Vector4(color.r, color.g, color.b, metal)
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.metallic = metal
		mat.roughness = 0.67
		_materials[key] = mat
	return _materials[key]

func box(parent: Node3D, p: Vector3, size: Vector3, color: Color, metal := 0.0) -> MeshInstance3D:
	var cube := BoxMesh.new()
	cube.size = size
	cube.material = _material(color, metal)
	var obj := MeshInstance3D.new()
	obj.mesh = cube
	obj.position = p
	parent.add_child(obj)
	return obj

func add_batch_box(p: Vector3, size: Vector3, color: Color, metal := 0.0) -> void:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
	var mat := _material(color, metal)
	if not _boxes.has(mat):
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		_boxes[mat] = builder
	_boxes[mat].append_from(_unit_box, 0, Transform3D(Basis.from_scale(size), p))

func finish_box_batch() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for mat in _boxes:
		var builder := _boxes[mat]
		builder.set_material(mat)
		builder.commit(mesh)
	_boxes.clear()
	_materials.clear()
	_unit_box = null
	return mesh

func lettering(parent: Node3D, content: String, p: Vector3, yaw: float, height: float, color: Color) -> void:
	var label := Label3D.new()
	label.text = content
	label.font_size = 96
	label.pixel_size = height / 96.0
	label.outline_size = 0
	label.modulate = color
	label.position = p
	label.rotation.y = yaw
	parent.add_child(label)
