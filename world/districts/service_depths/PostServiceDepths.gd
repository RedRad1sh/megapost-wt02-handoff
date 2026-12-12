extends RefCounted
## Deterministic interior modules. The caller owns their lifetime and transform.

const Geometry := preload("res://world/districts/service_depths/DepthGeometry.gd")
const Build := preload("res://world/districts/service_depths/DepthArchitecture.gd")
const Shaft := preload("res://world/districts/service_depths/FreightVoid.gd")

enum Kind { PUMP_HALL, FREIGHT_VOID }


static func generate(kind: Kind, seed_value: int, with_collision := true) -> Node3D:
	var room := Node3D.new()
	room.name = "PumpHall" if kind == Kind.PUMP_HALL else "FreightVoid"
	room.set_meta("layout_seed", seed_value)
	room.set_meta("kind", int(kind))
	if kind == Kind.PUMP_HALL:
		_pump_hall(room, seed_value, with_collision)
	else:
		Shaft.build(room, seed_value, with_collision)
	return room


static func _pump_hall(room: Node3D, seed_value: int, solids: bool) -> void:
	var route := Geometry.new()
	Build.landing(route, Vector3(-17.2, 0, 15), 4.4, 56.8, true)
	Build.railing(route, Vector3(-15.04,0,43.4), Vector3(-15.04,0,-13), true,.03)
	Build.railing(route, Vector3(-19.36,0,43.4), Vector3(-19.36,0,-13), true,.03)
	Build.stair(route,Vector3(-17.2,0,-13),Vector3(-17.2,5.4,-31),4.4)
	Build.landing(route,Vector3(-17.2,5.4,-36.85),4.4,11.70,true)
	Build.bridge(route,Vector3(-17.2,5.4,-38.4),Vector3(11.4,5.4,-38.4),3.5,true,true,1.1,Build.IRON)
	Build.landing(route,Vector3(11.4,5.4,-42.0),4.8,9.4,true)
	Build.railing(route,Vector3(13.73,5.4,-37.5),Vector3(13.73,5.4,-47),true)
	Build.railing(route,Vector3(9.09,5.4,-41.1),Vector3(9.09,5.4,-46.9),true)
	Build.railing(route,Vector3(-19.33,5.4,-31),Vector3(-19.33,5.4,-42.7),true)
	Build.railing(route,Vector3(-19.47,5.4,-42.62),Vector3(-15.04,5.4,-42.62),true)
	Build.railing(route,Vector3(-15.04,5.4,-31),Vector3(-15.04,5.4,-36.55),true,.03)
	Build.railing(route,Vector3(-19.4,0,43.4),Vector3(-15.04,0,43.4),true)
	Build.hatch(route,Vector3(11.4,5.40,-46.9),2.45,3.05)
	route.collider(Vector3(11.4,6.38,-46.95),Vector3(4.7,2.0,.16))
	Build.batch(room,"WalkableRoute",route,solids)

	var rng := RandomNumberGenerator.new()
	rng.seed = int(hash(Vector2i(seed_value, 514)))
	var signature: Array = []
	var shell := Geometry.new()
	shell.box(Vector3(0,-4.1,0),Vector3(48,1.25,108),Color("#383a36"))
	shell.box(Vector3(0,19.08,0),Vector3(48,1.16,108), Color("#292c2b"))
	for side: int in [-1,1]:
		shell.box(Vector3(side*23.65,7.5,0),Vector3(1.65,23,108),Build.SHELL)
		shell.box(Vector3(side*12,7.8,49.5),Vector3(24,23,1.8),Build.SHELL)
		shell.box(Vector3(side*12,7.8,-50.5),Vector3(24,23,1.8),Build.SHELL)
		shell.box(Vector3(side*22,9.13,0),Vector3(3.1,1.5,100),Build.CEMENT)
		shell.box(Vector3(side*22,14.9,0),Vector3(2.8,.55,100),Build.IRON)
	for section in 11:
		var z := 46.0 - section*9.4
		var ridge := 16.23 + rng.randf_range(-.22,.22)
		for side: int in [-1,1]:
			shell.box(Vector3(side*21.9,8,z),Vector3(1.9,22,1.67),Build.CEMENT)
			shell.box(Vector3(side*21.0,14.1,z),Vector3(2.45,1.1,2.4),Build.SHELL)
		roof_truss(shell,z,ridge)
	for side: int in [-1,1]:
		for slot in 22:
			shell.beam(Vector3(side*17.8,17.65,47.0-slot*4.3),
				Vector3(side*21.76,14.22,45.1-slot*4.3),.12,.145,Build.IRON)
	readout_wall(shell)
	Build.batch(room,"EnclosedStructure",shell,false,false)

	var sections := [34.0,16.0,-2.0,-20.0,-37.8]
	for i in sections.size():
		var z: float = sections[i] + rng.randf_range(-1.18,1.18)
		var pool_width := rng.randf_range(17.5,21.4)
		var pool_depth := rng.randf_range(10.8,13.4)
		var duct_style := rng.randi_range(0,2)
		var split := i > 0 and i < 4 and rng.randf() < .31
		signature.append([snappedf(z,.001),snappedf(pool_width,.001),snappedf(pool_depth,.001),duct_style,split])
		var plant := Geometry.new()
		if split:
			for side: float in [-1,1]:
				pool(plant,Vector3(side*pool_width*.294,-1.17,z+side*.34),pool_width*.418,pool_depth-.49,i)
		else:
			pool(plant,Vector3(0,-1.17,z),pool_width,pool_depth,i)
		Build.railing(plant,Vector3(-pool_width*.5-1.54,-.08,z-pool_depth*.5-1.23),
			Vector3(pool_width*.5+1.09,-.08,z-pool_depth*.5-1.23),false,.20)
		Build.bridge(plant,Vector3(-14.5,-.36,z-pool_depth*.5-1.63),
			Vector3(14.9,-.36,z-pool_depth*.5-1.63),1.61,false,false,0,Build.DARK)
		machines(plant,z,i,duct_style,rng)
		service_ribs(plant,z,i)
		Build.batch(room,"TreatmentBay%02d"%i,plant,false)
		Build.light(room,Vector3(1,1.95,z),Color("#e5e9d4"),14.5,1.65)
		if i < 4:
			Build.light(room,Vector3(-16.5,4.55,z+4.0),Color("#bcc8be"),11.0,1.18)

	var overhead := Geometry.new()
	ceiling_ducts(overhead)
	Build.batch(room,"MainTrunkAndReturns",overhead,false)
	Build.light(room,Vector3(-13,6.4,-39),Color("#ccd6c9"),20,1.23)
	Build.light(room,Vector3(-11.5,3.36,33.3),Color("#ebefda"),16.0,1.22)
	Build.light(room,Vector3(7,12.8,-43.5),Color("#dfe6cf"),18,1.9)
	Build.label(room,Vector3(11.4,8.88,-46.68),"TRANSFER GALLERY",.35)
	Build.label(room,Vector3(-19.27,2.22,37.0),"RETURN  /  03",.34,PI*.5)

	room.set_meta("layout_signature", hash(signature))
	var route_samples := PackedVector3Array([Vector3(-17.2,0,40),Vector3(-17.2,0,-13),
		Vector3(-17.2,5.4,-31),Vector3(-17.2,5.4,-38.4),Vector3(11.4,5.4,-38.4),
		Vector3(11.4,5.4,-45.9)])
	room.set_meta("route", route_samples)
	Build.marker(room,"Entry",route_samples[0],Vector3(-13,0,16))
	Build.marker(room,"Exit",route_samples[-1],Vector3(11.4,5.4,-48.0))
	Build.marker(room,"ViewService",Vector3(-15.82,1.69,38.9),Vector3(9.2,3.1,-4.5))
	Build.marker(room,"ViewTanks",Vector3(-8.7,7.06,-38.0),Vector3(0.7,2.2,14.0))


