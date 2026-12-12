extends SkeletonModifier3D
## Visual-only IK on the courier's existing UE legs. All physics queries happen on
## physics ticks; the final solve uses the interpolated body's current transform.

var courier: CharacterBody3D
var enabled := false:
	set(value):
		enabled = value
		if not value:
			_reset(true)

enum Mode { OFF, RUN, CLIMB, HANG, PIPE_CLIMB, PIPE_SLIDE }
const RUN_STRIDE := 1.48
const CLIMB_STRIDE := 0.84
# Measured on Mannequin_F's weighted outsole, in foot-bone space (not bone +Y).
const SOLE_UP := Vector3(-0.00089, -0.51067, -0.85978)
const SOLE_FWD := Vector3(-0.00053, 0.85978, -0.51067)
const ANKLE_HEIGHT := 0.102
const PATCH_FORWARD := 0.100

class Foot:
	var bones := PackedInt32Array()
	var reach := 0.0
	var pinned := false
	var skip_stance := false
	var wants_ik := false
	var weight := 0.0
	var anchor := Vector3.ZERO # center of the supported sole patch, WORLD space
	var n := Vector3.UP
	var toe := Vector3.FORWARD
	var pole := Vector3.FORWARD
	var surface := RID()
	var shape := -1
	var last_ik: Array[Quaternion] = [] # release to live clip, not to a stale world point

var _feet: Array[Foot] = []
var _mode := Mode.OFF
var _side := 0
var _phase := 0.0
var _previous := Vector3.ZERO
var _face := Vector3.ZERO
var _travel := Vector3.ZERO
var _axis_low := Vector3.ZERO
var _axis_high := Vector3.ZERO
var _foot_frame_inv := Basis.IDENTITY

func _ready() -> void:
	process_physics_priority = 1010 # after PlayerCourier's movement and avatar motion sample
	var rig := get_skeleton()
	if rig == null:
		return
	_foot_frame_inv = Basis(SOLE_UP.cross(SOLE_FWD), SOLE_UP, SOLE_FWD).orthonormalized().inverse()
	for suffix in ["_l", "_r"]:
		var f := Foot.new()
		for bone in ["thigh", "calf", "foot", "ball"]:
			f.bones.append(rig.find_bone(bone + suffix))
		if not f.bones.has(-1):
			f.reach = rig.get_bone_rest(f.bones[1]).origin.length() + rig.get_bone_rest(f.bones[2]).origin.length()
		_feet.append(f)

func _reset(hard: bool) -> void:
	_mode = Mode.OFF
	_phase = 0.0
	for f in _feet:
		f.pinned = false
		f.skip_stance = false
		f.wants_ik = false
		if hard:
			f.weight = 0.0
			f.last_ik.clear()

