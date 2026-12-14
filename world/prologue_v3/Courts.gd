extends "res://world/prologue_v3/Fixtures.gd"
## Shared precast kit. All walking surfaces and parapets are local to the
## reserved quarter. Fine reveals, steps and glazing use room-local batches.
func build(room: Node3D) -> void:
	q = room
	unit.size = Vector3.ONE
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	tube.height = 1.0
	tube.radial_segments = 12
	tube.rings = 0
	q.section("TransferCourt")
	_at("TransferCourt")
	_transfer()
	_flush()

func _mass(at: Vector3,size: Vector3,role := "ashlar",id := "Pier") -> Node3D:
	return q.box(id,at,size,role)

func _span(a: Vector3,b: Vector3,width: float,depth: float,role := "ashlar",name := "Span") -> void:
	# a,b are the centres of the two end faces. Local X always follows the
	# flight. Skew plans are useful at the joints between two gallery runs.
	var x := a.direction_to(b)
	var z := x.cross(Vector3.UP).normalized()
	var y := z.cross(x)
	q.box(name,(a+b)*0.5,Vector3(a.distance_to(b),depth,width),role,true,Basis(x,y,z).get_euler())

func _walk(a: Vector3,b: Vector3,width: float,both := true,depth := 0.84) -> void:
	var side := a.direction_to(b).cross(Vector3.UP).normalized()
	_span(a-Vector3.UP*depth*0.5,b-Vector3.UP*depth*0.5,width,depth,"wall","Gallery")
	for signum in [-1,1]:
		if not both and signum<0:
			continue
		var lip: Vector3 = side*signum*(width*0.5-0.155)
		_span(a+lip+Vector3.UP*0.53,b+lip+Vector3.UP*0.53,0.31,1.06,"ashlar","Parapet")
		_span(a+lip+Vector3.UP*1.092,b+lip+Vector3.UP*1.092,0.385,0.064,"paving","Cap")
		_span(a+lip-Vector3.UP*0.16,b+lip-Vector3.UP*0.16,0.39,0.15,"reveal","Rebate")

func _flight(a: Vector3,b: Vector3,width: float) -> void:
	# A solid smooth incline backs the steps. No per-riser collision contacts.
	var count := ceili((b.y-a.y)/0.174)
	var step := (b-a)/count
	var dir := Vector3(step.x,0,step.z)
	var edge := dir.normalized().cross(Vector3.UP)
	_span(a-Vector3.UP*0.34,b-Vector3.UP*0.34,width,0.6,"wall","StairWaist")
	var rot := Vector3(0,-atan2(dir.z,dir.x),0)
	for i in count:
		var mid := a+step*(i+0.5)
		slab("paving",mid-Vector3.UP*0.043,Vector3(dir.length(),step.y+0.092,width-0.39),rot)
		slab("ashlar",mid-dir*0.47+Vector3.UP*(step.y*0.5-0.003),Vector3(0.055,0.019,width-0.416),rot)
	for s in [-1,1]:
		var offset: Vector3 = edge*s*(width*0.5-0.106)+Vector3.UP*0.195
		_span(a+offset,b+offset,0.26,1.514,"ashlar","Stringer")
		_span(a+offset+Vector3.UP*0.856,b+offset+Vector3.UP*0.856,0.32,0.076,"paving","Rail")

func _shaft(at: Vector3,ceiling: float,w: float,d: float) -> void:
	var height := ceiling-at.y
	_mass(at+Vector3.UP*height*0.5,Vector3(w,height,d),"wall")
	for z in [-1,1]:
		var face := at+Vector3(0,height*0.5,d*z*0.5)
		slab("reveal",face,Vector3(w*0.39,height-0.18,0.045))
		for s in [-1,1]:
			slab("ashlar",face+Vector3(w*0.337*s,0,0),Vector3(w*0.31,height-0.12,0.137))
	for i in range(1,int(height/4.0)):
		slab("reveal",at+Vector3.UP*i*4.0,Vector3(w+0.025,0.037,d+0.027))

