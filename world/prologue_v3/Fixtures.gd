extends RefCounted
## Small static parts use one draw group per material, shape and room.
## No new collision surfaces over the run, jump or grab lines.
var q: Node3D
var batches := {}
var parent: Node3D
var unit := BoxMesh.new()
var tube := CylinderMesh.new()
var oval := SphereMesh.new()

func install(quarter: Node3D) -> void:
	q = quarter
	unit.size = Vector3.ONE
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	tube.height = 1.0
	tube.radial_segments = 16
	tube.rings = 0
	oval.radial_segments = 12
	oval.rings = 6
	_counter()
	_homes()
	_archive()
	_service()
	_run_marks()
	_skyline()
	_walkback()
	_flush()

func _at(room: String) -> void:
	_flush()
	parent = q.get_node(room)
	q.group = parent

func _piece(role: String, shape: Mesh, pose: Transform3D) -> void:
	var key := role + ("_round" if shape==tube else ("_oval" if shape==oval else "_flat"))
	if not batches.has(key):
		batches[key] = {"shape":shape, "material":q.finish(role), "poses":[]}
	batches[key].poses.append(pose)

func _flush() -> void:
	for key in batches:
		var b: Dictionary = batches[key]
		if parent is AnimatableBody3D and b.material.uv1_world_triplanar:
			# Bake the scaled unit boxes once in cabin metres. Each finish
			# still has one draw and keeps the same pitch across seams.
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			for pose: Transform3D in b.poses:
				surface.append_from(b.shape,0,pose)
			var skin := MeshInstance3D.new()
			skin.name = "Kit_"+key
			skin.mesh = surface.commit()
			skin.material_override = b.material
			skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(skin)
			q.bind_rigid_finish(skin)
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = b.shape
		mm.instance_count = b.poses.size()
		for i in mm.instance_count:
			mm.set_instance_transform(i,b.poses[i])
		var group := MultiMeshInstance3D.new()
		group.name = "Kit_"+key
		group.multimesh = mm
		group.material_override = b.material
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(group)
	batches.clear()

func slab(role: String, at: Vector3, size: Vector3, angle := Vector3.ZERO) -> void:
	_piece(role,unit,Transform3D(Basis.from_euler(angle).scaled_local(size),at))

func bar(role: String, a: Vector3, b: Vector3, r: float) -> void:
	var v := b-a
	_piece(role,tube,Transform3D(Basis(Quaternion(Vector3.UP,v.normalized())).scaled_local(Vector3(r,v.length(),r)),(a+b)*0.5))

func soft(role: String, at: Vector3, size: Vector3, angle := Vector3.ZERO) -> void:
	_piece(role,oval,Transform3D(Basis.from_euler(angle).scaled_local(size),at))

func _counter() -> void:
	_at("NightWindow")
	# Recess, threshold and bent louvres have counterparts on the other side.
	for s in [-1,1]:
		var x: float = 13+s*1.175
		for z in [4.29,5.71]:
			slab("iron", Vector3(x,2.02,z),Vector3(0.12,0.74,0.088))
		for y in [1.61,2.43]:
			slab("iron",Vector3(x,y,5),Vector3(0.12,0.08,1.508))
		for z in [4.29,5.71]:
			for y in [1.61,2.43]:
				bar("dark",Vector3(x,y,z),Vector3(x+s*0.077,y,z),0.022)
	for z in [2.42,4.39,5.61,7.62]:
		slab("iron",Vector3(11.04,2.17,z),Vector3(0.20,2.25,0.09))
	for y in [1.1,3.21]:
		slab("iron",Vector3(11.07,y,5),Vector3(0.24,0.12,5.26))
	for i in 2:
		for j in 17:
			var z := (2.43 if i==0 else 5.716)+j*0.111
			slab("glass",Vector3(11.074,2.15,z),Vector3(0.024,2,0.035))
	slab("dark",Vector3(10.908,3.53,5),Vector3(0.078,0.56,2.24))
	for z in [2.83,7.17]:
		slab("dark",Vector3(10.261,0.53,z),Vector3(0.09,0.86,0.52))
		for i in 6:
			slab("iron",Vector3(10.19,0.39+i*0.061,z),Vector3(0.078,0.029,0.4))
	slab("pale",Vector3(10.255,1.035,5),Vector3(0.12,0.045,4.9))
	_desk()
	_heater()
	_repairs()
	_waiting_room()
	# Tool chest and open-ended spanner on Galya's side.
	for i in 3:
		slab("iron",Vector3(9.641,0.19+i*0.213,7.16),Vector3(0.04,0.16,0.68))
		slab("pale",Vector3(9.61,0.2+i*0.213,7.16),Vector3(0.03,0.025,0.21))
	bar("pale",Vector3(9.86,0.759,7.01),Vector3(9.86,0.759,7.26),0.015)
	for s in [-1,1]:
		bar("pale",Vector3(9.86,0.759,7.25),Vector3(9.86+s*0.032,0.759,7.3),0.014)


