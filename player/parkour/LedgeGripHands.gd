extends SkeletonModifier3D
## World-space palm contacts for the courier's existing full-body skeleton.
## Locomotion clips own the unweighted joints. The modifier never moves the player.

var courier: CharacterBody3D
var enabled := false
var _arms: Array[PackedInt32Array] = []
var _fingers: Array[PackedInt32Array] = []
var _chest := -1
var _aim_arm := -1
var _aim_weight := 0.0
var _aim_direction := Vector3.ZERO
var _kicking := false

func _ready() -> void:
	var rig := get_skeleton()
	_chest = rig.find_bone("spine_03")
	for side: String in ["l", "r"]:
		_arms.append(PackedInt32Array([rig.find_bone("upperarm_" + side),
			rig.find_bone("lowerarm_" + side), rig.find_bone("hand_" + side)]))
		var digits := PackedInt32Array()
		for finger in ["index", "middle", "ring", "pinky"]:
			for joint in range(1, 4):
				var id := rig.find_bone("%s_%02d_%s" % [finger, joint, side])
				if id >= 0: digits.append(id)
		_fingers.append(digits)

func begin_kick(direction: Vector3) -> void:
	_kicking = _aim_weight > 0.0
	if not direction.is_zero_approx(): _aim_direction = direction

func _process_modification_with_delta(delta: float) -> void:
	if not enabled or not is_instance_valid(courier): return
	var m := courier.get("parkour") as ParkourMotor
	if m == null or courier.get("_recovering") or courier.get("spectator_mode") or GameManager.is_modal_open():
		_aim_arm = -1; _aim_weight = 0.0; _kicking = false
		return
	var rig := get_skeleton()
	if _kicking and m.state == m.S.AIR and _aim_arm >= 0 and not _arms[_aim_arm].has(-1):
		# Keep the outgoing gesture through takeoff; neither hand pins in air.
		_aim_hand(rig, _arms[_aim_arm], _aim_arm, _aim_direction, smoothstep(0.0, 1.0, _aim_weight))
		_aim_weight = move_toward(_aim_weight, 0.0, delta * 8.0)
		if _aim_weight <= 0.0: _kicking = false
		return
	_kicking = false
	if m.state not in [m.S.LEDGE_HANG, m.S.LEDGE_PULLUP, m.S.LEDGE_DESCEND, m.S.LEDGE_LEAP]:
		_aim_arm = -1; _aim_weight = 0.0
		return
	var w := m.walls
	var n := w.ledge_normal
	var right := Vector3.UP.cross(n)
	if n.length_squared() < 0.5: return
	var aim := w.ledge_jump_direction()
	if m.state != m.S.LEDGE_HANG or w.catch_progress < 1.0 or w.shimmy_active or w.transfer_active:
		_aim_arm = -1; _aim_weight = 0.0
	elif not aim.is_zero_approx():
		var side_dot := aim.dot(right)
		# Не меняем опорную кисть, если мышь прошла через угол 180°.
		if _aim_arm < 0: _aim_arm = 0 if side_dot < -0.08 else 1
		_aim_direction = aim
		_aim_weight = move_toward(_aim_weight, 1.0, delta * 7.5)
	else:
		_aim_weight = move_toward(_aim_weight, 0.0, delta * 8.0)
		if _aim_weight == 0.0: _aim_arm = -1
	var open := smoothstep(0.0, 1.0, _aim_weight)
	if open > 0.0 and _chest >= 0:
		var parent := rig.get_bone_global_pose(rig.get_bone_parent(_chest)).basis.orthonormalized()
		var up := parent.inverse() * (rig.global_basis.inverse() * Vector3.UP)
		var twist := Quaternion(up.normalized(), deg_to_rad(23.0) * open * (1.0 if _aim_arm == 0 else -1.0))
		rig.set_bone_pose_rotation(_chest, (twist * rig.get_bone_pose_rotation(_chest)).normalized())
	for i in 2:
		var arm := _arms[i]
		if arm.has(-1): continue
		var s := -1.0 if i == 0 else 1.0
		var lip := w.ledge_lip
		var wt := smoothstep(0.12 + i * 0.10, 0.82 + i * 0.08, w.catch_progress)
		var press := 0.0
		var lift := 0.0
		if m.state == m.S.LEDGE_LEAP:
			if w.leap_progress < 0.50:
				wt = 1.0 - smoothstep(0.02, 0.18, w.leap_progress)
			else:
				lip = w.next_ledge_lip()
				var lead := (i == 0) == w.leap_left
				wt = smoothstep(0.67 if lead else 0.75, 0.97, w.leap_progress)
		elif m.state in [m.S.LEDGE_PULLUP, m.S.LEDGE_DESCEND]:
			var t := w.descend_pose() if m.state == m.S.LEDGE_DESCEND else w.pullup_progress
			press = smoothstep(0.08, 0.42, t)
			wt = 1.0 - smoothstep(0.37 + i * 0.06, 0.55 + i * 0.07, t)
		elif w.transfer_active:
			var lead := (i == 0) == w.transfer_lead_left
			var t := w.transfer_progress
			var reach := smoothstep(0.13, 0.70, t) if lead else smoothstep(0.75, 0.99, t)
			lift = sin(PI * reach)
			lip = lip.lerp(w.next_ledge_lip(), reach)
		elif w.shimmy_active:
			var lead := (s > 0.0) == (w.shimmy_dir < 0)
			var t := w.shimmy_progress
			var reach := smoothstep(0.07, 0.51, t) if lead else smoothstep(0.41, 0.95, t)
			lip = lip.lerp(w.next_ledge_lip(), reach)
			wt *= 1.0 - 0.85 * sin(PI * reach)
		if wt < 0.001: continue
		# The wrist clears the front face; the knuckles pass over its top, not
		# through it. During a reach the whole hand arcs outside both profiles.
		var target := lip + right * (s * (0.18 + 0.045 * lift)) + n * (lerpf(0.113, 0.081, press) + 0.18 * lift)
		target.y += lerpf(0.044, 0.052, press) + 0.045 * lift
		_solve(rig, arm, target, n, s, wt, press)
		if i == _aim_arm and open > 0.0:
			_aim_hand(rig, arm, i, _aim_direction, open)