func _lantern(at: Vector3,size: Vector2,depth: float) -> void:
	# Opaque diffusers in a deep light well keep the exterior hidden until
	# the slit, even when the skyline is unloaded.
	slab("vault",at,Vector3(size.x,0.13,size.y))
	for s in [-1,1]:
		_mass(at+Vector3(s*(size.x*0.5+0.31),-1.11,0),Vector3(0.62,2.4,size.y+0.95),"ashlar","Reveal")
		_mass(at+Vector3(0,-1.11,s*(size.y*0.5+0.235)),Vector3(size.x,2.4,0.47),"ashlar","Reveal")
	for i in 4:
		slab("paving",at+Vector3((i-1.5)*size.x*0.2,-0.41,0),Vector3(0.143,0.71,size.y))
	var wash := SpotLight3D.new()
	wash.name = "TopLight"
	wash.position = at-Vector3.UP*1.1
	wash.rotation.x = -PI/2
	wash.light_color = Color("e6f4ff")
	wash.light_energy = 5.2
	wash.spot_range = depth*1.52
	wash.spot_attenuation = 0.32
	wash.spot_angle = 47.0
	wash.spot_angle_attenuation = 0.78
	wash.shadow_enabled = true
	wash.shadow_normal_bias = 1.4
	wash.distance_fade_enabled = true
	wash.distance_fade_begin = depth+23.0
	wash.distance_fade_length = 9.0
	parent.add_child(wash)

func _bays(start: Vector3,count: int,pitch: float,side: int) -> void:
	# Recessed entries, a few occupied rooms and a shared service riser.
	# Side +1 faces increasing Z, side -1 decreasing Z.
	for i in count:
		var at := start+Vector3.RIGHT*i*pitch
		var on: bool = (hash(Vector2i(i+roundi(at.y),roundi(at.x))) & 7)<2
		slab("reveal",at+Vector3(0,1.49,0),Vector3(pitch-0.035,2.98,0.15))
		slab("ashlar",at+Vector3(-pitch*0.5+0.12,1.56,side*0.131),Vector3(0.24,3.12,0.42))
		slab("wall",at+Vector3(0,2.934,side*0.188),Vector3(pitch-0.241,0.38,0.44))
		slab("dark",at+Vector3(-0.74,1.12,side*0.116),Vector3(1.09,2.24,0.129))
		slab("iron",at+Vector3(-0.74,1.083,side*0.19),Vector3(0.93,2.13,0.047))
		var panel := at+Vector3(0.64,1.608,side*0.083)
		slab("lamp" if on else "dark",panel,Vector3(1.41,1.38,0.065))
		for k in 4:
			slab("iron",panel+Vector3(k*0.47-0.705,0,side*0.067),Vector3(0.046,1.39,0.087))
		slab("paving",panel+Vector3(0,-0.72,side*0.16),Vector3(1.54,0.099,0.341))
		slab("iron",panel+Vector3(0,0.219,side*0.07),Vector3(1.41,0.05,0.09))
		if on:
			slab("felt",panel+Vector3(0,0.51,side*0.045),Vector3(1.4,0.34,0.019))
		if i%3==0:
			bar("iron",at+Vector3(-1.403,0,side*0.32),at+Vector3(-1.403,3.41,side*0.32),0.073)