func _desk() -> void:
	# Return wall, transom and the actual opening.
	for z in [2.28,7.66]:
		slab("iron",Vector3(10.24,2.13,z),Vector3(0.13,4.26,0.208))
		for y in [0.24,1.05,3.18,4.16]:
			slab("dark",Vector3(10.205,y,z),Vector3(0.165,0.066,0.25))
	for z in [2.38,4.39,5.63,7.555]:
		slab("brass",Vector3(10.933,2.13,z),Vector3(0.021,1.95,0.019))
	for y in [1.32,2.89]:
		for z in [3.39,6.6]:
			slab("iron",Vector3(11.016,y,z),Vector3(0.084,0.034,1.935))
	for z in [3.43,6.54]:
		slab("felt",Vector3(11.86,2.08,z),Vector3(0.04,1.95,1.71))
		for i in 5:
			slab("oak",Vector3(11.71,1.22+i*0.37,z),Vector3(0.4,0.039,1.66))
			for j in 4:
				slab("paper" if (i+j)%3 else "linen", Vector3(11.65,1.36+i*0.37,z-0.58+j*0.39),
					Vector3(0.24,0.234,0.32))
	for y in [2.13,2.97]:
		slab("dark",Vector3(11.018,y,5),Vector3(0.1,0.064,1.27))
	for i in 9:
		slab("dark",Vector3(11.038,2.353+i*0.049,5),Vector3(0.04,0.021,0.83))
	slab("oak",Vector3(11.098,1.402,5.02),Vector3(0.31,0.046,1.22))
	# Recessed grille below the parcel. The crushed blade has two halves.
	slab("dark",Vector3(10.275,0.34,5),Vector3(0.083,0.455,1.29))
	for y in [0.126,0.554]:
		slab("iron",Vector3(10.208,y,5),Vector3(0.082,0.052,1.31))
	for z in [4.38,5.62]:
		slab("iron",Vector3(10.207,0.34,z),Vector3(0.078,0.455,0.053))
		for y in [0.13,0.55]:
			bar("brass",Vector3(10.15,y,z),Vector3(10.21,y,z),0.015)
	for i in 7:
		var y := 0.192+i*0.05
		if i==4:
			for side in [-1,1]:
				slab("pale",Vector3(10.215,y-0.022,5+side*0.299),Vector3(0.064,0.019,0.61),
					Vector3(-0.078*side,0.036*side,0.22))
		else:
			slab("pale",Vector3(10.202,y,5),Vector3(0.063,0.017,1.22),Vector3(0,0,0.26))
	for z in [3.28,4.17,5.86,6.78]:
		slab("dark",Vector3(10.276,0.51,z),Vector3(0.066,0.91,0.053))
	for z in [3.75,6.31]:
		slab("enamel",Vector3(10.281,0.52,z),Vector3(0.055,0.81,0.79))
		slab("dark",Vector3(10.244,0.78,z),Vector3(0.038,0.076,0.33))
		slab("brass",Vector3(10.214,0.78,z),Vector3(0.046,0.014,0.27))
	# Articulated desk lamp and its lead.
	bar("enamel",Vector3(10.71,1.05,3.72),Vector3(10.71,1.092,3.72),0.174)
	bar("brass",Vector3(10.71,1.092,3.72),Vector3(10.71,1.141,3.72),0.073)
	for edge in [-0.027,0.027]:
		var elbow := Vector3(10.71+edge,1.634,3.584)
		bar("enamel",Vector3(10.71+edge,1.12,3.72),elbow,0.017)
		bar("enamel",elbow,Vector3(10.7+edge,1.934,4),0.017)
	for joint in [Vector3(10.71,1.634,3.584),Vector3(10.69,1.923,3.99)]:
		bar("brass",joint-Vector3(0.059,0,0),joint+Vector3(0.059,0,0),0.045)
	bar("enamel",Vector3(10.692,1.962,3.977),Vector3(10.68,1.87,4.0),0.06)
	bar("rubber",Vector3(10.71,1.063,3.59),Vector3(10.93,1.064,3.31),0.009)
	bar("rubber",Vector3(10.93,1.064,3.31),Vector3(11.08,1.062,3.33),0.009)
	# Receipt book, a few loose waybills and a stamp.
	for i in 4:
		slab("ticket" if i%2 else "linen",Vector3(10.66,1.055+i*0.007,4.334+i*0.008),
			Vector3(0.27,0.006,0.34),Vector3(0,0.038*i,0))
	for i in 5:
		slab("ink",Vector3(10.576+0.03*i,1.081,4.36),Vector3(0.006,0.002,0.204))
	bar("brass",Vector3(10.59,1.095,4.225),Vector3(10.747,1.095,4.316),0.008)
	slab("oak",Vector3(10.81,1.071,4.655),Vector3(0.09,0.04,0.125))
	bar("wet",Vector3(10.81,1.08,4.655),Vector3(10.81,1.175,4.655),0.021)
	soft("oak",Vector3(10.81,1.173,4.655),Vector3(0.078,0.047,0.078))
	for i in 3:
		slab("felt",Vector3(10.68,1.083+i*0.064,6.69),Vector3(0.458,0.062,0.39),Vector3(0,0.05*i,0))
		slab("linen",Vector3(10.665,1.083+i*0.064,6.69),Vector3(0.44,0.041,0.4),Vector3(0,0.05*i,0))

