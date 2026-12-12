extends RefCounted

const AimProfile = preload("res://addons/megapost_warden/HumanoidAimProfile.gd")
var skeleton: Skeleton3D
var profile: AimProfile
var trunk := PackedInt32Array()
var arm := PackedInt32Array()
var ready_for_look := false
var ready_for_aim := false
var _gaze := Vector2.ZERO
var _heading := 0.0

func setup(rig: Skeleton3D, specification: AimProfile) -> void:
	skeleton = rig
	profile = specification
	trunk.clear()
	arm.clear()
	_gaze = Vector2.ZERO
	_heading = 0.0
	for name_ in profile.trunk:
		trunk.append(rig.find_bone(name_))
	for name_ in [profile.upper_arm, profile.forearm, profile.hand, profile.emitter]:
		arm.append(rig.find_bone(name_))
	ready_for_look = trunk.size() == 3 and not trunk.has(-1)
	ready_for_aim = not arm.has(-1)
	if ready_for_aim:
		ready_for_aim = rig.get_bone_parent(arm[1]) == arm[0] and rig.get_bone_parent(arm[2]) == arm[1]
		var parent := arm[3]
		while parent >= 0 and parent != arm[2]:
			parent = rig.get_bone_parent(parent)
		ready_for_aim = ready_for_aim and parent == arm[2]

## Call after sampling the base pose. Restore modifications before mixing the next frame.
func apply_gaze(target: Variant, facing: Basis, delta: float, saved: Dictionary, correction := 1.0) -> void:
	if not ready_for_look: return
	var goal := Vector2.ZERO
	var frame := facing.orthonormalized()
	var head := skeleton.get_bone_global_pose(trunk[2])
	if target is Vector3:
		var relative := frame.inverse() * (skeleton.to_local(target) - head.origin)
		if relative.length_squared() > 0.0001:
			var target_angles := _angles(relative)
			var base_angles := _angles(frame.inverse() * (head.basis * profile.look_axis))
			if absf(target_angles.x) < deg_to_rad(155): _heading = signf(target_angles.x)
			if relative.z < 0 and absf(target_angles.x) > deg_to_rad(155) and _heading != 0:
				target_angles.x = absf(target_angles.x) * _heading
			var cap: Vector2 = profile.gaze_limits * (PI / 180.0)
			target_angles = target_angles.clamp(-cap, cap)
			goal = (target_angles - base_angles * correction).clamp(-cap, cap)
	_gaze = _gaze.move_toward(goal, profile.gaze_speed * delta)
	if _gaze.length_squared() < .000001: return
	var up := frame.y
	var pitch_axis := Quaternion(up, _gaze.x) * frame.x
	for i in trunk.size():
		var weight: float = profile.shares[i]
		var delta_rotation := Quaternion(pitch_axis, -_gaze.y * weight) * Quaternion(up, _gaze.x * weight)
		_rotate(trunk[i], delta_rotation, 1.0, saved)

## Returns the emitter's residual angular error in radians. INF means outside the aim cone.
func apply_hand(target: Vector3, facing: Basis, weight: float, saved: Dictionary) -> float:
	if not ready_for_aim or weight <= 0.0: return INF
	var point := skeleton.to_local(target)
	var shoulder := skeleton.get_bone_global_pose(arm[0]).origin
	var elbow := skeleton.get_bone_global_pose(arm[1]).origin
	var palm := skeleton.get_bone_global_pose(arm[2]).origin
	var reach := point - shoulder
	var frame := facing.orthonormalized()
	var angles := _angles(frame.inverse() * reach)
	var cap: Vector2 = profile.arm_limits * (PI / 180.0)
	# Close to the vertical the azimuth is almost undefined. Keep the arm
	# clear of the mask and let the wrist finish the last few degrees.
	var steepness := smoothstep(deg_to_rad(61),deg_to_rad(83),absf(angles.y))
	var aim_yaw := lerpf(cap.x, PI, steepness)
	var inside_angles := absf(angles.x) <= aim_yaw and absf(angles.y) <= cap.y
	angles = angles.clamp(Vector2(-aim_yaw,-cap.y),Vector2(aim_yaw,cap.y))
	var forward := frame * Vector3(sin(angles.x)*cos(angles.y), sin(angles.y), cos(angles.x)*cos(angles.y))
	var top := shoulder.distance_to(elbow)
	var lower := elbow.distance_to(palm)
	if minf(top, lower) < .001: return INF
	var allowed := inside_angles and reach.length() > (top + lower)*.60
	var path := (forward * .92 + frame.x * profile.arm_side * lerpf(.12,.41,steepness) - frame.y * lerpf(.12,0.0,steepness)).normalized()
	var span := clampf((top + lower) * .965, absf(top-lower)+.001, top+lower-.001)
	var along := (top*top-lower*lower+span*span)/(2.0*span)
	var rise := sqrt(maxf(0.0, top*top-along*along))
	var pole := frame.x * profile.arm_side - frame.y * .64
	pole = (pole - path * pole.dot(path)).normalized()
	var goal_elbow := shoulder + path*along + pole*rise
	_swing(arm[0], elbow-shoulder, goal_elbow-shoulder, weight, saved)
	elbow = skeleton.get_bone_global_pose(arm[1]).origin
	palm = skeleton.get_bone_global_pose(arm[2]).origin
	_swing(arm[1], palm-elbow, shoulder+path*span-elbow, weight, saved)
	for i in 3:
		var emitter := skeleton.get_bone_global_pose(arm[3])
		var ray := point - emitter.origin if allowed else forward
		_swing(arm[2], emitter.basis * profile.emitter_axis, ray, weight if i == 0 else weight * weight, saved)
	var tip := skeleton.get_bone_global_pose(arm[3])
	if not allowed or tip.origin.distance_squared_to(point) < .01: return INF
	return (tip.basis * profile.emitter_axis).angle_to(point - tip.origin)

func _angles(local: Vector3) -> Vector2:
	return Vector2(atan2(local.x, local.z), atan2(local.y, Vector2(local.x, local.z).length()))

func _swing(bone: int, from: Vector3, to: Vector3, weight: float, saved: Dictionary) -> void:
	if minf(from.length_squared(),to.length_squared()) < .000001: return
	_rotate(bone, Quaternion(from.normalized(), to.normalized()), weight, saved)

func _rotate(bone: int, offset: Quaternion, weight: float, saved: Dictionary) -> void:
	if not saved.has(bone): saved[bone] = skeleton.get_bone_pose(bone)
	var parent := skeleton.get_bone_parent(bone)
	var frame := Quaternion.IDENTITY
	if parent >= 0:
		frame = skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var current := skeleton.get_bone_pose_rotation(bone)
	var goal := frame.inverse() * offset * frame * current
	skeleton.set_bone_pose_rotation(bone, current.slerp(goal.normalized(), weight))
