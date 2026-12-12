extends SkeletonModifier3D
## Контакт ладони на скелете тела, поверх клипа. Вторую руку ведёт сам клип.

const PALM_FORWARD := 0.45
const PALM_RISE := 0.16

var courier: CharacterBody3D
var enabled := false
var _chains: Array[PackedInt32Array] = []
var _plane := Plane()
var _along := Vector3.ZERO
var _side := 0
var _has_wall := false
var _weight := 0.0
var _phase := 0.0


func _ready() -> void:
	var rig := get_skeleton()
	for side in ["l", "r"]:
		var chain := PackedInt32Array()
		for bone in ["upperarm", "lowerarm", "hand"]:
			chain.append(rig.find_bone(bone + "_" + side))
		_chains.append(chain)


func _physics_process(delta: float) -> void:
	_has_wall = false
	if not enabled or not is_instance_valid(courier):
		_weight = 0.0
		return
	var motor = courier.get("parkour")
	if motor == null or motor.state != motor.S.WALLRUN:
		return
	var side: int = motor.walls.wall_side
	var normal: Vector3 = motor.walls.wall_normal
	var tangent: Vector3 = motor.walls.wall_along
	if side == 0 or normal.is_zero_approx() or tangent.is_zero_approx():
		return
	var probe := courier.global_position + Vector3.UP * 1.47 + tangent * 0.32
	var hit: Dictionary = motor.raycast(probe, probe - normal * 0.92)
	if hit.is_empty() or (hit.normal as Vector3).dot(normal) < 0.92:
		return
	var next_plane := Plane(hit.normal, hit.position)
	var next_along := tangent.slide(next_plane.normal).normalized()
	if next_along.is_zero_approx():
		return
	if side != _side:
		_weight = 0.0
	_side = side
	_plane = next_plane
	_along = next_along
	_has_wall = true
	_phase = fposmod(_phase + delta * motor.hspeed() * 1.28, TAU)


func _process_modification_with_delta(delta: float) -> void:
	if not enabled:
		return
	_weight = move_toward(_weight, 1.0 if _has_wall else 0.0, delta * (9.0 if _has_wall else 6.5))
	if _weight <= 0.0 or _side == 0 or _chains.size() != 2:
		return
	var chain := _chains[0 if _side < 0 else 1]
	if chain.has(-1):
		return
	var rig := get_skeleton()
	var shoulder := rig.get_bone_global_pose(chain[0]).origin
	var elbow := rig.get_bone_global_pose(chain[1]).origin
	var wrist := rig.get_bone_global_pose(chain[2]).origin
	var upper_len := shoulder.distance_to(elbow)
	var fore_len := elbow.distance_to(wrist)
	var reach := upper_len + fore_len - 0.002
	if reach <= 0.08:
		return
	var inv_basis := rig.global_basis.inverse()
	var palm_x := (inv_basis * _plane.normal * float(_side)).normalized()
	var fingers := (inv_basis * (_along * 0.73 + Vector3.UP * 0.68)).slide(palm_x).normalized()
	var palm_rotation := Basis(palm_x, fingers, palm_x.cross(fingers)).get_rotation_quaternion()
	# Плечо тела находится ниже и дальше от камеры, чем у старого POV-скелета.
	var aim := rig.to_global(shoulder) + _along * PALM_FORWARD + Vector3.UP * (PALM_RISE + 0.012 * sin(_phase))
	var goal := _plane.project(aim) + _plane.normal * 0.025
	var travel := goal - rig.to_global(shoulder)
	var normal_step := _plane.normal * travel.dot(_plane.normal)
	# В пределах досягаемости укорачиваем скольжение вдоль стены, а не отрываем ладонь от плоскости.
	var tangent_reach := sqrt(maxf(0.0, reach * reach - normal_step.length_squared()))
	var offset := normal_step.limit_length(reach) + (travel - normal_step).limit_length(tangent_reach)
	var wrist_goal := shoulder + inv_basis * offset
	var axis := shoulder.direction_to(wrist_goal)
	if axis.is_zero_approx():
		return
	var distance := clampf(shoulder.distance_to(wrist_goal), maxf(0.08, absf(upper_len - fore_len) + 0.002), reach)
	var upper_along := (upper_len ** 2 - fore_len ** 2 + distance ** 2) / (2.0 * distance)
	var bend := (inv_basis * (Vector3.DOWN + _plane.normal * 0.25)).slide(axis).normalized()
	if bend.is_zero_approx():
		bend = (elbow - shoulder).slide(axis).normalized()
	if bend.is_zero_approx():
		return
	var goal_elbow := shoulder + axis * upper_along + bend * sqrt(maxf(0.0, upper_len ** 2 - upper_along ** 2))
	var upper_dir := shoulder.direction_to(goal_elbow)
	var fore_dir := goal_elbow.direction_to(shoulder + axis * distance)
	# У обеих рук этого рига +Y идёт вдоль сегмента, +X — ось сгиба локтя.
	# Поворот только по направлению сегмента сохранял неправильную скрутку клипа.
	var hinge := upper_dir.cross(fore_dir).normalized()
	if hinge.is_zero_approx():
		return
	var old_upper := rig.get_bone_pose_rotation(chain[0])
	var old_fore := rig.get_bone_pose_rotation(chain[1])
	var old_hand := rig.get_bone_pose_rotation(chain[2])
	_set_rotation(rig, chain[0], Basis(hinge, upper_dir, hinge.cross(upper_dir)).get_rotation_quaternion())
	_set_rotation(rig, chain[1], Basis(hinge, fore_dir, hinge.cross(fore_dir)).get_rotation_quaternion())
	_set_rotation(rig, chain[2], palm_rotation)
	var weight := smoothstep(0.0, 1.0, _weight)
	rig.set_bone_pose_rotation(chain[0], old_upper.slerp(rig.get_bone_pose_rotation(chain[0]), weight))
	rig.set_bone_pose_rotation(chain[1], old_fore.slerp(rig.get_bone_pose_rotation(chain[1]), weight))
	rig.set_bone_pose_rotation(chain[2], old_hand.slerp(rig.get_bone_pose_rotation(chain[2]), weight))


func _set_rotation(rig: Skeleton3D, bone: int, rotation: Quaternion) -> void:
	var parent := rig.get_bone_global_pose(rig.get_bone_parent(bone)).basis.get_rotation_quaternion()
	rig.set_bone_pose_rotation(bone, (parent.inverse() * rotation).normalized())