func _heater() -> void:
	for y in [0.16,0.77]:
		bar("oxide",Vector3(0.21,y,0.24),Vector3(4.75,y,0.24),0.065)
		for x in [0.6,2.12,3.48,4.5]:
			bar("iron",Vector3(x-0.062,y,0.24),Vector3(x+0.062,y,0.24),0.083)
		bar("iron",Vector3(7.23,y,0.27),Vector3(7.63,y,0.27),0.055)
	bar("iron",Vector3(7.58,0.11,0.27),Vector3(7.58,4.65,0.27),0.063)
	bar("brass",Vector3(7.52,0.78,0.27),Vector3(7.52,0.78,0.48),0.035)
	bar("oxide",Vector3(7.52,0.78,0.464),Vector3(7.52,0.78,0.495),0.108)
	for x in [4.92,7.11]:
		slab("dark",Vector3(x,0.06,0.37),Vector3(0.095,0.12,0.23))
	# Soaked wool over the front edge, thumbs turned in.
	for s in [-1,1]:
		var x: float = 6.0+s*0.146
		var twist: float = s*0.145
		soft("wool",Vector3(x,0.894,0.49),Vector3(0.192,0.109,0.336),Vector3(0,twist,0))
		soft("wet",Vector3(x+twist*0.18,0.838,0.655),Vector3(0.163,0.115,0.21),Vector3(0.71,twist,0))
		soft("wool",Vector3(x-s*0.075,0.913,0.556),Vector3(0.084,0.081,0.177),Vector3(0,-s*0.62,0))
		for j in 5:
			bar("wool" if j!=2 else "linen",Vector3(x-twist*0.15,0.90,0.277+j*0.016),
				Vector3(x-twist*0.15,0.90,0.291+j*0.016),0.073)
	slab("linen",Vector3(6,0.007,0.968),Vector3(0.896,0.011,0.596),Vector3(0,0.04,0))
	for i in 3:
		for j in 16:
			var width := 0.155 if j%5==4 else 0.228
			slab("ink",Vector3(5.714+i*0.284,0.014,0.798+j*0.027),Vector3(width,0.002,0.006))
	slab("ink",Vector3(6,0.014,0.733),Vector3(0.703,0.002,0.029))
	for s in [-1,1]:
		soft("wet",Vector3(6.0+s*0.154,0.016,0.899+s*0.033),Vector3(0.182,0.008,0.263),Vector3(0,0.2*s,0))
		soft("wet",Vector3(6.0+s*0.234,0.017,0.932+s*0.033),Vector3(0.113,0.007,0.121))
		for j in 3:
			soft("wet",Vector3(6+s*0.133+sin(j*3.4)*0.05,0.017,1.05+0.061*j),Vector3(0.031,0.007,0.032))