static func roof_truss(g: Geometry, z: float, ridge: float) -> void:
	for y: float in [ridge,ridge+2.25]:
		g.beam(Vector3(-22,y,z),Vector3(22,y,z),.25,.32,Build.IRON)
	for bay in 8:
		var start := -22.0 + bay*5.5
		g.beam(Vector3(start,ridge,z),Vector3(start+5.5,ridge+2.25,z),.18,.20,Build.IRON)
		g.beam(Vector3(start+5.5,ridge,z),Vector3(start+5.5,ridge+2.25,z),.13,.16,Build.IRON)


static func readout_wall(g: Geometry) -> void:
	g.box(Vector3(4.7,10.62,-49.46),Vector3(14.2,7.0,.59),Build.DARK)
	for row in 7:
		for column in 14:
			var tint := Color("#a0aaa1") if (column * 7 + row * 5)%19 > 2 else Color("#5c655d")
			g.box(Vector3(-1.75+column*.99,7.53+row*1.0,-48.99),
				Vector3(.86,.84,.08),tint,Basis.IDENTITY,false,.48,.32)
	for i in 7:
		g.box(Vector3(-3.6+i*2.7,5.22,-48.5),Vector3(.12,.54,.12),Build.IRON)


static func pool(g: Geometry, at: Vector3, width: float, depth: float, i: int) -> void:
	var half := Vector2(width,depth)*.5
	var lip := at.y + 1.35
	g.box(at+Vector3(0,-1.74,0),Vector3(width,1.08,depth),Build.DARK)
	g.box(at+Vector3(0,-.16,0),Vector3(width-.83,.06,depth-.83),
		Color("#c7d0b4"),Basis.IDENTITY,false,.95,.82 if i%3 != 2 else .63)
	for side: int in [-1,1]:
		var x := side*half.x
		var z := side*half.y
		g.box(at+Vector3(x,0,0),Vector3(.77,2.22,depth+.50),Build.CEMENT)
		g.box(at+Vector3(0,0,z),Vector3(width+.50,2.22,.66),Build.CEMENT)
		g.box(Vector3(at.x+x,lip-.15,at.z),Vector3(.98,.27,depth+.85),Build.IRON)
		g.box(Vector3(at.x,lip-.15,at.z+z),Vector3(width+.84,.27,.93),Build.IRON)
		for j in 7:
			g.box(at+Vector3(x*1.02,-.16,-half.y+.8+j*(depth-1.1)/7.0),
				Vector3(.93,1.88,.28),Build.SHELL)
		var pipe_x := at.x + side*(half.x-1.05)
		var pipe_z := at.z+side*(half.y*.46)
		Build.elbow(g,Vector3(pipe_x+side*minf(3.25,width*.15),1.21,pipe_z),
			Vector3(pipe_x,1.21,pipe_z),Vector3(pipe_x,-1.51,pipe_z),.28,.72,Build.IRON)
		g.tube(Vector3(pipe_x,.32,pipe_z),Vector3(pipe_x,.47,pipe_z),.36,Build.WORN)