func _physics_process(_dt: float) -> void:
	if not enabled or not is_instance_valid(courier) or _feet.size() != 2:
		return

	var m = courier.get(&"parkour")
	var mode := Mode.OFF
	var side := 0
	var normal := Vector3.ZERO
	var along := Vector3.ZERO
	var p := courier.global_position
	var ride = courier.get(&"_downpipe")
	if m != null and ride != null and ride.engaged:
		var pipe: Node3D = ride.active
		if is_instance_valid(pipe) and pipe.is_inside_tree() and not pipe.is_queued_for_deletion() and not ride.exiting_top:
			_axis_low = pipe.call(&"bottom_point")
			_axis_high = pipe.call(&"top_point")
			normal = (p - _axis_low).slide(Vector3.UP).normalized()
			mode = Mode.PIPE_CLIMB if ride.ascending else Mode.PIPE_SLIDE
	elif m != null:
		match m.state:
			m.S.WALLRUN:
				mode = Mode.RUN
				side = m.walls.wall_side
				normal = m.walls.wall_normal
				along = m.walls.wall_along
			m.S.WALLCLIMB:
				if not m.walls.has_turned and not m.walls.turn_180_active:
					mode = Mode.CLIMB
					normal = m.walls.wall_normal
			m.S.LEDGE_DESCEND:
				if m.walls.descend_progress > 0.68:
					mode = Mode.HANG
					normal = m.walls.ledge_normal
			m.S.LEDGE_HANG:
				mode = Mode.HANG
				normal = m.walls.ledge_normal
			m.S.LEDGE_PULLUP:
				if m.walls.pullup_progress < 0.36:
					mode = Mode.HANG
					normal = m.walls.ledge_normal
	if mode != Mode.OFF:
		var gm := get_node_or_null(^"/root/GameManager")
		if courier.collision_mask == 0 or courier.get(&"spectator_mode") or courier.get(&"_recovering") \
				or courier.get(&"_grapple_active") or courier.get(&"_mantle_active") or courier.get(&"_ladder") != null \
				or (gm != null and gm.call(&"is_modal_open")):
			mode = Mode.OFF
	if mode == Mode.OFF or normal.length_squared() < 0.5 or (mode == Mode.RUN and (side == 0 or along.is_zero_approx())):
		if _mode != Mode.OFF:
			_reset(false)
		return # No probes and no changes to ground/air gait.
	var step := p - _previous
	if _mode != mode or _side != side or step.length_squared() > 0.85 ** 2 or normal.dot(_face) < 0.88:
		_reset(step.length_squared() > 0.85 ** 2)
		step = Vector3.ZERO
	_mode = mode
	_side = side
	_face = normal.normalized()
	_travel = along.slide(_face).normalized()
	_previous = p
	match _mode:
		Mode.RUN: _phase = fposmod(_phase + maxf(0.0, step.dot(_travel)) / RUN_STRIDE, 1.0)
		Mode.CLIMB: _phase = fposmod(_phase + maxf(0.0, step.y) / CLIMB_STRIDE, 1.0)
		Mode.PIPE_CLIMB: _phase = fposmod(float(ride.climb_distance) / CLIMB_STRIDE, 1.0)
	for i in 2:
		_step_foot(i, m)

