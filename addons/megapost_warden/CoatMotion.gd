extends RefCounted
## Springs carry the cloth's momentum after the animation has evaluated the actual limb pose.
var skeleton: Skeleton3D
var pelvis: int
var bindings: Array[int] = []
var parent_ids: Array[int] = []
var depths := PackedFloat32Array()
var outer: Array[Vector3] = []
var baked: Array[Vector3] = []
var offset: Array[Vector3] = []
var spring_velocity: Array[Vector3] = []
var pending := false
var previous_speed := Vector3.ZERO
var speed_ready := false
var hem_delta: Array[Vector3] = []
var capsules: Array[Vector3i] = []
var radii := PackedFloat32Array()
const PROBES = preload("res://addons/megapost_warden/CoatProbes.gd").PROBES
const REAR_RADII := [.078,.071,.076]
const REAR_CELL := 0.16
var rest_points: Array[Vector3] = []
var rear_offset := PackedFloat32Array()
var rear_peak := PackedFloat32Array()
var _cloth_points: Array[Vector3] = []
var _starts: Array[Vector3] = []
var _ends: Array[Vector3] = []
var _low: Array[Vector3] = []
var _high: Array[Vector3] = []
var _weights := PackedFloat64Array()
var _trail_scale := PackedFloat64Array()
const Kernels = preload("res://addons/megapost_warden/contact/CoatKernels.gd")
var _kernel: RefCounted
var _rear_samples := PackedByteArray()
var _spheres := PackedVector4Array()


func setup(rig: Skeleton3D) -> void:
	skeleton = rig
	pelvis = rig.find_bone("pelvis")
	for row in range(1,7):
		for column in range(10):
			var idx := rig.find_bone("Coat_%d_%d" % [row,column])
			if idx < 0: continue
			bindings.push_back(idx)
			parent_ids.push_back(rig.get_bone_parent(idx))
			rest_points.append(rig.get_bone_global_rest(idx).origin)
			rear_offset.append(0.0)
			rear_peak.append(0.0)
			depths.append(float(row)/6.0)
			var a := lerpf(.34,TAU-.34,float(column)/9.0)
			outer.push_back(Vector3(sin(a),0,cos(a)))
			_weights.append(pow(depths[-1],1.65))
			_trail_scale.append(lerpf(.58,1.0,smoothstep(-.7,.35,outer[-1].z)))
			_cloth_points.append(Vector3.ZERO)
			baked.push_back(Vector3.ZERO)
			hem_delta.push_back(Vector3.ZERO)
			offset.push_back(Vector3.ZERO)
			spring_velocity.push_back(Vector3.ZERO)
	for side in ["l","r"]:
		var knee := rig.find_bone("calf_"+side)
		var thigh := rig.find_bone("thigh_"+side)
		var ankle := rig.find_bone("foot_"+side)
		var toe := rig.find_bone("ball_"+side)
		var shoulder := rig.find_bone("upperarm_"+side)
		var elbow := rig.find_bone("lowerarm_"+side)
		var wrist := rig.find_bone("hand_"+side)
		var index := rig.find_bone("middle_02_"+side)
		capsules.append_array([Vector3i(thigh,knee,0),Vector3i(knee,ankle,0),Vector3i(ankle,toe,0),Vector3i(shoulder,elbow,1),Vector3i(elbow,wrist,1),Vector3i(wrist,index,1)])
		radii.append_array([.103,.088,.108,.075,.074,.078])
	_starts.resize(capsules.size())
	_ends.resize(capsules.size())
	_low.resize(capsules.size())
	_high.resize(capsules.size())
	_kernel = Kernels.create()
	if _kernel != null: _rear_samples = Kernels.pack_samples(PROBES)


func add_impulse(global_push: Vector3) -> void:
	var impulse := skeleton.global_basis.inverse()*global_push
	for i in bindings.size():
		var degree := depths[i]
		spring_velocity[i] += impulse*degree*degree

func restore() -> void:
	if not pending: return
	for i in bindings.size(): skeleton.set_bone_pose_position(bindings[i],baked[i])
	pending = false

