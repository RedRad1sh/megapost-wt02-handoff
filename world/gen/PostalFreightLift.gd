class_name PostalFreightLift
extends Node3D
## Двухостановочная кабина с воротами на площадках. Движение синхронизируется с физикой.

const WIDTH := 6.8
const DEPTH := 4.6
const HOLD := 6.5
const SPEED := 10.0
const Mat := preload("res://world/WorldMaterials.gd")

var travel: float
var _carrier: AnimatableBody3D
var _gates: Array[CollisionShape3D] = []
var _sensors: Array[Area3D] = []
var _target := 0.0
var _stop := 0
var _wait := HOLD
var _moving := false


static func build(parent: Node3D, origin: Vector3, outward: Vector3, height: float) -> PostalFreightLift:
	var lift := new()
	lift.name = "FreightLift_%d" % roundi(origin.y)
	lift.basis = Basis(Vector3.UP, atan2(outward.x, outward.z))
	lift.position = origin
	lift.travel = height
	lift._assemble()
	parent.add_child(lift)
	return lift


func _assemble() -> void:
	var steel: Material = Mat.dark_steel()
	var floor_mat: Material = Mat.concrete_dark()
	_carrier = AnimatableBody3D.new()
	_carrier.name = "Platform"
	add_child(_carrier)
	_add_box(_carrier, Vector3(0, -0.30, 0), Vector3(WIDTH, 0.60, DEPTH + 0.08), floor_mat)
	for side: float in [-1.0, 1.0]:
		_add_box(_carrier, Vector3(side * (WIDTH * 0.5 - 0.10), 0.60, 0), Vector3(0.20, 1.20, DEPTH), steel)
	_add_box(_carrier, Vector3(0, 0.60, DEPTH * 0.5 - 0.10), Vector3(WIDTH, 1.20, 0.20), steel)
	for side: float in [-1.0, 1.0]:
		var shaft := StaticBody3D.new()
		add_child(shaft)
		_add_box(shaft, Vector3(side * 3.73, travel * 0.5, 1.95), Vector3(0.54, travel + 3.0, 0.70), steel)
	for y: float in [0.0, travel]:
		var door := StaticBody3D.new()
		add_child(door)
		_gates.append(_add_box(door, Vector3(0, y + 0.68, -DEPTH * 0.5 + 0.11),
			Vector3(7.0, 1.36, 0.22), steel))
		var sensor := Area3D.new()
		sensor.collision_layer = 0
		sensor.collision_mask = 0xffffffff
		add_child(sensor)
		_sensors.append(sensor)
		var threshold := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(6.65, 2.3, 1.34)
		threshold.shape = box
		threshold.position = Vector3(0, y + 0.77, -DEPTH * 0.5 + 0.11)
		sensor.add_child(threshold)
		var signpost := Label3D.new()
		signpost.text = "ГРУЗОВОЙ ЛИФТ"
		signpost.font_size = 72
		signpost.pixel_size = 0.013
		signpost.outline_size = 8
		signpost.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		signpost.position = Vector3(0, y + 3.3, -DEPTH * 0.5 + 0.11)
		add_child(signpost)
	_set_gate(0, true)


func _physics_process(delta: float) -> void:
	if _moving:
		var height := move_toward(_carrier.position.y, _target, SPEED * delta)
		_carrier.position.y = height
		if is_equal_approx(height, _target):
			_moving = false
			_stop = 1 - _stop
			_wait = HOLD
			_set_gate(_stop, true)
		return
	_wait -= delta
	if _wait > 0.0:
		return
	for body in _sensors[_stop].get_overlapping_bodies():
		if body is CharacterBody3D or body is RigidBody3D:
			return
	_set_gate(_stop, false)
	_target = travel if _stop == 0 else 0.0
	_moving = true


func _set_gate(index: int, opened: bool) -> void:
	var shape := _gates[index]
	shape.set_deferred("disabled", opened)
	var mesh := shape.get_node("Visual") as MeshInstance3D
	mesh.visible = not opened


static func _add_box(parent: PhysicsBody3D, center: Vector3, size: Vector3, material: Material) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = size
	shape.shape = bounds
	shape.position = center
	parent.add_child(shape)
	var visual := MeshInstance3D.new()
	visual.name = "Visual"
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	visual.mesh = mesh
	shape.add_child(visual)
	return shape