func _repairs() -> void:
	for z in [7.77,8.85]:
		bar("iron",Vector3(9.601,0.42,z),Vector3(9.819,1.321,z),0.029)
		slab("iron",Vector3(9.307,0.289,z),Vector3(0.879,0.12,0.1))
	bar("rubber",Vector3(9.819,1.321,7.743),Vector3(9.819,1.321,8.878),0.039)
	for z in [7.62,8.98]:
		slab("oxide",Vector3(9.317,0.651,z),Vector3(0.828,0.842,0.067))
	for y in [0.304,0.739,1.014]:
		slab("dark",Vector3(8.903,y,8.3),Vector3(0.071,0.051,1.437))
	for i in 3:
		var z := 7.89+i*0.41
		slab("felt",Vector3(9.3,1.302,z),Vector3(0.668,0.016,0.046))
		slab("felt",Vector3(8.967,1.161,z),Vector3(0.018,0.282,0.046))
		slab("ticket",Vector3(8.968,1.18,z-0.108),Vector3(0.013,0.106,0.141))
	for i in 7:
		var x := 10.221+i*0.19
		slab("iron",Vector3(x,0.921,11.93),Vector3(0.124,1.84,0.14))
	# Cabling behind the cart. Keep the centre of the floor clear.
	for i in 3:
		var z := 9.02+0.403*i
		bar("iron",Vector3(11.717,0,z),Vector3(11.717,4.65,z),0.146)
		for y in [0.4,2.4,4.16]:
			bar("dark",Vector3(11.717,y,z),Vector3(11.717,y+0.123,z),0.193)
			slab("dark",Vector3(11.891,y+0.057,z),Vector3(0.2,0.093,0.256))
	slab("iron",Vector3(11.862,2.91,8.26),Vector3(0.306,0.812,0.93))
	slab("dark",Vector3(11.684,2.91,8.26),Vector3(0.07,0.713,0.81))
	for i in 8:
		slab("pale",Vector3(11.64,2.62+0.083*i,8.26),Vector3(0.08,0.039,0.75),Vector3(0.069 if i==3 else 0,0,0.29))

func _waiting_room() -> void:
	# Lamps, suspension and power feeds.
	for z in [4.46,5.54]:
		bar("iron",Vector3(8.7,3.94,z),Vector3(8.7,4.65,z),0.018)
	slab("enamel",Vector3(8.7,3.963,5),Vector3(0.35,0.133,1.59))
	for z in [4.28,5.72]:
		slab("iron",Vector3(8.7,3.86,z),Vector3(0.237,0.103,0.079))
	slab("iron",Vector3(5.81,2.524,0.17),Vector3(1.472,0.294,0.362))
	slab("lamp",Vector3(5.81,2.367,0.207),Vector3(1.328,0.047,0.181))
	bar("iron",Vector3(5.81,2.63,0.063),Vector3(5.81,4.65,0.063),0.036)
	for x in [4.74,7.1]:
		slab("wall",Vector3(x,2.28,0.078),Vector3(0.264,4.56,0.158))
	slab("iron",Vector3(9,3.14,11.819),Vector3(1.36,0.264,0.363))
	slab("cold",Vector3(9,3.12,11.625),Vector3(1.27,0.135,0.043))
	for z in [1.32,10.48]:
		slab("wall",Vector3(9.71,4.48,z),Vector3(4.57,0.346,0.394))
		for y in [4.084,3.825]:
			bar("iron",Vector3(7.91,y,z),Vector3(11.98,y,z),0.105)
		for x in [7.95,10.11]:
			slab("dark",Vector3(x,4.04,z),Vector3(0.087,0.627,0.313))
	for x in [3.064,6.936]:
		slab("iron",Vector3(x,1.642,11.885),Vector3(0.14,3.284,0.285))
		slab("dark",Vector3(x,0.58,11.827),Vector3(0.157,1.16,0.258))
	slab("iron",Vector3(5,3.243,11.796),Vector3(4.01,0.182,0.314))
	slab("cold",Vector3(5,3.134,11.696),Vector3(1.142,0.044,0.134))
	for x in [0.77,1.92,3.27]:
		for z in [0.27,0.605]:
			slab("iron",Vector3(x,0.19,z),Vector3(0.069,0.38,0.068))
	slab("oak",Vector3(2.04,0.773,0.136),Vector3(2.9,0.23,0.08))
	for x in [0.78,3.27]:
		slab("iron",Vector3(x,0.62,0.101),Vector3(0.056,0.583,0.065))
	for s in [-1,1]:
		var x: float = 2.77+s*0.124
		soft("wet",Vector3(x,0.087,0.466),Vector3(0.189,0.17,0.354),Vector3(0,s*0.143,0))
		bar("rubber",Vector3(x,0.082,0.394),Vector3(x,0.306,0.394),0.087)
		bar("felt",Vector3(x,0.295,0.394),Vector3(x,0.32,0.394),0.096)
		bar("ink",Vector3(x,0.32,0.394),Vector3(x,0.323,0.394),0.07)
	# Sorting files next to the window. Closed lockers behind the player.
	for j in 3:
		var z := 0.354+j*0.651
		for i in 7:
			var y := 0.277+i*0.362
			slab("enamel",Vector3(11.217,y,z),Vector3(0.059,0.337,0.622))
			slab("brass",Vector3(11.169,y,z),Vector3(0.05,0.108,0.215))
			slab("ticket",Vector3(11.141,y,z),Vector3(0.008,0.072,0.174))
			slab("dark",Vector3(11.126,y-0.071,z),Vector3(0.062,0.023,0.239))
	for j in 7:
		var z := 6.688+0.611*j
		slab("iron",Vector3(-15.704,1.266,z),Vector3(0.073,2.254,0.587))
		slab("brass",Vector3(-15.637,1.187,z-0.198),Vector3(0.078,0.173,0.037))
		for i in 5:
			slab("dark",Vector3(-15.661,1.955+i*0.056,z),Vector3(0.021,0.027,0.342))
	# The communal stove backs onto the west riser.
	for z in [2.26,3.15,4.04]:
		slab("enamel",Vector3(-14.115,1.263,z),Vector3(0.069,2.404,0.864))
		slab("iron",Vector3(-14.059,1.674,z),Vector3(0.047,0.652,0.568))
		slab("dark",Vector3(-14.022,1.674,z),Vector3(0.051,0.561,0.495))
		slab("brass",Vector3(-14.028,1.148,z-0.26),Vector3(0.13,0.214,0.038))
	slab("iron",Vector3(-15.06,3.57,3.06),Vector3(0.946,2.16,1.07))
	for y in [2.59,3.552,4.364]:
		slab("dark",Vector3(-15.06,y,3.06),Vector3(1.018,0.094,1.147))

