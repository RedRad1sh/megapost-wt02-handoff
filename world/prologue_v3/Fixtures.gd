extends RefCounted
## Small static parts use one draw group per material, shape and room.
## No new collision surfaces over the run, jump or grab lines.
var q: Node3D
var batches := {}
var parent: Node3D
var unit := BoxMesh.new()
var tube := CylinderMesh.new()

func install(quarter: Node3D) -> void:
	q = quarter
	unit.size = Vector3.ONE
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	tube.height = 1.0
	tube.radial_segments = 16
	tube.rings = 0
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
	var key := role + ("_round" if shape==tube else "_flat")
	if not batches.has(key):
		batches[key] = {"shape":shape, "material":q.finish(role), "poses":[]}
	batches[key].poses.append(pose)

func _flush() -> void:
	for key in batches:
		var b: Dictionary = batches[key]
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

func _counter() -> void:
	_at("NightWindow")
	# Recess, threshold and bent louvres have counterparts on the other side.
	for s in [-1,1]:
		var x: float = 13+s*1.175
		for z in [4.29,5.71]:
			slab("iron", Vector3(x,2.02,z),Vector3(0.12,0.87,0.088))
		for y in [1.61,2.43]:
			slab("iron",Vector3(x,y,5),Vector3(0.12,0.08,1.41))
		for z in [4.29,5.71]:
			for y in [1.61,2.43]:
				bar("dark",Vector3(x,y,z),Vector3(x+s*0.077,y,z),0.022)
	for z in [2.42,4.39,5.61,7.62]:
		slab("iron",Vector3(11.04,2.17,z),Vector3(0.20,2.25,0.09))
	for y in [1.1,3.21]:
		slab("iron",Vector3(11.07,y,5),Vector3(0.24,0.12,5.26))
	slab("wall",Vector3(11.59,3.9,5),Vector3(0.81,1.48,5.28))
	slab("dark",Vector3(10.908,3.53,5),Vector3(0.078,0.56,2.24))
	var number: Label3D = q.get_node("Window12C").find_children("*","Label3D",false,false)[0]
	number.position = Vector3(10.85,3.53,5)
	number.pixel_size = 0.0056
	for z in [2.83,7.17]:
		slab("dark",Vector3(10.261,0.53,z),Vector3(0.09,0.86,0.52))
		for i in 6:
			slab("iron",Vector3(10.19,0.39+i*0.061,z),Vector3(0.078,0.029,0.4))
	slab("pale",Vector3(10.255,1.035,5),Vector3(0.12,0.045,4.9))
	# Wet paper and a pair of dark stains under the radiator.
	slab("paper",Vector3(5.96,0.007,0.94),Vector3(0.79,0.011,0.52),Vector3(0,0.1,0))
	for i in 2:
		bar("cloth",Vector3(5.81+i*0.24,0.015,0.96),Vector3(5.81+i*0.24,0.017,0.96),0.079+0.013*i)
	for i in 8:
		slab("cloth",Vector3(6.22,0.016,0.82+i*0.036),Vector3(0.135,0.004,0.01))
	for y in [0.16,0.77]:
		bar("oxide",Vector3(0.3,y,0.24),Vector3(4.75,y,0.24),0.065)
	# Tool chest and open-ended spanner on Galya's side.
	slab("dark",Vector3(9.92,0.38,7.16),Vector3(0.52,0.72,0.75))
	for i in 3:
		slab("iron",Vector3(9.641,0.19+i*0.213,7.16),Vector3(0.04,0.16,0.68))
		slab("pale",Vector3(9.61,0.2+i*0.213,7.16),Vector3(0.03,0.025,0.21))
	bar("pale",Vector3(9.86,0.759,7.01),Vector3(9.86,0.759,7.26),0.015)
	for s in [-1,1]:
		bar("pale",Vector3(9.86,0.759,7.25),Vector3(9.86+s*0.032,0.759,7.3),0.014)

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
	for i in 7:
		var x := -14.4+i*5.73
		slab("iron",Vector3(x,-34.83,64),Vector3(0.33,0.67,22))
		for z in [54.16,73.8]:
			slab("dark",Vector3(x,-35.27,z),Vector3(0.24,0.44,1.58))
			slab("cold",Vector3(x,-35.52,z),Vector3(0.16,0.07,1.28))
	for i in 7:
		var base: Vector3 = q.get_node("Sorting/FileBank%d" % i).position
		for j in 6:
			for s in [-1,1]:
				var at := base+Vector3(-0.874,j*0.46-1.18,s*0.77)
				slab("iron",at,Vector3(0.047,0.382,0.69))
				slab("pale",at+Vector3(-0.032,0.026,0),Vector3(0.042,0.036,0.26))
				if (j+i+s)%3:
					slab("paper",at+Vector3(-0.028,-0.068,0),Vector3(0.014,0.068,0.14))
	# The return flight runs on idlers, carried by the two long stringers.
	for i in 27:
		var z := 62.24+i*0.472
		bar("iron",Vector3(2.19,-39.831,z),Vector3(3.91,-39.831,z),0.065)
	for x in [2.13,3.97]:
		slab("iron",Vector3(x,-39.88,68.4),Vector3(0.11,0.33,13.26))
		for z in [62.6,67.6,73.8]:
			bar("dark",Vector3(x,-39.87,z),Vector3(x,-34.43,z),0.036)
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
	for x in [60.5,63.8,67.1,70.4,73.7]:
		slab("wall",Vector3(x,-44.96,65.56),Vector3(0.44,4.4,0.79))
		bar("iron",Vector3(x,-43.48,65.34),Vector3(x+0.47,-45.94,65.83),0.15)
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
		slab("dark",Vector3(26.5,3.39,z),Vector3(5,0.2,0.14))
		slab("dark",Vector3(28.91,1.69,z),Vector3(0.16,3.35,0.16))
		slab("iron",Vector3(24.084,1.03,z),Vector3(0.16,2.03,0.17))
		if i%3==1:
			slab("pale",Vector3(28.885,1.5,z-1.13),Vector3(0.14,2.42,1.61))
			for k in 8:
				slab("dark",Vector3(28.79,1.25+0.071*k,z-1.13),Vector3(0.08,0.032,1.2))
	for x in [24.28,28.67]:
		bar("dark",Vector3(x,0.24,12),Vector3(x,0.24,57.95),0.135)
		slab("iron",Vector3(x,0.014,35.05),Vector3(0.52,0.022,45.9))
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