func _transfer() -> void:
	# The clear span is crossed high above the machine. Keep the centre
	# unobstructed at the loader's 6.23 m head height and the hoist stroke.
	_lantern(Vector3(-3,-6.36,66.1),Vector2(12.4,13.8),36)
	_lantern(Vector3(10.3,-6.42,83.5),Vector2(12.8,11.3),37.55)
	for p in [Vector3(-15.27,-42,54.68),Vector3(-14.86,-42,69.65),
			Vector3(13.45,-42,54.73),Vector3(20.3,-42,64.16),
			Vector3(-10.56,-44.39,84.8),Vector3(17.82,-43.55,76.19)]:
		_shaft(p,-6,2.07,2.16)
	# West return stair and transverse viaduct. The broad way around the
	# feed mouth stays level. These stairs give a look back onto the line.
	_flight(Vector3(-6.3,-42,58.4),Vector3(-6.3,-36,70.2),3.4)
	_mass(Vector3(-6.3,-36.52,72.05),Vector3(4.05,1.04,3.7),"wall","Turn")
	_walk(Vector3(-17,-36,72.05),Vector3(-8.325,-36,72.05),3.7)
	_flight(Vector3(-12.2,-36,70.2),Vector3(-12.2,-30.1,58.55),3.0)
	_mass(Vector3(-12.2,-30.62,56.92),Vector3(3.42,1.04,3.26),"wall","Turn")
	_walk(Vector3(-10.49,-30.1,56.92),Vector3(22,-30.1,56.92),3.26)
	_mass(Vector3(-5.95,-39.52,71.12),Vector3(1.25,4.96,1.2),"wall","Knee")
	for x in [-15.91,-8.67]:
		_span(Vector3(-14.86,-39,72.08),Vector3(x,-36.42,72.08),2.02,0.91)
	_walk(Vector3(-17,-21.0,64.15),Vector3(22,-21.0,72.02),4.13,true,1.51)
	_walk(Vector3(17.82,-15.0,94),Vector3(17.82,-15.0,53),4.73,true,1.51)
	_walk(Vector3(-14.73,-25.1,53),Vector3(-14.73,-25.1,94),3.82)
	# Sorting galleries on the opposite wall. Leave a recessed slot behind the hoist.
	for i in 4:
		var y := -39.67+i*7.7
		_mass(Vector3(2.4,y-0.68,91.46),Vector3(38.8,1.36,5.08),"wall","Stack")
		_mass(Vector3(2.4,y+0.638,89.07),Vector3(38.8,1.276,0.3),"ashlar","Apron")
		_bays(Vector3(-14.91,y,93.86),10,3.76,-1)
		for x in [-11.2,-3.64,7.64,15.16]:
			_mass(Vector3(x,y+3.17,90.13),Vector3(0.89,6.34,2.39),"wall")
	_flight(Vector3(-12.57,-31.97,87.36),Vector3(2.95,-24.27,87.36),2.83)
	# Skew load-bearing knees and deep service seams.
	for x in [-10.56,17.82]:
		for s in [-1,1]:
			_span(Vector3(x,-35.82,89.88),Vector3(x+s*4.11,-32.62,89.88),1.51,1.213)
		_mass(Vector3(x,-26.91,89.88),Vector3(1.3,34.96,1.74),"wall")
	for i in 9:
		slab("reveal",Vector3(-15+i*4.28,-41.993,65.11),Vector3(0.024,0.01,11.92))
	for z in [55.21,59.15,63.02,67.17,70.92]:
		slab("reveal",Vector3(2.5,-41.992,z),Vector3(38.99,0.011,0.022))
	for x in [-8.9,10.48]:
		_mass(Vector3(x,-33.5,55.77),Vector3(0.77,17,0.94),"wall","Foot")
	for z in [66.34,70.29]:
		slab("cold",Vector3(3.16,-40.65,z),Vector3(6,0.063,0.078))
		slab("cold",Vector3(-0.23,-40.107,z),Vector3(0.054,0.124,0.51))
	for z in [66.24,70.76]:
		_mass(Vector3(21.845,-39.55,z),Vector3(0.31,4.9,0.42),"ashlar","Portal")
		slab("cold",Vector3(21.665,-39.74,z),Vector3(0.063,3.72,0.092))
	q.lamp(Vector3(-9.63,-37.77,60.9),Color("bccfd6"),1.37,12.5)
	q.lamp(Vector3(4.15,-41.03,68.52),Color("c4e7f2"),0.54,4.28)
	q.lamp(Vector3(19.73,-38.14,68.41),Color("ffe2b7"),1.58,10.1)
	q.lamp(Vector3(6.6,-34.42,77.13),Color("dae9ea"),2.42,17.2)
	q.lamp(Vector3(-3.76,-31,85),Color("b1ced9"),1.8,16.0)
	q.lamp(Vector3(2.7,-34.42,62.01),Color("cbdee7"),1.61,12.36)
