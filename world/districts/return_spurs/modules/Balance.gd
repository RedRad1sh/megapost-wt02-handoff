extends RefCounted

const G := preload("../kit/Geometry.gd")
const A := preload("../kit/Parts.gd")
const MASS := Color("#777772")
const BRONZE := Color("#716456")
const SHELL := Color("#565954")
const PALE := Color("#b2ada1")
const GLOW := Color("#d1af7c")


static func build(room: Node3D, seed_value: int, solids: bool) -> void:
	var rng := A.generator(seed_value,"Balance")
	var side := -1.0 if rng.randi_range(0,1)==0 else 1.0
	var lane := side*11.35
	var rise := rng.randf_range(3.5,5.85)
	var crossing := rng.randf_range(-8.4,-3.6)
	var shift := rng.randi_range(0,2)
	var path: Array[Vector3] = [Vector3(lane,0,30.8),Vector3(lane,0,15.4),
		Vector3(lane,rise,crossing+3.4),Vector3(lane,rise,crossing),Vector3(-lane,rise,crossing),
		Vector3(-lane,rise,-20.2),Vector3(-lane,rise+2.2,-29.1),
		Vector3(-lane,rise+2.2,-35.0)]
	A.route(room,path,2.84,solids,BRONZE)
	var enclosure := G.new()
	enclosure.box(Vector3(0,-34.0,0),Vector3(48,1.8,94),A.SHELL)
	for q: float in [-1,1]:
		enclosure.box(Vector3(q*22.3,-1.30,0),Vector3(3.4,75.2,94),SHELL)
		if q > 0 and A.open_entry:
			# Проём 7 x 6 м по оси входа: слева, справа, над и под ним.
			var l0 := lane-3.5
			var l1 := lane+3.5
			enclosure.box(Vector3((-23.0+l0)*.5,-.70,45.2),Vector3(l0+23.0,73.5,3.9),SHELL)
			enclosure.box(Vector3((l1+23.0)*.5,-.70,45.2),Vector3(23.0-l1,73.5,3.9),SHELL)
			enclosure.box(Vector3(lane,(6.0+36.05)*.5,45.2),Vector3(7.0,36.05-6.0,3.9),SHELL)
			enclosure.box(Vector3(lane,(-37.45-1.6)*.5,45.2),Vector3(7.0,37.45-1.6,3.9),SHELL)
		else:
			enclosure.box(Vector3(0,-.70,q*45.2),Vector3(46,73.5,3.9),SHELL)
		enclosure.box(Vector3(q*15.1,34.0,0),Vector3(16.3,3.4,92),A.DARK)
	enclosure.box(Vector3(0,39.0,0),Vector3(46,1.3,92),A.DARK)
	A.batch(room,"DeadLoadChamber",enclosure,false,false)

	var signature: Array = [side,snappedf(rise,.001),snappedf(crossing,.001),shift]
	for i in 5:
		var g := G.new()
		var z := 39.4-i*16.9+rng.randf_range(-1.44,1.36)
		var size := rng.randf_range(5.5,9.3)
		var tilt := rng.randf_range(-.47,.51)
		var rotate := rng.randf_range(-.34,.33)
		signature.append([snappedf(z,.001),snappedf(size,.001),snappedf(tilt,.001),snappedf(rotate,.001)])
		for wall: float in [-1,1]:
			g.box(Vector3(wall*20.25,-2,z),Vector3(2.10,70.5,4.2),MASS.darkened(.21))
			for ledge in 6:
				var y := -27.0+ledge*10.2
				g.box(Vector3(wall*18.4,y,z),Vector3(3.8,.78,5.7),A.SHELL)
				g.beam(Vector3(wall*20.43,y-4.92,z),Vector3(wall*16.5,y-.42,z),
					.46,.57,BRONZE)
				g.box(Vector3(wall*20.27,y+2.24,z+4.73),Vector3(.22,1.9,2.73),A.DARK)
				for slot in 6:
					g.box(Vector3(wall*20.11,y+2.66-slot*.23,z+4.75),Vector3(.075,.075,2.23),MASS)
			g.tube(Vector3(wall*19.57,-32,z-4.2),Vector3(wall*19.57,29.2,z-4.2),.31,BRONZE)
		var swing_side := -side if (i+shift)%2==0 else side
		var left := Vector3(swing_side*6.2,(-12.0 if i%2==0 else 15.8),z-4.8)
		var basis := Basis(Vector3.UP,rotate)*Basis(Vector3.FORWARD,tilt)*Basis(Vector3.RIGHT,-.344)
		weight(g,left,size,rng.randf_range(9.2,15.5),basis,i)
		var gear_y := 26.1+rng.randf_range(-1.0,2.3)
		A.bridge(g,Vector3(-20.6,gear_y,z),Vector3(20.6,gear_y-1.6,z-2.5),
			2.2,false,true,0,A.DARK)
		for cap: float in [-1,1]:
			var q := Vector3(left.x+cap*size*.37,gear_y,z-4.22)
			g.box(q,Vector3(.80,1.80,.92),A.IRON)
			g.tube(q,.67*(left + basis.y*3.9)+q*.33,.087,BRONZE)
		A.batch(room,"ActuatorBay%02d"%i,g,false)
	var trunk := G.new()
	for i in 3:
		var y := 12.0+i*1.36
		var z: float = [26.0,9.2,-7.6][i]
		var curve := A.curve(Vector3(-21,y+1.5,z+1.2),Vector3(-12,y-4.6,z+.8),
			Vector3(7,y-3.25,z-.8),Vector3(21,y+7.3,z-1.2),24)
		A.corrugated(trunk,curve,.91+i*.27,A.DARK,.63)
		for x: float in [-14.8,14.0]:
			A.catenary(trunk,Vector3(x,23.1,z),Vector3(x*.48,20.1,z-1.5),4.2,.058,BRONZE)
	for z: float in [26.3,2.8,-22.0]:
		A.stripe(trunk,Vector3(-4.63,28.45,z),Vector3(5.22,27.17,z),GLOW,.16,.71)
	A.batch(room,"FlexCouplings",trunk,false)
	A.light(room,Vector3(5,14.,18),Color("#d6b787"),30,1.55)
	A.light(room,Vector3(-side*8.0,8.0,-7),Color("#ebe1c7"),22,1.26)
	A.light(room,Vector3(2.,-22,-17),Color("#b8a999"),29,.95)
	A.end_sign(room,path[-1]+Vector3(0,0,-1.07),"BALLAST LOCK")
	room.set_meta("layout_signature",hash(signature))
	A.marker(room,"Eye",Vector3(lane,1.68,25.8),Vector3(-lane*.65,5.1,-13.3))
	A.marker(room,"Detail",Vector3(lane*.27,rise+1.68,crossing+.87),Vector3(-lane*.51,-8.4,15.4))


static func weight(g: G, at: Vector3, width: float, height: float, axes: Basis, i: int) -> void:
	var depth := 4.81+float(i%3)*.91
	g.box(at,Vector3(width,height,depth),MASS,axes)
	for side: float in [-1,1]:
		g.box(at+axes.x*(side*width*.43)+axes.z*(depth*.53),Vector3(.40,height-.54,.55),PALE.darkened(.18),axes)
		g.box(at+axes.y*(side*height*.45),Vector3(width+.48,1.10,depth+.55),A.DARK,axes)
		g.box(at+axes.x*side*width*.29-axes.z*depth*.55,Vector3(.39,height*.74,.41),BRONZE,axes)
	for j in 5:
		var p := at+axes.y*((j-2)*height*.19)+axes.z*(depth*.514)
		g.box(p,Vector3(width*.76,.088,.095),A.DARK,axes)
		for x: float in [-1,1]:
			g.box(p+axes.x*x*width*.31,Vector3(.26,.25,.23),BRONZE,axes)
	g.box(at+axes.y*height*.50+axes.z*depth*.29,Vector3(width*.52,.54,.52),PALE,axes)
	g.tube(at+axes.y*height*.49,at+axes.y*(height*.49+3.35),.28,PALE)
