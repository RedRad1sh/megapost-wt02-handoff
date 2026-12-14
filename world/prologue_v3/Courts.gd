extends "res://world/prologue_v3/Fixtures.gd"
## Shared precast kit. All walking surfaces and parapets are local to the
## reserved quarter. Fine reveals, steps and glazing use room-local batches.
var tenancy := 0

func build(room: Node3D) -> void:
	q = room
	tenancy = int(q.rng.seed)
	unit.size = Vector3.ONE
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	tube.height = 1.0
	tube.radial_segments = 12
	tube.rings = 0
	q.section("TransferCourt")
	_at("TransferCourt")
	_transfer()
	q.section("ResidentialCourt")
	_at("ResidentialCourt")
	_residential()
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
		var on: bool = (hash(Vector3i(i+roundi(at.y),roundi(at.x),tenancy)) & 7)<2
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
	# The north parapet stops at the return flight. Keep a clear 2.45 m
	# between its cheek walls all the way to the landing.
	_walk(Vector3(-17,-36,72.05),Vector3(-8.325,-36,72.05),3.7,false)
	for limits in [Vector2(-17,-13.7),Vector2(-10.7,-8.325)]:
		_mass(Vector3((limits.x+limits.y)/2,-35.47,70.36),Vector3(limits.y-limits.x,1.06,0.31),"ashlar","Guard")
	_mass(Vector3(-6.3,-35.47,73.745),Vector3(4.05,1.06,0.31),"ashlar","Guard")
	_mass(Vector3(-4.43,-35.47,71.9),Vector3(0.31,1.06,3.39),"ashlar","Guard")
	_flight(Vector3(-12.2,-36,70.2),Vector3(-12.2,-30.1,58.55),3.0)
	_mass(Vector3(-12.2,-30.62,56.92),Vector3(3.42,1.04,3.26),"wall","Turn")
	_walk(Vector3(-10.49,-30.1,56.92),Vector3(22,-30.1,56.92),3.26)
	_mass(Vector3(-12.2,-29.57,55.44),Vector3(3.42,1.06,0.30),"ashlar","Guard")
	_mass(Vector3(-13.75,-29.57,57.07),Vector3(0.32,1.06,2.96),"ashlar","Guard")
	# Sealed operator access on the other end of the observation deck.
	slab("reveal",Vector3(21.94,-28.42,56.92),Vector3(0.16,3.36,2.91))
	for s in [-1,1]:
		slab("iron",Vector3(21.84,-28.83,56.92+0.535*s),Vector3(0.09,2.54,1.043))
		slab("dark",Vector3(21.787,-28.45,56.92+0.535*s),Vector3(0.022,0.79,0.628))
	slab("cold",Vector3(21.79,-27.29,56.92),Vector3(0.17,0.057,1.9))
	_mass(Vector3(-7.48,-39.52,71.12),Vector3(0.82,4.96,1.2),"wall","Knee")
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
	for x in [-14.04,10.48]:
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