func _homes() -> void:
	_at("Residential")
	for j in 3:
		var z: float = [15.5,19.5,22.5][j]
		for side in [-1,1]:
			slab("dark",Vector3(3.09,1.26,z+side*0.56),Vector3(0.16,2.52,0.072))
		slab("iron",Vector3(3.1,2.66,z),Vector3(0.21,0.16,1.3))
		slab("cloth",Vector3(3.51,0.012,z),Vector3(0.69,0.021,0.91))
		slab("iron",Vector3(3.86,0.038,z+0.32),Vector3(0.08,0.065,0.26),Vector3(0,0.15,0))
		q.sign_at("2%d" % (j+5),Vector3(3.137,1.67,z),PI/2,0.0027)
		q.lamp(Vector3(3.55,2.35,z),Color("ffdfad"),0.72,3.2)
	for y in [0.32,0.69,2.68]:
		var r := 0.115 if y<0.5 else 0.063
		bar("iron",Vector3(6.8,y,12.3),Vector3(6.8,y,27.5),r)
		for i in 8:
			var z := 13.1+i*1.9
			bar("dark",Vector3(6.8,y,z),Vector3(6.8,y,z+0.095),r+0.033)
			slab("pale",Vector3(6.93,y,z),Vector3(0.14,0.37,0.041))
	for i in 4:
		var x := 3.5+i*0.48
		for s in [-1,1]:
			slab("paper",Vector3(x+s*0.13,3.22-i*0.025,16),Vector3(0.033,0.128,0.042))
	for i in 8:
		var x := 5.74-i*2.1
		slab("iron",Vector3(x,3.94,26),Vector3(0.19,0.35,4))
		bar("dark",Vector3(x,3.48,26),Vector3(x-0.11,3.48,26),0.29)
	for i in 5:
		slab("iron",Vector3(-8.05,1.58,29.7+i*2.42),Vector3(0.13,3.2,0.35))
	for x in [5.74,-8.96]:
		slab("cold",Vector3(x,3.422,26),Vector3(0.41,0.024,0.15))
		q.lamp(Vector3(x,3.18,26),Color("c5dadf"),0.94,6.96)
	slab("iron",Vector3(-10,3.23,39.64),Vector3(2.03,0.62,0.12))
	for x in [-10.79,-9.21]:
		bar("dark",Vector3(x,3.54,39.64),Vector3(x,4.22,39.64),0.031)
	q.sign_at("↓   6-Б",Vector3(-10,3.23,39.55),PI,0.006)
	_at("LiftShaft")
	for i in 6:
		var y := -4.0-i*6
		for s in [-1,1]:
			slab("iron",Vector3(-10+s*1.25,y,45.85),Vector3(0.20,3.91,0.14))
			slab("oxide",Vector3(-10,y+s*0.7,45.81),Vector3(2.61,0.14,0.08),Vector3(0,0,s*0.32))
		for j in 3:
			slab("pale",Vector3(-7.19,y+0.29*j,44.13),Vector3(0.09,0.083,0.71))
	_flush()
	parent = q.lift.get_node("Cabin")
	for s in [-1,1]:
		for j in 9:
			var z := -2.77+0.69*j
			slab("dark",Vector3(s*2.8,2.03,z),Vector3(0.075,1.68,0.045))
		slab("iron",Vector3(s*2.80,2.84,0),Vector3(0.19,0.15,5.94))
		bar("pale",Vector3(s*2.69,1.26,-2.92),Vector3(s*2.69,1.26,2.92),0.041)
	for i in 4:
		slab("iron",Vector3(0,2.98,-2.61+i*1.74),Vector3(5.88,0.12,0.23))
	slab("lamp",Vector3(-1.28,2.89,-0.87),Vector3(1.37,0.06,0.106))
	slab("cloth",Vector3(2.646,1.08,0.48),Vector3(0.051,0.52,0.22),Vector3(0.21,0,0))
	slab("cold",Vector3(-2.542,1.14,-0.4),Vector3(0.022,0.101,0.19))

