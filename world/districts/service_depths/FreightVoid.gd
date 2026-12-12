extends RefCounted

const Geometry := preload("res://world/districts/service_depths/DepthGeometry.gd")
const A := preload("res://world/districts/service_depths/DepthArchitecture.gd")
const DEEP := Color("#272d2b")
const FRAME := Color("#575d50")
const RIB := Color("#7d7d69")
const SICK := Color("#bcc6a2")
const WALL_X := 58.0
const WALL_Z := 64.0


static func build(room: Node3D, seed_value: int, solids: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(hash(Vector2i(seed_value, 815)))
	var turn_z := float(rng.randi_range(-35,-24))
	var through: Array[Vector3] = [Vector3(-45,0,49),Vector3(-45,0,turn_z),
		Vector3(-13,0,turn_z),Vector3(-13,0,turn_z+7.0),Vector3(44,0,turn_z+7.0),
		Vector3(44,0,-47)]
	var signature: Array = [turn_z]
	route(room, through, solids)
	var casing := Geometry.new()
	for side: int in [-1,1]:
		casing.box(Vector3(side*WALL_X,-115,0),Vector3(2.0,327,130),DEEP)
		casing.box(Vector3(0,-115,side*WALL_Z),Vector3(118,327,2.4),DEEP)
		for z: float in [-57.0,-20.5,16.2,55.5]:
			casing.box(Vector3(side*54.8,-113,z),Vector3(5.8,324,3.45),A.SHELL)
		for x: float in [-47.5,-23.4,9.5,35.9,53.0]:
			casing.box(Vector3(x,-114,side*61.0),Vector3(4.8,325,4.4),A.SHELL)
	casing.box(Vector3(0,48.6,0),Vector3(120,1.2,131),Color("#303531"))
	casing.box(Vector3(0,-277.8,0),Vector3(120,2.4,131),A.SHELL)
	for i in 8:
		var z := -55.0 + i*15.8
		A.bridge(casing,Vector3(-55,44.0,z),Vector3(55,44.0,z),3.1,false,false,0,FRAME)
	A.batch(room,"StructuralShell",casing,false,false)

	var y := 28.0
	for tier in 15:
		var height := rng.randf_range(13.5,23.0)
		var depth := rng.randf_range(3.7,8.4)
		var center := y - height*.53
		var shape := rng.randi_range(0,2)
		signature.append([snappedf(y,.001),snappedf(height,.001),snappedf(depth,.001),shape])
		var g := Geometry.new()
		gallery_band(g,center,height,depth,tier,rng)
		distant_links(g,center,height,tier,rng)
		A.batch(room,"FreightTier%02d"%tier,g,false,false)
		y -= height

	var cranes := Geometry.new()
	for x: float in [-31,-23.5,26,39.0]:
		var z := rng.randf_range(-42,30)
		var floor := rng.randf_range(-197,-52)
		var width := rng.randf_range(4.65,7.35)
		signature.append([snappedf(z,.01),snappedf(floor,.01),snappedf(width,.01)])
		guide_tower(cranes,Vector3(x,floor,z),width)
	A.batch(room,"SkipHoists",cranes,false,false)
	var feeder := Geometry.new()
	feeder_crown(feeder, -113.0, 13.1, -38.0, .90)
	feeder_crown(feeder, -201.0, 17.2, 8.4, 1.10)
	A.batch(room,"LowerTransferPlant",feeder,false,false)
	var rim := Geometry.new()
	for side: float in [-1,1]:
		for q: float in [-43,-25,5,39]:
			var a := Vector3(side*55,-37,q)
			var b := Vector3(side*38,18.2,q-6.0)
			rim.beam(a,b,.98,1.42,A.DARK)
			rim.beam(a+Vector3(0,.49,.56),b+Vector3(0,.49,.56),.19,.21,RIB)
	A.batch(room,"LoadArches",rim,false,false)

	A.light(room,Vector3(-39,7.4,37),Color("#d6dcc8"),29.0,1.17)
	A.light(room,Vector3(-37.8,2.38,20.08),Color("#e3dbb8"),8.4,1.37)
	A.light(room,Vector3(-40,9,-16),Color("#e0d9b8"),27.0,.87)
	A.light(room,Vector3(28,9,-25),Color("#dce4ce"),32.0,1.08)
	A.light(room,Vector3(13,-100,-37),Color("#c9d2ab"),69,1.73)
	A.light(room,Vector3(27,-174,-20),Color("#e3e8c7"),81,2.24)
	A.light(room,Vector3(-13,-237,7),Color("#bfcdb1"),75.0,1.24)
	A.label(room,Vector3(44,3.79,-49.36),"FREIGHT  /  LOWER ACCESS",.38)

	room.set_meta("layout_signature", hash(signature))
	room.set_meta("route", PackedVector3Array(through))
	room.set_meta("access_deck", PackedVector3Array([Vector3(-45,0,21.2),Vector3(-38.48,0,21.2)]))
	A.marker(room,"Entry",through[0],Vector3(-45,0,18))
	A.marker(room,"Exit",through[-1],Vector3(44,0,-50))
	A.marker(room,"ViewLedge",Vector3(-38.47,1.68,21.2),Vector3(43,-53,-7.0))
	A.marker(room,"ViewSpan",Vector3(-8.2,1.68,turn_z+7.2),Vector3(44,-8.3,-54))
	A.marker(room,"ViewStructure",Vector3(-31,8.2,42),Vector3(17,-111,-36))


static func route(room: Node3D, points: Array[Vector3], solids: bool) -> void:
	var g := Geometry.new()
	for i in points.size()-1:
		A.bridge(g, points[i], points[i+1], 4.1, true, i != 0, 2.02, A.IRON)
	lookout(g,points[1].z)
	for i in range(1,points.size()-1):
		A.landing(g,points[i],4.10,4.10,true,A.IRON)
		var before := (points[i-1]-points[i]).normalized()
		var after := (points[i+1]-points[i]).normalized()
		var p := points[i]-(after+before)*1.90
		A.railing(g,p,p+after*2.90,true,.01)
		A.railing(g,p,p+before*2.90,true,.01)
		var q := points[i]+(after+before)*1.88
		g.box(q+Vector3.UP*.43,Vector3(.19,.86,.19),A.WORN,Basis.IDENTITY,true)
	A.landing(g,Vector3(-45,0,50.1),4.1,5.95,true)
	A.landing(g,Vector3(44,0,-48.4),4.10,5.90,true)
	A.hatch(g,Vector3(44,0,-49.55),2.40,3.26)
	g.collider(Vector3(44,1.3,-49.61),Vector3(4.11,2.6,.24))
	A.railing(g,Vector3(-46.91,0,52.75),Vector3(-43.09,0,52.75),true)
	A.railing(g,Vector3(-46.91,0,52.75),Vector3(-46.91,0,46.75),true)
	A.railing(g,Vector3(-43.09,0,52.75),Vector3(-43.09,0,46.75),true)
	for x: float in [42.1,45.9]:
		A.railing(g,Vector3(x,0,-44.9),Vector3(x,0,-50),true)
	for k in 20:
		var z := 48.8-k*4.44
		if z < points[1].z + 1:
			break
		var long := k%2==0
		var depth := 3.51 if long else 2.3
		g.beam(Vector3(-56.6,-depth,z),Vector3(-43.1,-.58,z),.33,.49,FRAME)
		g.beam(Vector3(-56.6,-.52,z),Vector3(-43.1,-.52,z),.19,.24,RIB)
		var vest := Vector3(-47.02,2.42,z)
		if k%3==0:
			g.box(vest,Vector3(.41,.14,1.86),A.LIGHT,Basis.IDENTITY,false,.61,.67)
			g.box(vest+Vector3(-.09,.10,0),Vector3(.53,.15,2.15),A.DARK)
	for x: float in [-33,-7,19,38]:
		var cross_z := points[1].z if x < -13 else points[3].z
		for dz: float in [-1.76,1.76]:
			g.tube(Vector3(x,.04,cross_z+dz),Vector3(x,46,cross_z+dz),.068,A.IRON)
			g.box(Vector3(x,1.31,cross_z+dz),Vector3(.23,.64,.23),A.WORN)
	# Top of a nearby call box and exposed municipal conduit frame the ledge.
	g.box(Vector3(-47.18,1.21,30.9),Vector3(.42,2.42,2.57),A.SHELL)
	g.box(Vector3(-46.93,1.51,30.1),Vector3(.16,.93,.59),A.IRON)
	g.box(Vector3(-46.82,1.63,30.13),Vector3(.067,.092,.19),A.LIGHT,Basis.IDENTITY,false,.55,.77)
	g.tube(Vector3(-47,2.0,30.58),Vector3(-47,5.71,30.58),.066,A.WORN)
	A.batch(room,"WalkableRoute",g,solids)


static func lookout(g: Geometry, turn_z: float) -> void:
	A.railing(g,Vector3(-46.86,0,46.9),Vector3(-46.86,0,turn_z+2.0),true)
	A.railing(g,Vector3(-43.14,0,46.9),Vector3(-43.14,0,25.0),true)
	A.railing(g,Vector3(-43.14,0,18.6),Vector3(-43.14,0,turn_z+2.0),true)
	A.landing(g,Vector3(-40.58,0,21.8),5.28,6.59,true,Color("#6b685c"))
	for z: float in [18.57,25.03]:
		A.railing(g,Vector3(-43.19,0,z),Vector3(-38.01,0,z),true,.02)
		g.beam(Vector3(-47.08,-5.45,z),Vector3(-38.09,-.51,z),.37,.45,A.DARK)
	A.railing(g,Vector3(-38.04,0,18.53),Vector3(-38.04,0,25.07),true,.02,.94)
	for i in 8:
		var z := 18.85+i*.80
		g.beam(Vector3(-43.1,.013,z),Vector3(-38.10,.013,z),.042,.038,A.DARK)
	g.box(Vector3(-39.15,.029,22.5),Vector3(.25,.057,2.55),A.MARK,Basis.IDENTITY,false,.58)
	g.box(Vector3(-37.99,1.25,24.02),Vector3(.10,.20,.25),SICK,Basis.IDENTITY,false,.59,.68)


static func gallery_band(g: Geometry, middle: float, height: float, depth: float,
		tier: int, rng: RandomNumberGenerator) -> void:
	var below := middle < -82.0
	var steel := RIB if below else FRAME
	for wall in 4:
		var flat := wall < 2
		var side := -1.0 if wall%2==0 else 1.0
		var width := 110.0 if flat else 106.0
		var slots := 10 if flat else 9
		var step_m := width / slots
		var finish := A.SHELL.lerp(RIB,.29 if below else .10)
		# The two halves of a tier use different platform setbacks.
		for i in slots:
			if rng.randf() < .15:
				continue
			var at := -width*.5 + (i+.5)*step_m
			var shift := rng.randf_range(-1.6,1.45)
			var local_depth := depth+rng.randf_range(-1.4,2.0)
			var tier_y := middle + shift
			var plate := wall_point(flat,side,at,tier_y,local_depth*.5)
			var dims := Vector3(local_depth,.69,step_m*.95) if flat else Vector3(step_m*.95,.69,local_depth)
			g.box(plate,dims,finish)
			var left := at-step_m*.49
			var right := at+step_m*.49
			var low := tier_y-height*.48
			var cap := tier_y+height*.46
			var out := wall_point(flat,side,at,tier_y+1.65,local_depth)
			g.beam(wall_point(flat,side,left,tier_y+1.10,local_depth),
				wall_point(flat,side,right,tier_y+1.10,local_depth),.080,.091,steel)
			g.beam(wall_point(flat,side,left,tier_y-.88,local_depth),
				wall_point(flat,side,right,tier_y-.88,local_depth),.25,.24,steel)
			for upright in 3:
				var along := left + upright*step_m*.48
				var foot := wall_point(flat,side,along,tier_y-.7,local_depth)
				var top := wall_point(flat,side,along,tier_y+1.13,local_depth)
				g.beam(foot,top,.086,.08,steel)
			var motif := (tier+wall*2+i)%5
			if motif < 3:
				for k in 2:
					var along := left+.74+k*step_m*.65
					var collar := wall_point(flat,side,along,tier_y,local_depth*.96)
					g.beam(collar,wall_point(flat,side,along,low,1.1),.22,.24,steel)
					g.beam(collar-Vector3.UP*.36,wall_point(flat,side,along,cap,.76),.15,.17,steel)
				if motif==1:
					g.beam(wall_point(flat,side,left,tier_y-.40,local_depth),
						wall_point(flat,side,right,low,local_depth*.62),.24,.29,steel)
			else:
				var facing := wall_point(flat,side,at,tier_y+2.9,2.48)
				var walls := Vector3(2.25,5.78,step_m*.73) if flat else Vector3(step_m*.73,5.78,2.25)
				g.box(facing,walls,finish)
				for row in 3:
					for column in 5:
						if rng.randf() < .23:
							continue
						var p := wall_point(flat,side,at+(column-2)*.95,tier_y+1.55+row*1.15,3.67)
						var glass := Vector3(.11,.74,.65) if flat else Vector3(.65,.74,.11)
						g.box(p,glass,Color("#bfc3a0") if below else Color("#919783"),
							Basis.IDENTITY,false,.59,.43 if (row+column)%4==0 else .12)
			if below and motif == 4 and (i+wall)%4 == 1:
				for bar in 2:
					var u := at+(bar-.5)*step_m*.57
					var lum := wall_point(flat,side,u,tier_y-1.66,local_depth+.08)
					g.box(lum,Vector3(.15,.11,step_m*.46) if flat else Vector3(step_m*.46,.11,.15),
						SICK,Basis.IDENTITY,false,.66,.48)
			if (i+tier+wall)%3 == 0:
				g.box(out,Vector3(.27,.08,.74) if flat else Vector3(.74,.08,.27),
					SICK,Basis.IDENTITY,false,.57,.51)
		# Conduit pairs fixed to a different setback from the catwalks.
		for stack in 3:
			var along := -38+stack*36.5+(wall-1)*.88
			for offset: float in [-.94,.84]:
				var a := wall_point(flat,side,along+offset,middle-height*.5,depth*.46)
				var b := wall_point(flat,side,along+offset,middle+height*.52,depth*.46)
				g.tube(a,b,.33 if stack==2 else .21,steel)
				g.tube(a+Vector3.UP*2.40,a+Vector3.UP*2.65,.46 if stack==2 else .32,A.WORN)


static func wall_point(flat: bool, side: float, at: float, h: float, inward: float) -> Vector3:
	return Vector3(side*(WALL_X-inward),h,at) if flat else Vector3(at,h,side*(WALL_Z-inward))


static func distant_links(g: Geometry, center: float, height: float, tier: int,
		rng: RandomNumberGenerator) -> void:
	var span_y := center + height*.22
	var z := rng.randf_range(-50,51)
	var lift := rng.randf_range(-2.15,2.15)
	if tier%3 != 2:
		A.bridge(g,Vector3(-54,span_y,z),Vector3(54,span_y,z+lift),
			rng.randf_range(1.65,3.51),false,true,0,FRAME if tier < 5 else RIB)
	if tier%3 != 1:
		var x := rng.randf_range(-37,39)
		A.bridge(g,Vector3(x,span_y-3.10,59),Vector3(x-lift*2,span_y-3.10,-58),
			rng.randf_range(1.53,2.40),false,false,0,FRAME)
	var x1 := rng.randf_range(-45,44)
	var x2 := x1+(-1.0 if x1>0 else 1.0)*rng.randf_range(11,32)
	var z1 := 54.0 if tier%2==0 else -54.0
	var a := Vector3(x1,center-height*.40,z1)
	var b := Vector3(x2,center+height*.41,z1*.60)
	g.beam(a,b,1.40,1.21,A.SHELL)
	g.beam(a+Vector3(.72,-.31,0),b+Vector3(.72,-.31,0),.19,.16,RIB)


static func guide_tower(g: Geometry, center: Vector3, width: float) -> void:
	var y0 := -270.0
	var y1 := 46.0
	var top := center.y + 3.95
	for x: float in [-1,1]:
		for z: float in [-1,1]:
			var at := Vector3(center.x+x*width*.5,0,center.z+z*width*.43)
			g.beam(at+Vector3.UP*y0,at+Vector3.UP*y1,.18,.22,FRAME)
			g.tube(at+Vector3(.16,y0,0),at+Vector3(.16,y1,0),.067,A.DARK)
	for k in 40:
		var y := y0+7.95*k
		var p := Vector3(center.x,y,center.z)
		var a := p+Vector3(-width*.5,0,-width*.43)
		var b := p+Vector3(width*.5,0,-width*.43)
		var c := p+Vector3(width*.5,0,width*.43)
		var d := p+Vector3(-width*.5,0,width*.43)
		for edge: Array in [[a,b],[b,c],[c,d],[d,a]]:
			g.beam(edge[0],edge[1],.16,.17,FRAME)
		if k%2==0:
			g.beam(a,b+Vector3.UP*7.95,.095,.096,FRAME)
			g.beam(c,d+Vector3.UP*7.95,.095,.096,FRAME)
	g.box(Vector3(center.x,center.y-.19,center.z),Vector3(width,.50,width*.87),A.IRON)
	g.box(Vector3(center.x,top,center.z),Vector3(width+.24,.47,width*.88),FRAME)
	for side: float in [-1,1]:
		var front := center.z+side*width*.45
		for k in 7:
			var at := center.x+width*(k/6.0-.50)
			g.box(Vector3(at,center.y+1.95,front),Vector3(.12,3.90,.17),RIB)
		g.box(Vector3(center.x,center.y+1.96,front),Vector3(width,.15,.19),FRAME)
		g.box(Vector3(center.x,top-.37,front),Vector3(width*.32,.094,.13),
			A.LIGHT,Basis.IDENTITY,false,.58,.48)


static func feeder_crown(g: Geometry, y: float, x: float, z: float, scale_m: float) -> void:
	var core := Vector3(x,y,z)
	var legs := [Vector3(-11,0,-10),Vector3(11,0,-10),Vector3(-11,0,10),Vector3(11,0,10)]
	for corner: Vector3 in legs:
		var p := core+corner*scale_m
		g.beam(p-Vector3.UP*24.0,p+Vector3.UP*16.0, .72,.92,FRAME)
		g.beam(p-Vector3.UP*18.0,core+corner*1.47*scale_m+Vector3.UP*13.0,.36,.44,RIB)
		g.tube(p+Vector3.UP*8.3,p+Vector3.UP*13.0,.17,RIB)
	for row in 4:
		var at := core + Vector3.UP*(row*4.9-13.0)
		var width := (19.5+row*.70)*scale_m
		var depth := (18.1-row*.74)*scale_m
		g.box(at,Vector3(width,.82,depth),A.SHELL)
		for side: float in [-1,1]:
			var a := at + Vector3(-width*.5,.19,side*depth*.5)
			var b := at + Vector3(width*.5,.19,side*depth*.5)
			g.beam(a,b,.27,.47,RIB)
			A.railing(g,a,b,false)
			for k in 6:
				var point := a.lerp(b,(k+.5)/6.0)
				g.box(point+Vector3.UP*.81,Vector3(.64,.17,.20),
					SICK,Basis.IDENTITY,false,.61,.70 if (row+k)%4 != 2 else .22)
		for i in 4:
			var rx := at.x+(i-1.5)*width/5.0
			var start := Vector3(rx,at.y-1.92,at.z-depth*.38)
			var end := Vector3(rx,at.y-1.92,at.z+depth*.38)
			g.tube(start,end,.42,A.IRON)
	for side: float in [-1,1]:
		var start := core+Vector3(side*10.9,-2.7,-3.5)*scale_m
		var wall := Vector3(side*54.6,start.y,start.z+side*7.8)
		A.bridge(g,start,wall,2.72,false,true,0,RIB)