func _aim_hand(rig: Skeleton3D, arm: PackedInt32Array, i: int, aim: Vector3, weight: float) -> void:
	var cam := courier.get_node_or_null(^"Head/Camera3D") as Camera3D
	if cam == null: return
	var right := cam.global_basis.x.normalized()
	var up := cam.global_basis.y.normalized()
	var pitch := clampf(cam.rotation.x, deg_to_rad(-53.0), deg_to_rad(15.0))
	var line := aim * cos(pitch) + Vector3.UP * sin(pitch)
	var shoulder := rig.to_global(rig.get_bone_global_pose(arm[0]).origin)
	var lateral := clampf((shoulder - cam.global_position).dot(right), -.20, .20)
	var wrist := cam.global_position + line * 0.31 + right * lateral - up * 0.14
	var fingers := (aim * 0.84 + line * 0.48 - Vector3.UP * 0.23).normalized()
	var across := Vector3.UP.slide(fingers).normalized() * (-1.0 if i == 0 else 1.0)
	_solve_arm(rig, arm, wrist, Vector3.DOWN + right * lateral * 1.6, fingers, across, weight)
	for finger in _fingers[i]:
		_blend(rig, finger, rig.get_bone_rest(finger).basis.get_rotation_quaternion(), weight * 0.94)

func _solve(rig: Skeleton3D, arm: PackedInt32Array, world_wrist: Vector3, n: Vector3,
		side: float, weight: float, press: float) -> void:
	var dir := (-n + Vector3.UP * lerpf(0.085, 0.025, press)).normalized()
	var pole := Vector3.DOWN * (1.0 - press) + n * 0.34 + Vector3.UP.cross(n) * (side * 0.62)
	_solve_arm(rig, arm, world_wrist, pole, dir, Vector3.UP.slide(dir).normalized() * side, weight, true)

func _solve_arm(rig: Skeleton3D, arm: PackedInt32Array, world_wrist: Vector3, pole: Vector3,
		hand_dir: Vector3, hand_side: Vector3, weight: float, contact := false) -> void:
	var shoulder := rig.get_bone_global_pose(arm[0]).origin
	var elbow := rig.get_bone_global_pose(arm[1]).origin
	var wrist := rig.get_bone_global_pose(arm[2]).origin
	var dir := rig.to_local(world_wrist) - shoulder
	var a := shoulder.distance_to(elbow)
	var b := elbow.distance_to(wrist)
	var reach := a + b - 0.009
	var d := dir.length()
	if d < absf(a - b) + 0.015 or (contact and d > reach + 0.20): return
	# Fade unreachable contacts instead of stretching the arm or moving its origin.
	if contact: weight *= 1.0 - smoothstep(reach + 0.012, reach + 0.20, d)
	var axis := dir / d
	d = minf(d, reach)
	var inv := rig.global_basis.inverse()
	var bend := (inv * pole).slide(axis).normalized()
	if bend.is_zero_approx(): return
	var x := (a*a - b*b + d*d) / (2.0*d)
	var joint := shoulder + axis*x + bend*sqrt(maxf(0.0, a*a - x*x))
	var upper := shoulder.direction_to(joint)
	var fore := joint.direction_to(shoulder + axis*d)
	var hinge := upper.cross(fore).normalized()
	if hinge.is_zero_approx(): return
	var fingers := (inv * hand_dir).normalized()
	var side_x := (inv * hand_side).normalized()
	var q0 := Basis(hinge, upper, hinge.cross(upper)).get_rotation_quaternion()
	var q1 := Basis(hinge, fore, hinge.cross(fore)).get_rotation_quaternion()
	var q2 := Basis(side_x, fingers, side_x.cross(fingers)).get_rotation_quaternion()
	var parent := rig.get_bone_global_pose(rig.get_bone_parent(arm[0])).basis.get_rotation_quaternion()
	_blend(rig, arm[0], parent.inverse() * q0, weight)
	_blend(rig, arm[1], q0.inverse() * q1, weight)
	_blend(rig, arm[2], q1.inverse() * q2, weight)

func _blend(rig: Skeleton3D, bone: int, q: Quaternion, weight: float) -> void:
	rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone).slerp(q.normalized(), weight))