func _archive() -> void:
	_at("SortingLine")
	for x in [-15.58,-13.94,15.92,17.56,19.2]:
		for row in 6:
			for col in 2:
				var p := Vector3(x+col*0.762-0.381,-41.68+row*0.45,63.26)
				slab("dark",p,Vector3(0.718,0.408,0.084))
				slab("pale",p+Vector3(0,0.031,0.068),Vector3(0.22,0.036,0.059))
				if (row+col)%3:
					slab("linen",p+Vector3(0,-0.072,0.047),Vector3(0.12,0.054,0.013))
	for row in 6:
		for col in 8:
			var p := Vector3(-13.11,-41.68+row*0.45,56.84+col*0.84)
			slab("enamel",p,Vector3(0.102,0.394,0.78))
			slab("pale",p+Vector3(0.072,0.04,0),Vector3(0.07,0.045,0.227))
	# Repeated guide rollers pick up the exact width of the six-metre load.
	for i in 30:
		var z := 58.26+i*0.433
		bar("iron",Vector3(3.85,-39.95,z),Vector3(6.27,-39.95,z),0.05)
	for x in [3.805,6.315]:
		slab("pale",Vector3(x,-39.91,64.628),Vector3(0.108,0.246,12.85))
		for z in [59.24,62.45,65.66,68.87,70.96]:
			slab("dark",Vector3(x,-39.91,z),Vector3(0.13,0.265,0.18))
	for z in [61.6,64.4]:
		slab("iron",Vector3(6.55,-39.16,z),Vector3(0.22,5.68,0.41))
		slab("cold",Vector3(6.425,-37.72,z),Vector3(0.058,1.94,0.13))
	for x in [0.03,3.29]:
		for z in [77.95,85.45]:
			for i in 10:
				slab("pale",Vector3(x,-43.9+2.03*i,z),Vector3(0.468,0.215,0.48))
	for x in [0.88,2.42]:
		slab("dark",Vector3(x,-34.02,85.76),Vector3(0.125,20,0.125))
	# This matches the files at the hatch, beside the forward feet.
	for row in 7:
		var at := Vector3(14.05,-43.22+row*0.36,77.27)
		slab("enamel",at,Vector3(0.84,0.329,0.96))
		slab("linen",at-Vector3(0,0,0.49),Vector3(0.176,0.08,0.026))
		slab("brass",at-Vector3(0,0.093,0.514),Vector3(0.201,0.024,0.086))
	for i in 6:
		slab("dark",Vector3(0.32+i*1.1,-40.73,68.36),Vector3(0.065,0.05,3.93))
	slab("iron",Vector3(22.06,-38.77,68.4),Vector3(0.12,0.62,2.03))
	for z in [67.61,69.19]:
		bar("dark",Vector3(22.06,-38.46,z),Vector3(22.06,-36.97,z),0.031)
	q.sign_at("6-Б   ↑",Vector3(21.97,-38.77,68.4),-PI/2,0.006)

func _service() -> void:
	_at("ReturnBranch")
	for i in 8:
		var x := 23.1+i*2.62
		slab("iron",Vector3(x,-39.55,66.12),Vector3(0.146,5.1,0.23))
		slab("dark",Vector3(x,-37.21,68.54),Vector3(0.21,0.38,5.1))
		bar("pale",Vector3(x,-40.85,70.95),Vector3(x+0.13,-40.85,70.95),0.161)
	for i in 3:
		var y := -40.44+i*0.37
		bar("iron",Vector3(22.5,y,66.32),Vector3(55.95,y,66.32),0.101)
	for x in [44.11,48.89]:
		slab("dark",Vector3(x,-39.76,71.44),Vector3(0.21,4.41,0.34))
	bar("pale",Vector3(44,-41.08,71.1),Vector3(49,-41.08,71.1),0.054)
	_at("Pump")
	for x in [98,99.9,101.8,103.7]:
		bar("dark",Vector3(x,-27.34,54.3),Vector3(x,-27.34,61.74),0.83)
		for z in [54.19,61.8]:
			bar("iron",Vector3(x,-27.34,z-0.11),Vector3(x,-27.34,z+0.11),0.92)
			for j in 12:
				var c := Vector3(x+cos(j*PI/6)*0.78,-27.34+sin(j*PI/6)*0.78,z)
				bar("pale",c-Vector3.BACK*0.145,c+Vector3.BACK*0.145,0.046)
	for x in [96.8,98.55,101.15]:
		for i in 6:
			var y := -27.45+i*1.83
			bar("iron",Vector3(x,y,55),Vector3(x,y+0.16,55),0.93 if x==96.8 else 0.22)
	for y in [-27.2,-24.1,-20.1]:
		slab("iron",Vector3(100,y,54.33),Vector3(3.35,0.082,0.132))
	for i in 3:
		slab("lamp",Vector3(96+i*3,-28.67,53.77),Vector3(1.31,0.098,0.17))
	q.lamp(Vector3(99,-27.2,52.9),Color("ffd29c"),1.47,9.0)
	q.lamp(Vector3(106,-22.7,55.2),Color("c5dadf"),1.16,5.8)
	for i in 9:
		var a := Vector3(101.9-i*3.74,-20.72+i*3.74*9.45/34,61.5)
		slab("dark",a,Vector3(0.31,1.7,5.75))
		for s in [-1,1]:
			var pos := a+Vector3(0,0,s*2.87)
			bar("iron",pos-Vector3(2.05,-0.57,0),pos+Vector3(2.05,-0.57,0),0.27)