static func machines(g: Geometry, z: float, bay: int, style: int, rng: RandomNumberGenerator) -> void:
	var px := 17.9 + rng.randf_range(-.7,.75)
	var radius := 1.8 + style*.25
	var top := 8.9 + rng.randf_range(-.6,.6)
	Build.elbow(g,Vector3(px,-3.1,z+.66),Vector3(px,top,z+.66),
		Vector3(13.1,top,z+.66),radius,4.55,Color("#626359"))
	g.tube(Vector3(px,-.76,z+.66),Vector3(px,-.38,z+.66),radius*1.15,Build.WORN)
	g.tube(Vector3(px,2.28,z+.66),Vector3(px,2.53,z+.66),radius*1.09,Build.DARK)
	for i in range(2+style):
		var off := z - 5.0 + i*1.26
		g.box(Vector3(20.65,1.02,off),Vector3(1.43,4.77,.91),Build.IRON)
		for slit in 8:
			g.box(Vector3(19.91,2.75-slit*.145,off),Vector3(.097,.05,.65),Build.DARK)
		g.box(Vector3(19.9,2.99,off),Vector3(.092,.061,.45),
			Color("#a2996a"),Basis.IDENTITY,false,.53,.46)
	var left_z := z + (2.4 if bay%2==0 else -3.6)
	var r := 1.28 + rng.randf_range(0,.37)
	Build.elbow(g,Vector3(-21.2,4.02,left_z+7.8),Vector3(-21.2,4.02,left_z-.4),
		Vector3(-21.2,12.9,left_z-.4),r,3.4,Color("#555953"))
	g.box(Vector3(-19.42,3.16,z+3.4),Vector3(.38,.11,1.75),
		Build.LIGHT,Basis.IDENTITY,false,.62,.71)
	for h in 3:
		var y := 13.88 + h*.37
		var a := Vector3(-22.4,y,z+8.0)
		var b := Vector3(19.5,y-.56,z-2.1-h)
		g.tube(a,b,.038+h*.013,Build.DARK)