func solve(dt: float, actor_velocity: Vector3, ground_y: float) -> void:
	if bindings.is_empty(): return
	var pose := skeleton.get_bone_global_pose(pelvis)
	var inverse_basis := pose.basis.inverse()
	var world_velocity := skeleton.global_basis.inverse() * actor_velocity
	var accel := (world_velocity-previous_speed)/maxf(dt,.001) if speed_ready else Vector3.ZERO
	accel = accel.limit_length(24.0)
	previous_speed = world_velocity
	speed_ready = true
	var trail_base := Vector3(-world_velocity.x*.016-accel.x*.004,-accel.y*.0017,-world_velocity.z*.016-accel.z*.005)
	var damping := exp(-10.3*dt)
	for j in capsules.size():
		_starts[j] = skeleton.get_bone_global_pose(capsules[j].x).origin
		_ends[j] = skeleton.get_bone_global_pose(capsules[j].y).origin
		var pad := Vector3.ONE * (radii[j]+.051)
		_low[j] = _starts[j].min(_ends[j])-pad
		_high[j] = _starts[j].max(_ends[j])+pad
	for i in bindings.size():
		var id := bindings[i]
		baked[i] = skeleton.get_bone_pose_position(id)
		var facing := (pose.basis*outer[i]).normalized()
		var point := skeleton.get_bone_global_pose(id).origin
		# Follow the inertia of the shell and leave the fixed waistband pinned.
		# Keep the two original vector operations, including their rounding.
		var trail := trail_base*_weights[i]*_trail_scale[i]
		var centre := pose.origin
		centre.y = point.y
		var target := _contacts(point+trail,facing,centre,_weights[i],ground_y,outer[i].z)-point
		var spring := target-offset[i]
		spring_velocity[i] += spring*(128.0*dt)
		spring_velocity[i] *= damping
		offset[i] = (offset[i]+spring_velocity[i]*dt).limit_length(.33)
		var settled := point+offset[i]
		var final := settled.lerp(_contacts(settled,facing,centre,_weights[i],ground_y,outer[i].z),.86)
		hem_delta[i] = final-point
	for i in bindings.size():
		var delta := hem_delta[i]
		if depths[i]>=.81:
			# The lower edge stretches as a band. Carry local contact into its neighbours
			# instead of allowing one bone to lift an isolated point.
			var col := i % 10
			var before := hem_delta[i-1] if col>0 else delta
			var after := hem_delta[i+1] if col<9 else delta
			var beside := (before+after)*.5
			var previous_row := hem_delta[i-10]
			delta = delta.lerp(beside, .47).lerp(previous_row,.20)
			delta.y = maxf(delta.y,lerpf(hem_delta[i].y,beside.y,.65))
		var parent_basis := pose.basis if parent_ids[i] == pelvis else skeleton.get_bone_global_pose(parent_ids[i]).basis
		var local := inverse_basis*delta if parent_ids[i] == pelvis else parent_basis.inverse()*delta
		skeleton.set_bone_pose_position(bindings[i],baked[i]+local)
	_solve_rear(pose, dt)
	pending = true

func _contacts(point: Vector3, facing: Vector3, centre: Vector3, depth: float, ground_y: float, outer_z: float) -> Vector3:
	var shift := 0.0
	var probe_start := point-facing*maxf(.07,(point-centre).dot(facing))
	var probe_end := point+facing*.27
	var lo := probe_start.min(probe_end)
	var hi := probe_start.max(probe_end)
	var radius_pad := lerpf(.018,.051,depth)
	var leg_scale := lerpf(.86,1.0,smoothstep(-.50,.45,outer_z))
	for j in capsules.size():
		var bounds_lo := _low[j]
		var bounds_hi := _high[j]
		if capsules[j].z == 0:
			if outer_z < -.50 or hi.x < bounds_lo.x or lo.x > bounds_hi.x or hi.y < bounds_lo.y or lo.y > bounds_hi.y or hi.z < bounds_lo.z or lo.z > bounds_hi.z: continue
			var r := (radii[j]+radius_pad)*leg_scale
			# Sweep inward as well as outward so a knee that has crossed a coloured edge
			# still finds the outside of the coat instead of pushing the hem back through it.
			var pair := Geometry3D.get_closest_points_between_segments(probe_start,probe_end,_starts[j],_ends[j])
			var distance_sq := pair[0].distance_squared_to(pair[1])
			if distance_sq < r*r:
				var required := (pair[0]-point).dot(facing)+sqrt(r*r-distance_sq)
				shift = maxf(shift,required)
		elif shift < .002:
			if point.x < bounds_lo.x or point.x > bounds_hi.x or point.y < bounds_lo.y or point.y > bounds_hi.y or point.z < bounds_lo.z or point.z > bounds_hi.z: continue
			var r := radii[j]+radius_pad
			var nearest := Geometry3D.get_closest_point_to_segment(point,_starts[j],_ends[j])
			var delta := point-nearest
			if delta.length_squared() >= r*r: continue
			var axial := delta.dot(facing)
			if axial < .04:
				var reach := sqrt(maxf(0.0,r*r-delta.length_squared()+axial*axial))
				shift = minf(shift,-minf(.105,reach+axial))
	point += facing * clampf(shift,-.10,.26)
	if depth>.66:
		point.y = maxf(point.y,ground_y+.094)
	return point