# Chipped enamel edges mark takeoff. Paired running lights mark a landing
# or a push-off. All poses stay in the same basis as their solids.
func _run_marks() -> void:
	_at("ServiceLine")
	for z in [66.84,68.5,70.16]:
		slab("pale",Vector3(23.075,-41.205,z),Vector3(0.28,0.024,1.13))
		slab("pale",Vector3(27.74,-41.986,z),Vector3(0.25,0.022,1.13))
		slab("pale",Vector3(32.45,-41.537,z),Vector3(0.21,0.021,1.13))
		slab("dark",Vector3(32.252,-42.1,z),Vector3(0.078,0.82,1.37))
		for i in 4:
			slab("iron",Vector3(32.204,-42.43+i*0.112,z),Vector3(0.042,0.065,1.27))
	for z in [67.05,69.95]:
		slab("cold",Vector3(32.228,-41.64,z),Vector3(0.079,0.079,0.53))
		bar("iron",Vector3(36.75,-39.38,z),Vector3(36.75,-37,z),0.055)
	q.lamp(Vector3(31.15,-40.4,68.5),Color("c4dfe5"),0.82,5.1)
	_at("ExpansionJoint")
	# The path narrows to the strip next to the flat, uninterrupted wall.
	for i in 5:
		slab("pale",Vector3(51.3+i*1.71,-41.986,67.73-i*0.24),Vector3(1.33,0.019,0.084),Vector3(0,0.14,0))
	for x in [58.85,59.16]:
		slab("pale",Vector3(x,-41.986,66.78),Vector3(0.14,0.023,1.19))
	for x in [60,65.12,65.50]:
		slab("dark",Vector3(x,-40.21,66.026),Vector3(0.25,3.56,0.048))
		slab("cold",Vector3(x,-40.21,66.06),Vector3(0.066,2.68,0.023))
	for z in [69,72.64]:
		slab("iron",Vector3(69.42,-41.08,z),Vector3(0.15,0.45,0.73))
		slab("cold",Vector3(69.324,-41.02,z),Vector3(0.042,0.105,0.58))
		slab("pale",Vector3(69.76,-40.785,z),Vector3(0.36,0.023,0.74))
		bar("dark",Vector3(69.87,-41.72,z),Vector3(75.42,-41.72,z),0.14)
	q.lamp(Vector3(65.2,-39.2,66.53),Color("b4dce7"),1.31,6.8)
	for z in [83.18,84.82]:
		slab("iron",Vector3(75.544,-32.1,z),Vector3(0.081,0.27,0.94))
		slab("cold",Vector3(75.601,-32.056,z),Vector3(0.036,0.056,0.82))
	slab("pale",Vector3(75.509,-31.794,84),Vector3(0.016,0.086,2.94))
	q.lamp(Vector3(76.69,-32.16,84),Color("d0e6e5"),0.95,4.2)
	_at("TrussBelts")
	# Return jump in the pump hall. The landing overhang is visible on entry.
	for z in [59.54,63.46]:
		slab("iron",Vector3(114.946,-21.25,z),Vector3(0.085,5.36,0.21))
		slab("cold",Vector3(114.874,-21.25,z),Vector3(0.051,3.86,0.061))
		slab("pale",Vector3(110.12,-19.92,z),Vector3(0.027,0.094,1.34))
		slab("cold",Vector3(110.12,-20.13,z),Vector3(0.029,0.083,0.89))
		slab("dark",Vector3(106.38,-20.46,z),Vector3(7.15,0.31,0.33))
	for z in [60.12,61.5,62.88]:
		slab("pale",Vector3(112.15,-23.985,z),Vector3(0.29,0.024,0.94))
		slab("pale",Vector3(64.42,-10.385,z),Vector3(0.21,0.024,0.94))
	q.lamp(Vector3(113.45,-20.7,61.5),Color("bfdee5"),1.38,7.4)
	q.lamp(Vector3(64.39,-8.18,61.5),Color("c2d9df"),0.85,6.0)