func _residential() -> void:
	_lantern(Vector3(0.76,23.65,6.62),Vector2(12.83,10.61),24)
	_lantern(Vector3(-10.52,23.65,16.53),Vector2(7.83,10.28),24)
	# Keep the working scale at the hatch. The structure continues above
	# the stall, and the same parapet comes back on the opposite side.
	for z in [1.32,10.48]:
		_shaft(Vector3(7.97,0,z),4.65,0.88,0.94)
		_span(Vector3(7.97,3.32,z),Vector3(9.52,4.64,z),0.67,0.63)
	for x in [-12.87,1.56,9.37]:
		_shaft(Vector3(x,0,16.97) if x<2.0 else Vector3(x,5.44,16.97),23.94,1.36,1.73)
		for s in [-1,1]:
			_span(Vector3(x,10.58,16.97),Vector3(x+s*2.08,12.55,16.97),1.27,0.61)
	_shaft(Vector3(-13.83,0,11.69),23.94,1.82,1.56)
	_shaft(Vector3(-3.31,0,0.64),23.94,1.36,1.27)
	# A return flight across the front of the upper residences. The main
	# route on the court floor never requires the player to climb these.
	_flight(Vector3(-11.75,0,2.92),Vector3(-2.26,5.44,2.92),2.85)
	_mass(Vector3(-0.74,5.03,2.92),Vector3(3.04,0.82,2.85),"wall","Turn")
	_walk(Vector3(0.78,5.44,2.92),Vector3(7.38,5.44,2.92),2.85)
	_span(Vector3(-0.92,5.94,1.592),Vector3(0.78,5.94,1.592),0.22,1,"ashlar","Guard")
	_span(Vector3(-2.26,5.94,4.23),Vector3(0.78,5.94,4.23),0.23,1,"ashlar","Guard")
	_flight(Vector3(8.99,5.43,4.32),Vector3(8.99,9.82,12.71),2.94)
	_mass(Vector3(8.99,9.43,14.04),Vector3(3.16,0.78,2.66),"wall","Turn")
	_walk(Vector3(7.41,9.82,14.04),Vector3(0.35,9.82,14.04),2.66)
	_walk(Vector3(-2.25,9.82,14.04),Vector3(-16.4,9.82,14.04),2.66)
	_mass(Vector3(-0.95,9.41,15.51),Vector3(2.6,0.82,5.6),"wall","Turn")
	_mass(Vector3(-0.95,10.34,12.85),Vector3(2.6,1.04,0.28),"ashlar","Guard")
	_mass(Vector3(-0.95,10.34,18.17),Vector3(2.6,1.04,0.28),"ashlar","Guard")
	_mass(Vector3(0.21,10.34,16.79),Vector3(0.28,1.04,2.77),"ashlar","Guard")
	_flight(Vector3(-10.18,5.44,16.84),Vector3(-2.25,9.82,16.84),2.94)
	_flight(Vector3(0.18,0,20.37),Vector3(-10.18,5.44,20.37),3.12)
	_mass(Vector3(-13.29,5.01,18.65),Vector3(6.22,0.86,6.56),"wall","Landing")
	_walk(Vector3(-14.67,5.44,15.37),Vector3(-14.67,5.44,0),3.12)
	# Staggered deep cantilevers, with different spans on the two walls.
	_walk(Vector3(-16.4,14.17,8.42),Vector3(7.04,14.17,12.06),3.61,true,1.18)
	_walk(Vector3(-1.6,18.89,0),Vector3(-1.6,18.89,23.62),3.91,true,1.24)
	_walk(Vector3(-16.4,18.34,17.02),Vector3(2.6,18.34,17.02),2.88)
	_walk(Vector3(-16.4,13.43,1.65),Vector3(11.46,13.43,1.65),3.3,false)
	for y in [14.17,18.89]:
		var edge: float = 7.04 if y==14.17 else 8.29
		_mass(Vector3((11.46+edge)*0.5,y-0.42,6.31),Vector3(11.46-edge,0.84,12.62),"wall","Balcony")
		_mass(Vector3(edge+0.136,y+0.556,6.31),Vector3(0.272,1.112,12.62),"ashlar","Balustrade")
		_mass(Vector3(edge+0.125,y+1.153,6.31),Vector3(0.351,0.082,12.63),"paving","Cap")
		_mass(Vector3(edge+0.092,y-0.17,6.31),Vector3(0.256,0.117,12.62),"reveal","Joint")
		for i in 4:
			var at := Vector3(11.34,y,1.67+i*3.13)
			slab("reveal",at+Vector3(0,1.52,0),Vector3(0.25,3.04,3.09))
			slab("ashlar",at+Vector3(-0.24,2.98,0),Vector3(0.68,0.42,3.11))
			slab("ashlar",at+Vector3(-0.19,1.386,-1.43),Vector3(0.62,2.77,0.274))
			slab("iron",at+Vector3(-0.152,1.069,-0.68),Vector3(0.085,2.138,0.953))
			slab("lamp" if (int(y)+2*i)%7==1 else "dark",at+Vector3(-0.205,1.478,0.658),Vector3(0.12,1.36,1.327))
			for j in 3:
				slab("iron",at+Vector3(-0.295,1.478,j*0.52+0.124),Vector3(0.072,1.38,0.042))
			slab("paving",at+Vector3(-0.21,0.759,0.67),Vector3(0.59,0.118,1.56))
	# The stair to the second landing needs uninterrupted headroom.
	# Its flat gable carries the block number and the first line of tenancies.
	_bays(Vector3(-1.15,5.44,0.11),3,3.64,1)
	_mass(Vector3(2.39,8.98,0.35),Vector3(10.91,0.48,0.7),"ashlar","Header")
	_bays(Vector3(-13.96,9.58,0.11),6,3.91,1)
	_walk(Vector3(-16.4,9.58,1.65),Vector3(11.46,9.58,1.65),3.3,false)
	_mass(Vector3(11.22,10.05,6.59),Vector3(0.48,8.03,12.45),"paving","StairGable")
	q.sign_at("12",Vector3(10.928,10.7,5.12),-PI/2,0.053).modulate = Color("495052")
	# The wall behind the climbing flight doubles as the outer wall of
	# three subdivided homes. A continuous lintel keeps the pier legible.
	slab("ashlar",Vector3(10.74,13.43,6.81),Vector3(0.78,0.4,9.78))
	for i in 3:
		var bay := Vector3(10.92,12.58,3.54+i*3.26)
		slab("reveal",bay,Vector3(0.26,1.35,3.07))
		slab("paving",bay+Vector3(-0.15,-0.699,0),Vector3(0.61,0.126,3.16))
		for j in 4:
			var pane := bay+Vector3(-0.152,0,j*0.71-1.065)
			var occupied := i==1 or (i==2 and j<2 and tenancy%2==0)
			slab("lamp" if occupied else "dark",pane,Vector3(0.045,1.072,0.658))
			if occupied:
				var fall := 0.18+0.13*((j+1)%3)
				slab("cloth",pane+Vector3(-0.052,0.536-fall*0.5,0),Vector3(0.051,fall,0.662))
		slab("iron",bay+Vector3(-0.19,-0.123,0),Vector3(0.086,0.057,2.88))
	_mass(Vector3(8.99,10.37,15.24),Vector3(3.16,1.1,0.26),"ashlar","Guard")
	_mass(Vector3(10.44,10.37,13.95),Vector3(0.26,1.1,2.32),"ashlar","Guard")
	for z in [1.32,10.48]:
		_span(Vector3(8.1,2.95,z),Vector3(6.91,4.59,z),0.72,0.51)
	_mass(Vector3(9.18,5.91,0.38),Vector3(3.32,0.96,0.48),"ashlar","Guard")
	_mass(Vector3(7.55,5.91,0.98),Vector3(0.34,0.96,1.08),"ashlar","Guard")
	# The west wall is a shared landing, not a row of freestanding props.
	for i in 3:
		var y := 4.86+4.12*i
		_mass(Vector3(-16.24,y+1.68,6.04),Vector3(0.32,3.36,11.86),"reveal","Core")
		for j in 3:
			var z := 2.33+j*3.64
			slab("dark",Vector3(-16.05,y+1.78,z),Vector3(0.11,2.45,3.09))
			slab("lamp" if (j+i)%4==0 else "iron",Vector3(-15.97,y+1.94,z),Vector3(0.078,1.5,2.71))
			for k in 5:
				slab("reveal",Vector3(-15.9,y+1.92,z-1.304+0.65*k),Vector3(0.103,1.55,0.06))
		if i>0:
			_walk(Vector3(-14.24,y+0.38,0),Vector3(-14.24,y+0.38,11.86),2.51)
	for i in 4:
		var y := 5.44+i*4.44
		if i>0:
			_walk(Vector3(11.46,y,21.94),Vector3(-16.4,y,21.94),3.36,false)
		else:
			# The stair replaces the western portion of this access deck.
			_mass(Vector3(-3.72,5.08,22.775),Vector3(12.92,0.72,1.69),"wall","Landing")
		_bays(Vector3(-14.38,y,23.53),7,3.87,-1)
	_bays(Vector3(-14.32,0,23.47),4,3.84,-1)
	_bays(Vector3(-13.94,13.43,0.09),6,3.93,1)
	# The shared wash line belongs to two occupied units. No junk piles
	# in the open space between them and the service window.
	for x in [-12.82,-8.84,-4.88]:
		bar("iron",Vector3(x,0,23.02),Vector3(x,23.85,23.02),0.116)
	for at in [Vector3(-14,2.37,22.64),Vector3(3.2,7.77,22.68),Vector3(-6,15.87,0.89)]:
		for end in [0.0,4.08]:
			var pin: Vector3 = at+Vector3.RIGHT*end
			bar("iron",pin,pin+Vector3.BACK*(0.91 if pin.z>20 else -0.84),0.032)
		for i in 6:
			var a: Vector3 = at+Vector3(i*0.68,-0.125*sin(i*PI/6),0)
			var b: Vector3 = at+Vector3((i+1)*0.68,-0.125*sin((i+1)*PI/6),0)
			bar("rubber",a,b,0.013)
			if i==2 or i==4:
				continue
			var h := 0.49+0.098*(i%4)
			slab("linen" if i%2 else "cloth",(a+b)*0.5-Vector3.UP*h*0.5,Vector3(0.57,h,0.039),Vector3(0,0.046*i,0))
	# Walkway to the back street. One dispatch inscription at human height.
	_mass(Vector3(5,3.758,11.641),Vector3(3.66,0.624,0.16),"reveal","Wayfinding")
	q.sign_at("6-Б   ↑",Vector3(5,3.761,11.545),PI,0.0058)
	for i in 7:
		slab("reveal",Vector3(-15.24+i*4.165,0.008,5.94),Vector3(0.027,0.012,11.88))
	for z in [2.28,5.69,9.61]:
		slab("reveal",Vector3(-2.28,0.009,z),Vector3(28.06,0.012,0.029))
	q.lamp(Vector3(2.37,7.04,4.96),Color("e9eef1"),1.86,11.5)
	q.lamp(Vector3(-6,7,5.57),Color("dae9ec"),1.62,14)
	q.lamp(Vector3(-8.1,4.41,17.66),Color("bacfdd"),1.34,12.48)
	q.lamp(Vector3(6.26,10.69,9.7),Color("d6e0e6"),1.35,12.9)
