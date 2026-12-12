extends RefCounted
## Простые твёрдые объёмы в пространстве костей, вместо коллизии по 98 тыс. треугольников.
const PARTS := {
	&"Chassis": [Vector3(-0.35, 0.86, 0.0), Vector3(7.0, 4.2, 4.4)],
	&"Hip_FL": [Vector3(0.27, -0.30, 0.32), Vector3(1.1, 1.2, 0.95)],
	&"Hip_FR": [Vector3(0.27, -0.30, -0.32), Vector3(1.1, 1.2, 0.95)],
	&"Hip_AL": [Vector3(-0.17, -0.30, 0.29), Vector3(1.02, 1.22, 0.99)],
	&"Hip_AR": [Vector3(-0.18, -0.29, -0.29), Vector3(1.08, 1.23, 0.99)],
	&"Knee_FL": [Vector3(0.64, -0.41, 0.20), Vector3(1.90, 2.15, 1.1)],
	&"Knee_FR": [Vector3(0.57, -0.38, -0.20), Vector3(1.80, 2.15, 1.1)],
	&"Knee_AL": [Vector3(-0.64, -0.40, 0.17), Vector3(2.0, 2.23, 1.06)],
	&"Knee_AR": [Vector3(-0.58, -0.35, -0.17), Vector3(1.9, 2.15, 1.06)],
	&"Sole_FL": [Vector3(0.13, -0.22, -0.03), Vector3(1.79, 0.795, 0.82)],
	&"Sole_FR": [Vector3(0.13, -0.22, 0.03), Vector3(1.78, 0.8, 0.82)],
	&"Sole_AL": [Vector3(-0.10, -0.22, -0.03), Vector3(1.80, 0.795, 0.86)],
	&"Sole_AR": [Vector3(-0.10, -0.22, 0.03), Vector3(1.80, 0.795, 0.86)],
	&"Boom_L": [Vector3(2.72, -0.23, -0.014), Vector3(6.65, 2.56, 0.62)],
	&"Boom_R": [Vector3(2.72, -0.23, 0.013), Vector3(6.65, 2.56, 0.62)],
	&"Magnet_L": [Vector3(0.19, -0.033, 0.0), Vector3(0.76, 1.80, 0.58)],
	&"Magnet_R": [Vector3(0.19, -0.033, 0.0), Vector3(0.76, 1.80, 0.58)],
}


static func carrier_bodies(carrier: Node3D) -> void:
	var skeleton := carrier.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		skeleton = carrier.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for bone: StringName in PARTS:
		var index := skeleton.find_bone(bone)
		if index < 0:
			continue
		var attachment := BoneAttachment3D.new()
		attachment.name = String(bone) + "CollisionSocket"
		attachment.bone_name = bone
		skeleton.add_child(attachment)
		var body := _body(attachment, String(bone) + "Solid")
		var bounds: Array = PARTS[bone]
		_box(body, bounds[0], bounds[1])


static func cargo_body(cargo: Node3D) -> void:
	var body := _body(cargo, "CassetteSolid")
	_box(body, Vector3(1.04, -0.09, 0.0), Vector3(2.04, 2.03, 5.99))
	for z: float in [-2.5112, 2.5112]:
		for x: float in [0.16, 1.92]:
			_box(body, Vector3(x, -1.18, z), Vector3(0.35, 0.15234, 0.38))


static func _body(parent: Node3D, label: String) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = label
	body.collision_layer = 1
	body.collision_mask = 0
	# Поза приходит из скелета/LoadSocket, не из независимого tween тела.
	body.sync_to_physics = false
	parent.add_child(body)
	return body


static func _box(body: AnimatableBody3D, center: Vector3, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	collider.position = center
	body.add_child(collider)
