extends RefCounted

const G := preload("../kit/Geometry.gd")
const A := preload("../kit/Parts.gd")
const CONCRETE := Color("#9b988a")
const PANEL := Color("#b2ada0")
const IRON := Color("#535959")
const LAMP := Color("#d9dfc6")


static func build(room: Node3D, seed_value: int, solids: bool) -> void:
	var rng := A.generator(seed_value,"ReturnSlit")
	var side := -1.0 if rng.randi_range(0,1)==0 else 1.0
	var lane := side*2.48
	var crossing := rng.randf_range(-12.3,-7.2)
	var lift := rng.randf_range(3.35,4.30)
	var drop := rng.randi_range(0,2)
	var path: Array[Vector3] = [Vector3(lane,0,30.6),Vector3(lane,0,15.7),
		Vector3(lane,lift,2.4),Vector3(lane,lift,crossing),Vector3(-lane,lift,crossing),
		Vector3(-lane,lift,-21.7)]
	var exit_lane := -lane
	if drop == 2:
		exit_lane = lane
		path.append(Vector3(exit_lane,lift,-21.7))
		path.append(Vector3(exit_lane,lift,-24.95))
	path.append(Vector3(exit_lane,lift+2.08,-31.6))
	path.append(Vector3(exit_lane,lift+2.08,-39.0))
	A.route(room,path,2.36,solids,CONCRETE.darkened(.34))
	var body := G.new()
	for q: float in [-1,1]:
		body.box(Vector3(q*6.32,-1.55,-5.5),Vector3(2.42,72.5,100),CONCRETE.darkened(.18))
		body.box(Vector3(q*4.1,34.15,-6),Vector3(4.88,1.81,100),IRON)
	body.box(Vector3(0,-37.05,-5.5),Vector3(16,1.5,100),IRON)
	body.box(Vector3(0,1.31,-45.5),Vector3(15,77,2.92),CONCRETE)
	body.box(Vector3(0,40.0,-5.5),Vector3(4.35,.40,95),LAMP,Basis.IDENTITY,false,.58,.37)
	A.batch(room,"ConcretePartyWalls",body,false,false)
	var signature: Array = [side,snappedf(crossing,.001),snappedf(lift,.001),drop]
	for i in 9:
		var g := G.new()
		var z := 44.0-i*10.6+rng.randf_range(-.88,.81)
		var height := rng.randf_range(5.6,10.4)
		signature.append([snappedf(z,.001),snappedf(height,.001)])
		for face: float in [-1,1]:
			g.box(Vector3(face*5.12,-2.9,z),Vector3(.32,65,2.46+height*.12),CONCRETE)
			for j in 7:
				var y := -28.9+j*9.05+rng.randf_range(-1.15,1.02)
				var shift := rng.randf_range(-3.6,3.6)
				g.box(Vector3(face*5.00,y,z+shift),Vector3(.35,height*.80,2.2+float(j%3)*1.1),
					PANEL.darkened(float((i+j)%5)*.033))
				g.box(Vector3(face*4.80,y+height*.38,z+shift),Vector3(.045,.070,1.16),IRON)
				if (i+2*j+drop)%4==0:
					A.buried_window(g,Vector3(face*4.89,y-.86,z+shift*.78),
						Vector2(.49,1.62),-face*PI*.5,.14)
			for j in 4:
				var y := 8.7+j*4.7
				var q := Vector3(face*4.71,y,z+1.31)
				g.tube(q,q+Vector3(0,.54,-8.0),.038+j*.012,IRON)
				g.box(q+Vector3(.13*face,-.32,0),Vector3(.50,.60,.16),A.DARK)
		if i%2==0:
			g.beam(Vector3(-4.84,10.7+i*.81,z+.96),Vector3(4.84,10.7+i*.81,z-.30),
				.61,.80,IRON)
			A.catenary(g,Vector3(-4.45,9.0+i*.80,z+2.0),Vector3(4.5,11.37+i*.8,z+2.3),
				1.26,.053,A.DARK)
			A.stripe(g,Vector3(-4.20,10.55+i*.81,z+.97),Vector3(4.25,10.55+i*.81,z-.21),
				LAMP,.074,.38)
		A.batch(room,"WallJoint%02d"%i,g,false)
	var lines := G.new()
	var tube_x := -lane*.86
	var trunk := A.curve(Vector3(tube_x,.20,43.4),Vector3(tube_x,.45,12.2),
		Vector3(tube_x,-3.7,-6.3),Vector3(tube_x,-5.2,-32.3),29)
	A.corrugated(lines,trunk,1.23+drop*.13,Color("#777c74"),.63)
	A.elbow(lines,Vector3(tube_x,-5.2,-32.3),Vector3(tube_x,-5.23,-40.6),
		Vector3(tube_x,-23.1,-40.6),1.23+drop*.13,4.7,IRON)
	for i in 9:
		var z := 37.35-i*8.1
		var y := .10-i*.41
		lines.beam(Vector3(-side*4.89,y-2.05,z),Vector3(tube_x,y-1.16,z),.34,.45,IRON)
		lines.beam(Vector3(-side*4.89,y-1.17,z),Vector3(tube_x,y-1.17,z),.29,.38,IRON)
		lines.box(Vector3(-side*4.93,y-1.50,z),Vector3(.13,1.54,.91),A.DARK)
	for x: float in [-4.61,4.61]:
		var head := Vector3(x,6.34,-38.1)
		A.elbow(lines,head,Vector3(x,6.32,-31.4),Vector3(x,12.7,-23.0),.12,2.0,IRON)
	A.batch(room,"PneumaticReturn",lines,false)
	A.light(room,Vector3(tube_x*.3,7.4,23.0),Color("#e0e3c3"),20.0,1.29)
	A.light(room,Vector3(lane,5.4,2.4),Color("#d8e1cd"),14.8,1.15)
	A.light(room,Vector3(exit_lane,lift+4.55,-31.2),Color("#dce1d2"),18.,1.19)
	A.end_sign(room,path[-1]+Vector3(0,0,-1.06),"RETURN ACCESS")
	room.set_meta("layout_signature",hash(signature))
	room.set_meta("route_variant",drop)
	if drop==2:
		A.marker(room,"Alternate",Vector3(-lane,lift+1.68,-18.5),Vector3(lane*.64,lift+2.0,-32.1))
	A.marker(room,"Eye",Vector3(lane-side*.22,1.68,26.5),Vector3(lane*.35,lift+3.1,-4.1))
	A.marker(room,"Detail",Vector3(lane,lift+1.68,crossing+3.4),Vector3(-lane*.5,lift+.62,-31.8))