func _skyline() -> void:
	_at("SuspendedStreet")
	for layer in 2:
		var y := -18.0+26*layer
		for j in 13:
			var x := -11.0+10*j
			if (j+layer)%4==1:
				slab("wall",Vector3(x,y+3.85,120.2),Vector3(2.66,13.5,6.4))
				for k in 3:
					slab("dark",Vector3(x-0.83+k*0.83,y+2.15,116.9),Vector3(0.26,9.8,0.51))
			else:
				slab("iron",Vector3(x,y+1.22,118.5),Vector3(9.99,0.39,1.88))
				slab("pale",Vector3(x,y+2.46,117.73),Vector3(9.98,0.082,0.082))
				for k in 4:
					slab("dark",Vector3(x-4.76+k*2.5,y+1.94,117.73),Vector3(0.092,1.11,0.089))
				if (j+layer)%3==0:
					slab("dark",Vector3(x+2,y+2.58,118.93),Vector3(1.29,2.35,0.25))
					slab("lamp",Vector3(x+2,y+3.94,118.62),Vector3(1.02,0.18,0.42))
			for k in 2:
				var xx := x-1.1+2.2*k
				bar("dark",Vector3(xx,y-3,120),Vector3(xx+0.32,y-3,120),1.72)
	for j in 15:
		var x := 7.8+j*6.03
		slab("dark",Vector3(x,-38.52,112.84),Vector3(0.58,2.93,0.51))
		slab("iron",Vector3(x,-39.63,115.36),Vector3(0.59,0.59,6.14))
		if j%3==1:
			slab("cold",Vector3(x,-37.52,112.56),Vector3(0.31,0.13,0.08))
	for z in [113.6,115.4]:
		bar("dark",Vector3(5,-37.04,z),Vector3(96,-37.04,z),0.098)
		bar("iron",Vector3(5,-40.54,z),Vector3(96,-40.54,z),0.65)

func _walkback() -> void:
	_at("ReturnDuct")
	for i in 14:
		var z := 13.9+3.24*i
		if z>24 and z<47: continue
		slab("dark",Vector3(26.5,3.39,z),Vector3(5,0.2,0.14))
		slab("dark",Vector3(28.91,1.69,z),Vector3(0.16,3.35,0.16))
		slab("iron",Vector3(24.084,1.03,z),Vector3(0.16,2.03,0.17))
		if i%3==1:
			slab("pale",Vector3(28.885,1.5,z-1.13),Vector3(0.14,2.42,1.61))
			for k in 8:
				slab("dark",Vector3(28.79,1.25+0.071*k,z-1.13),Vector3(0.08,0.032,1.2))
	for x in [24.28,28.67]:
		for z in [18.0,52.0]:
			bar("dark",Vector3(x,0.24,z-5.98),Vector3(x,0.24,z+5.98),0.135)
			slab("iron",Vector3(x,0.014,z),Vector3(0.52,0.022,11.95))
	_at("Receiver")
	for z in [3.72,6.28]:
		slab("iron",Vector3(14.29,2.28,z),Vector3(0.52,4.56,0.34))
		bar("dark",Vector3(14.6,0.1,z),Vector3(14.6,4.56,z),0.106)
	for i in 6:
		var y := 0.13+i*0.123
		slab("dark",Vector3(15.177,y,5),Vector3(0.028,0.044,1.46))
	for z in [4.24,5.76]:
		slab("pale",Vector3(14.62,0.915,z),Vector3(1.03,0.064,0.064))
	slab("dark",Vector3(14.78,1.42,5),Vector3(0.16,0.069,1.54))
	slab("cold",Vector3(14.78,1.378,5),Vector3(0.094,0.02,0.92))
	for x in [16.7,21.35,26.06]:
		slab("iron",Vector3(x,4.37,6),Vector3(0.37,0.41,11.99))
	for z in [2.8,7.2]:
		slab("iron",Vector3(28.89,1.92,z),Vector3(0.26,3.84,0.32))
	slab("iron",Vector3(28.94,3.56,5),Vector3(0.29,0.31,4.08))
	q.lamp(Vector3(14.99,1.68,5),Color("c7dce1"),0.47,1.8)