func _step_foot(i: int, m) -> void:
	var f := _feet[i]
	f.wants_ik = false
	var sign_side := -1 if i == 0 else 1
	if f.reach < 0.1 or (_mode == Mode.RUN and sign_side != _side):
		f.pinned = false
		return # outside boot follows the authored wall-pass swing
	var rig := get_skeleton()
	var hip := rig.to_global(rig.get_bone_global_pose(f.bones[0]).origin)
	var right := Vector3.UP.cross(_face).normalized()
	var n := _face
	var toe := Vector3.UP
	var pole := -n * 0.65 + right * sign_side * 0.58 + Vector3.UP * 0.24
	var aim := hip - Vector3.UP * 0.38 + right * sign_side * 0.065
	var stance := true
	var loft := 0.0
	var end_hip := hip
	var pipe := _mode == Mode.PIPE_CLIMB or _mode == Mode.PIPE_SLIDE
	if _mode == Mode.RUN or _mode == Mode.CLIMB or _mode == Mode.PIPE_CLIMB:
		# Diagonal pair: at pipe phase 0 the left hand and RIGHT boot bear weight.
		var t := _phase if _mode == Mode.RUN or i == 1 else fposmod(_phase + 0.5, 1.0)
		stance = t < 0.5
		var stride := RUN_STRIDE if _mode == Mode.RUN else CLIMB_STRIDE
		var u := clampf((t - 0.5) * 2.0, 0.0, 1.0)
		# Relative to the hip: zero world speed at toe-off and touchdown.
		var lead := stride * (0.25 - t + (0.0 if stance else smoothstep(0.0, 1.0, u)))
		loft = sin(PI * u) ** 2 if not stance else 0.0
		var direction := _travel if _mode == Mode.RUN else Vector3.UP
		if _mode == Mode.RUN:
			toe = (_travel * 0.89 + Vector3.UP * 0.46).normalized()
			pole = _travel + n * 0.45 + Vector3.UP * 0.15
			# The wall-pass clip carries the hips behind the capsule. Land ahead of
			# the hips, roll over the loaded sole, then fold the leg for the return.
			aim = hip + _travel * 0.34 - Vector3.UP * 0.38
		else:
			aim = hip - Vector3.UP * 0.31 + right * sign_side * 0.065
			# Choose a rung reachable at the END of stance, too. The body advances
			# another half-step above a newly loaded sole; the sole does not follow it.
			end_hip += Vector3.UP * (lead + 0.25 * stride)
		aim += direction * lead + Vector3.UP * (0.055 * loft)
	elif _mode == Mode.HANG:
		aim.y += 0.035 * sign_side
		if m.state == m.S.LEDGE_PULLUP and m.walls.pullup_progress > (0.30 if i == 0 else 0.23):
			f.pinned = false
			return # this knee is folding up onto the ledge in the mantle clip
		if m.walls.transfer_active:
			var front: bool = (i == 0) != m.walls.transfer_lead_left
			var k: float = m.walls.transfer_progress
			var u := smoothstep(0.18, 0.70, k) if front else smoothstep(0.49, 0.94, k)
			stance = (u <= 0.0 or u >= 1.0)
			loft = sin(PI*u) ** 2
			aim.y += 0.12 * loft
		elif m.walls.shimmy_active:
			var dir: Vector3 = _face.cross(Vector3.UP).normalized() * float(m.walls.shimmy_dir)
			var leading := dir.dot(right) * sign_side > 0.0
			var k := clampf(m.walls.shimmy_progress, 0.0, 1.0)
			var u := clampf(2.0 * k - (0.0 if leading else 1.0), 0.0, 1.0)
			stance = (k >= 0.5) if leading else (k < 0.5)
			aim += dir * (float(m.tuning.ledge_shimmy_step_distance) * (smoothstep(0.0, 1.0, u) - k))
			loft = sin(PI * u) ** 2 if not stance else 0.0
			aim.y += 0.055 * loft
	elif _mode == Mode.PIPE_SLIDE:
		# Sliding brake, not an imaginary world pin at ten metres per second.
		stance = false
		aim.y += 0.065 * sign_side
	if pipe:
		n = n.rotated(Vector3.UP, sign_side * 0.48)
		if aim.y < _axis_low.y + 0.09 or aim.y > _axis_high.y - 0.09:
			f.pinned = false
			return
	if not stance:
		f.pinned = false
		f.skip_stance = false
	elif f.skip_stance:
		return
	if f.pinned:
		var in_reach := _reachable(f, hip, f.anchor, f.n, f.toe)
		if in_reach and _patch_exists(m, f.anchor, f.n, f.toe, f.surface, f.shape):
			f.wants_ik = true
			return # Never project a new point while loaded.
		f.pinned = false
		# A disappeared collider may return during a stationary hold. Only an
		# overextended stance must wait for the next swing rather than creep.
		f.skip_stance = not in_reach and (_mode == Mode.RUN or _mode == Mode.CLIMB)
		return
	var a := aim + n * 0.16
	var b := aim - n * 0.94
	if pipe:
		var axis := Vector3(_axis_low.x, aim.y, _axis_low.z)
		a = axis + n * 0.89
		b = axis + n * 0.035 # stop at the near side; don't pick the facade behind the tube
	var hit: Dictionary = m.raycast(a, b)
	if hit.is_empty() or (hit.normal as Vector3).dot(n) < 0.83:
		return
	var at: Vector3 = hit.position
	if pipe:
		var radius := (at - _axis_low).slide(Vector3.UP).length()
		if radius < 0.10 or radius > 0.18: # skip brackets / neighbouring deck on the same chunk body
			return
	n = hit.normal
	toe = toe.slide(n).normalized()
	if toe.is_zero_approx():
		return
	# Fit a *new* step along the hit surface, never clamp a planted ankle in air.
	# Check the adjusted patch on the SAME physics shape before accepting it.
	var adjust_axis := _travel.slide(n).normalized() if _mode == Mode.RUN else Vector3.UP.slide(n).normalized()
	var delta := at + n * ANKLE_HEIGHT - toe * PATCH_FORWARD - end_hip
	var margin := 0.87 if _mode == Mode.CLIMB else 0.945 # the boost clip also lifts the pelvis
	var budget_sq := (f.reach * margin) ** 2 - delta.slide(adjust_axis).length_squared()
	if budget_sq <= 0.0:
		return
	var step_limit := sqrt(budget_sq)
	var along := delta.dot(adjust_axis)
	var correction := clampf(along, -step_limit, step_limit) - along
	if absf(correction) > 0.23:
		return
	at += adjust_axis * correction
	if not _patch_exists(m, at, n, toe, hit.rid, hit.shape):
		return
	# During flight the boot clears the face and pitches off it. No virtual plane on a miss.
	at += n * (0.16 * loft)
	toe = (toe + n * 0.24 * loft).normalized()
	n = n.slide(toe).normalized()
	if not _reachable(f, hip, at, n, toe):
		return
	f.anchor = at
	f.n = n
	f.toe = toe
	f.pole = pole
	f.surface = hit.rid
	f.shape = hit.shape
	f.pinned = stance
	f.wants_ik = true

