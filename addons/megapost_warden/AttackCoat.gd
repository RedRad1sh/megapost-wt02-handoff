extends RefCounted

const Data = preload("res://addons/megapost_warden/AttackCoatProbes.gd")
const ANGLE_SLICES := 52
const HEIGHT_SLICES := 42
const FLOOR := -1.06
const HEIGHT_INTERVAL := .041
var rig: Skeleton3D
var pelvis: int
var bone_ids := PackedInt32Array()
var coat_bones := PackedByteArray()
var bind: Array[Transform3D] = []
var sampled: Array[Transform3D] = []
var correction := PackedVector3Array()
var volume := PackedFloat32Array()
var shell_centres := PackedFloat64Array()
var occupied := PackedInt32Array()
var angle_left := PackedInt32Array()
var angle_right := PackedInt32Array()
var previous := PackedVector3Array()
var saved := {}
const Kernels = preload("res://addons/megapost_warden/contact/CoatKernels.gd")
var _kernel: RefCounted
var _body_samples := PackedByteArray()
var _coat_samples := PackedByteArray()
var _palette := PackedVector3Array()

func setup(skeleton: Skeleton3D) -> void:
	rig=skeleton
	pelvis=rig.find_bone(&"pelvis")
	volume.resize(ANGLE_SLICES*HEIGHT_SLICES)
	shell_centres.resize(volume.size())
	for i in ANGLE_SLICES:
		angle_left.append(posmod(i-1, ANGLE_SLICES))
		angle_right.append((i+1) % ANGLE_SLICES)
	for name_ in Data.BONES:
		var id := rig.find_bone(name_)
		bone_ids.append(id)
		coat_bones.append(int(String(name_).begins_with("Coat_")))
		bind.append(rig.get_bone_global_rest(id).affine_inverse())
		sampled.append(Transform3D.IDENTITY)
		correction.append(Vector3.ZERO)
		previous.append(Vector3.ZERO)
	_kernel = Kernels.create()
	if _kernel != null:
		_body_samples = Kernels.pack_samples(Data.BODY)
		_coat_samples = Kernels.pack_samples(Data.COAT)
		_palette.resize(bone_ids.size()*4)

func restore() -> void:
	for index in saved: rig.set_bone_pose_position(index,saved[index])
	saved.clear()

func reset() -> void:
	previous.fill(Vector3.ZERO)

func _height(y: float) -> int:
	return floori((y-FLOOR)/HEIGHT_INTERVAL)

func _angle(point: Vector3) -> float:
	return (atan2(point.x,point.z)+PI)*float(ANGLE_SLICES)/TAU

func _project(point: Vector3, ids: Vector4i, weights: Vector4) -> Vector3:
	var value := Vector3.ZERO
	if weights.x > .000005: value += (sampled[ids.x] * point) * weights.x
	if weights.y > .000005: value += (sampled[ids.y] * point) * weights.y
	if weights.z > .000005: value += (sampled[ids.z] * point) * weights.z
	if weights.w > .000005: value += (sampled[ids.w] * point) * weights.w
	return value

func solve(delta: float, amount: float, lunge: bool) -> void:
	var waist := rig.get_bone_global_pose(pelvis)
	var space := waist.affine_inverse()
	for i in bone_ids.size():
		sampled[i]=space * rig.get_bone_global_pose(bone_ids[i]) * bind[i]
	var measured := PackedVector3Array()
	if _kernel != null:
		for i in sampled.size():
			var t := sampled[i]
			_palette[4*i]=t.basis.x; _palette[4*i+1]=t.basis.y
			_palette[4*i+2]=t.basis.z; _palette[4*i+3]=t.origin
		var result: PackedByteArray = _kernel.call(&"strike", _body_samples, _coat_samples, _palette.to_byte_array(), coat_bones)
		measured = result.to_vector3_array()
	if measured.size() == bone_ids.size(): correction = measured
	else: _measure_reference()
	_apply_correction(waist,delta,amount,lunge)

func _measure_reference() -> void:
	volume.fill(0.0)
	shell_centres.fill(0.0)
	occupied.clear()
	correction.fill(Vector3.ZERO)
	# First find the maximum in each cell, then spread it once. The envelope
	# is unchanged: every point in one cell used the same nine falloffs.
	for probe: Array in Data.BODY:
		var v := _project(probe[0],probe[1],probe[2])
		var iy := _height(v.y)
		if iy < 0 or iy >= HEIGHT_SLICES: continue
		var ix := posmod(floori(_angle(v)),ANGLE_SLICES)
		var cell := iy*ANGLE_SLICES+ix
		var rad := Vector2(v.x,v.z).length()
		if rad <= 0.0: continue
		if shell_centres[cell] == 0.0: occupied.append(cell)
		shell_centres[cell] = maxf(shell_centres[cell],rad)
	for cell in occupied:
		var ix := cell % ANGLE_SLICES
		@warning_ignore("integer_division")
		var iy := cell / ANGLE_SLICES
		var rad := shell_centres[cell]
		var left := angle_left[ix]
		var right := angle_right[ix]
		_stamp_row(iy * ANGLE_SLICES, ix, left, right, rad, rad-.008)
		if iy > 0:
			_stamp_row((iy-1) * ANGLE_SLICES, ix, left, right, rad-.013, rad-.008-.013)
		if iy + 1 < HEIGHT_SLICES:
			_stamp_row((iy+1) * ANGLE_SLICES, ix, left, right, rad-.013, rad-.008-.013)
	for sample: Array in Data.COAT:
		var v := _project(sample[0],sample[1],sample[2])
		var iy := _height(v.y)
		if iy < 0 or iy >= HEIGHT_SLICES: continue
		var ix := posmod(floori(_angle(v)),ANGLE_SLICES)
		var direction := Vector3(v.x,0,v.z)
		var radius := direction.length()
		var shell := volume[iy*ANGLE_SLICES+ix]
		if shell < .055 or radius < .01: continue
		var waist_buffer := .012*smoothstep(-.31,-.07,v.y)
		var demand := clampf(shell-radius+.025+waist_buffer,0.0,.176)
		if demand < .002: continue
		var outward := direction / radius
		var ids: Vector4i=sample[1]
		var weights: Vector4=sample[2]
		for k in 4:
			var id:=ids[k]
			if coat_bones[id]==0 or weights[k]<.095: continue
			var goal := outward*demand
			var buffered := correction[id]
			if goal.length_squared() > buffered.length_squared(): correction[id]=goal

func _apply_correction(waist: Transform3D, delta: float, amount: float, lunge: bool) -> void:
	var settle := 1.0-exp(-23.0*delta)
	for i in bone_ids.size():
		if coat_bones[i]==0: continue
		var measured := correction[i]
		var carry := previous[i].lerp(measured,settle)
		if measured.length_squared() > carry.length_squared(): carry=measured
		previous[i]=carry
		var shift := carry.limit_length(.166 if lunge else .133) * amount
		if shift.length_squared() < .000001: continue
		var id := bone_ids[i]
		var parent := rig.get_bone_global_pose(rig.get_bone_parent(id))
		saved[id]=rig.get_bone_pose_position(id)
		rig.set_bone_pose_position(id,saved[id]+parent.basis.inverse()*(waist.basis*shift))


func _stamp_row(base: int, col: int, left: int, right: int, centre: float, edge: float) -> void:
	volume[base+col] = maxf(volume[base+col], centre)
	volume[base+left] = maxf(volume[base+left], edge)
	volume[base+right] = maxf(volume[base+right], edge)