static func ceiling_ducts(g: Geometry) -> void:
	Build.elbow(g,Vector3(-21.4,7.8,43.0),Vector3(-21.4,7.8,27.7),
		Vector3(16.9,11.65,20.0),1.92,7.6,Color("#6a6b60"))
	Build.elbow(g,Vector3(21.4,6.35,45.1),Vector3(21.4,6.35,19.6),
		Vector3(-16.7,8.76,3.8),2.29,8.9,Color("#62665c"))
	Build.elbow(g,Vector3(12.3,13.2,44),Vector3(12.3,13.2,7.0),
		Vector3(-20.0,12.2,-17.4),2.11,8.5,Color("#6b7168"))
	Build.elbow(g,Vector3(-20.2,9.6,-10.4),Vector3(-20.2,9.6,-24.9),
		Vector3(15.6,11.5,-35.0),1.67,6.5,Color("#545952"))
	for k in 3:
		var x := 5.6 + k*.73
		Build.elbow(g,Vector3(x,12.6+k*.25,48.5),Vector3(x,12.6+k*.25,-43.1),
			Vector3(x,5.6,-43.1),.21+k*.026,2.55,Build.WORN)
	for z: float in [38,25,9,-8,-24,-40]:
		g.beam(Vector3(-18.7,17.6,z),Vector3(15,17.6,z),.17,.31,Build.IRON)
		g.tube(Vector3(12.0,17.7,z),Vector3(12.0,14.58,z),.11,Build.DARK)



static func service_ribs(g: Geometry, z: float, index: int) -> void:
	var base := Vector3(-21.2,-.13,z-4.3)
	Build.hatch(g,base,1.46,2.36,PI*.5)
	for i in 4:
		var y := 3.4+i*.26
		var start := Vector3(-22.52,y,z+4.8)
		var finish := Vector3(-22.53,y,z-5.6)
		g.tube(start,finish,.043,Build.WORN)
		g.box(Vector3(-22.42,y,z+2.61),Vector3(.19,.14,.46),Build.IRON)
	for leg: int in [-1,1]:
		var support_z := z+leg*1.37+2.68
		g.beam(Vector3(20.7,4.46,support_z),Vector3(14.7,4.46,support_z),.30,.35,Build.WORN)
		g.beam(Vector3(20.7,.94,support_z),Vector3(14.70,4.44,support_z),.24,.33,Build.IRON)
	if index%2==0:
		for zr: float in [1.11,1.63]:
			g.tube(Vector3(13.86,4.2,z+zr),Vector3(13.86,-1.1,z+zr),.037,Build.WORN)
		for rung in 17:
			var p := Vector3(13.87,-.87+rung*.30,z+1.11)
			g.tube(p,p+Vector3(0,0,.52),.028,Build.WORN)
	for lane in 4:
		var a := Vector3(-21.9,14.25+lane*.16,z+6.3-lane*.60)
		var b := Vector3(18.1,15.87-lane*.21,z-4.5+index*.29)
		Build.catenary(g,a,b,3.3+lane*.69,.037+lane*.006,Build.DARK)