func _solve_rear(pelvis_pose: Transform3D, dt: float) -> void:
	var to_pelvis := pelvis_pose.affine_inverse()
	for i in bindings.size():
		var bone := skeleton.get_bone_global_pose(bindings[i])
		_cloth_points[i] = to_pelvis * bone.origin - rest_points[i]
		rear_peak[i] = 0.0
	# Conservative broad phase: each sphere goes in EVERY XY cell its bounds
	# touch. Full contact math still runs for candidates; no probes are dropped.
	var cells: Dictionary[Vector2i, Array] = {}
	_spheres.clear()
	for side in [0,6]:
		for piece in 3:
			var origin: Vector3 = to_pelvis * _starts[side+piece]
			var end: Vector3 = to_pelvis * _ends[side+piece]
			var radius := float(REAR_RADII[piece]) + .007
			for step in 7:
				var t := float(step) / 6.0
				var center := origin.lerp(end,t)
				if center.z > .060: continue
				var sphere := Vector4(center.x,center.y,center.z,radius)
				if _kernel != null:
					_spheres.append(sphere)
					continue
				for x in range(floori((center.x-radius)/REAR_CELL), floori((center.x+radius)/REAR_CELL)+1):
					for y in range(floori((center.y-radius)/REAR_CELL), floori((center.y+radius)/REAR_CELL)+1):
						var cell := Vector2i(x,y)
						if not cells.has(cell): cells[cell] = []
						cells[cell].append(sphere)

	if _kernel == null: _rear_contacts_reference(cells)
	elif not _spheres.is_empty():
		var result: PackedByteArray = _kernel.call(&"rear", _rear_samples, PackedVector3Array(_cloth_points).to_byte_array(), _spheres.to_byte_array())
		if result.size() != 4*rear_peak.size():
			_kernel = null
			_solve_rear(pelvis_pose,dt) # No history or bone has been changed yet.
			return
		rear_peak = result.to_float32_array()
	_release_rear(pelvis_pose,to_pelvis,dt)

func _rear_contacts_reference(cells: Dictionary[Vector2i,Array]) -> void:
	for entry in PROBES:
		var point: Vector3 = entry[0]
		var id: Vector4i = entry[1]
		var weight: Vector4 = entry[2]
		for k in 4:
			point += _cloth_points[id[k]] * weight[k]
		var cell := Vector2i(floori(point.x/REAR_CELL),floori(point.y/REAR_CELL))
		if not cells.has(cell): continue
		var gap := 0.0
		for center: Vector4 in cells[cell]:
			var radius := center.w
			var dx := point.x-center.x
			if absf(dx) >= radius: continue
			var dy := point.y-center.y
			var section := radius*radius-dx*dx-dy*dy
			if section <= 0.0: continue
			gap = maxf(gap, point.z - center.z + sqrt(section))
		if gap < .002: continue
		for k in 4:
			if weight[k] > .12:
				rear_peak[id[k]] = maxf(rear_peak[id[k]], gap * 1.06)

func _release_rear(pelvis_pose: Transform3D, to_pelvis: Transform3D, dt: float) -> void:
	# Contact takes effect on the current frame. Release is damped to avoid a
	# sudden collapse when the boot lifts away during the same stride.
	var settle := 1.0-exp(-26.0*dt)
	for i in bindings.size():
		var depth := lerpf(.318,.405,pow(depths[i],1.7)) + .036*smoothstep(.65,.97,depths[i])
		var existing := (to_pelvis * skeleton.get_bone_global_pose(bindings[i]).origin).z
		var ceiling := existing + depth
		var desired := minf(.14, rear_peak[i])
		rear_offset[i] = maxf(desired, lerpf(rear_offset[i],desired,settle))
		var correction := rear_offset[i]
		if outer[i].z < -.42:
			correction = minf(correction, ceiling)
		if absf(correction) < .0005: continue
		var parent := skeleton.get_bone_global_pose(parent_ids[i])
		var backward := parent.basis.inverse() * -pelvis_pose.basis.z
		var current := skeleton.get_bone_pose_position(bindings[i])
		skeleton.set_bone_pose_position(bindings[i], current + backward * correction)