func _reachable(f: Foot, hip: Vector3, contact: Vector3, n: Vector3, toe: Vector3) -> bool:
	var d := hip.distance_to(contact + n * ANKLE_HEIGHT - toe * PATCH_FORWARD)
	return d < f.reach * 0.982 and d > 0.11

func _patch_exists(m, at: Vector3, n: Vector3, toe: Vector3, body: RID, shape: int) -> bool:
	# Check both ends at the actual boot height. A chest hit / ledge lip isn't a foothold.
	for offset: float in [-0.075, 0.0, 0.070]:
		var p := at + toe * offset
		var h: Dictionary = m.raycast(p + n * 0.035, p - n * 0.035)
		if h.is_empty() or h.rid != body or h.shape != shape or (h.normal as Vector3).dot(n) < 0.90 \
				or absf(((h.position as Vector3) - p).dot(n)) > 0.012:
			return false
	return true

func _process_modification_with_delta(dt: float) -> void:
	if not enabled or not is_instance_valid(courier):
		return
	var rig := get_skeleton()
	for f in _feet:
		if f.weight <= 0.0 and not f.wants_ik:
			continue
		var solved := f.wants_ik and _solve(rig, f)
		f.weight = move_toward(f.weight, 1.0 if solved else 0.0, maxf(0.0, dt) * (25.0 if solved else 13.0))
		if f.weight <= 0.0 or f.last_ik.size() != 4:
			continue
		var w := smoothstep(0.0, 1.0, f.weight)
		for j in 4:
			var bone := f.bones[j]
			rig.set_bone_pose_rotation(bone, rig.get_bone_pose_rotation(bone).slerp(f.last_ik[j], w))

func _solve(rig: Skeleton3D, f: Foot) -> bool:
	var hip := rig.get_bone_global_pose(f.bones[0]).origin
	var knee := rig.get_bone_global_pose(f.bones[1]).origin
	var ankle := rig.get_bone_global_pose(f.bones[2]).origin
	var target := rig.to_local(f.anchor + f.n * ANKLE_HEIGHT - f.toe * PATCH_FORWARD)
	var axis := hip.direction_to(target)
	var a := hip.distance_to(knee)
	var b := knee.distance_to(ankle)
	var d := hip.distance_to(target)
	if d <= absf(a - b) + 0.008 or d >= a + b - 0.004:
		return false # visual root may have moved since physics; don't stretch a bone
	var inv := rig.global_basis.inverse()
	var bend := (inv * f.pole).slide(axis).normalized()
	if bend.is_zero_approx():
		return false
	var x := (a*a - b*b + d*d) / (2.0*d)
	var joint := hip + axis * x + bend * sqrt(maxf(0.0, a*a - x*x))
	var thigh := hip.direction_to(joint)
	var shin := joint.direction_to(target)
	var hinge := thigh.cross(shin).normalized() # UE leg: +Y down the segment, +X across the knee
	var q0 := Basis(hinge, thigh, hinge.cross(thigh)).get_rotation_quaternion()
	var q1 := Basis(hinge, shin, hinge.cross(shin)).get_rotation_quaternion()
	var sole := Basis(f.n.cross(f.toe), f.n, f.toe) * _foot_frame_inv
	var q2 := (inv * sole).orthonormalized().get_rotation_quaternion()
	var pelvis := rig.get_bone_global_pose(rig.get_bone_parent(f.bones[0])).basis.orthonormalized().get_rotation_quaternion()
	f.last_ik.assign([(pelvis.inverse() * q0).normalized(), (q0.inverse() * q1).normalized(),
		(q1.inverse() * q2).normalized(), rig.get_bone_rest(f.bones[3]).basis.orthonormalized().get_rotation_quaternion()])
	return true
