extends RefCounted

const G := preload("../kit/Geometry.gd")
const A := preload("../kit/Parts.gd")
const SHELL := Color("#48514d")
const STEEL := Color("#6f746b")
const BANDS := Color("#929184")
const LIGHT := Color("#cfd8b5")
const RUST := Color("#76634e")


static func build(room: Node3D, seed_value: int, solids: bool) -> void:
	var rng := A.generator(seed_value,"RelayCore")
	var side := -1.0 if rng.randi_range(0,1)==0 else 1.0
	var u := side*18.8
	var balance := rng.randi_range(0,2)
	var rise := rng.randf_range(3.2,4.8)
	var b := -22.6-balance*2.8
	var path: Array[Vector3] = [Vector3(u,0,29.6),Vector3(u,0,13.3),Vector3(u,rise,-6.3),
		Vector3(u,rise,b),Vector3(-u,rise,b),Vector3(-u,rise,b+9.7),Vector3(-u,rise+4.60,b+24.2),
		Vector3(-u,rise+4.60,b+32.1)]
	A.route(room,path,3.09,solids,STEEL)
	var base := G.new()
	base.box(Vector3(0,-30.2,0),Vector3(64,3.0,101),A.DARK)
	base.box(Vector3(0,-23.6,0),Vector3(58.5,.10,96.0),Color("#959f83"),Basis.IDENTITY,false,.94,.18)
	base.box(Vector3(0,41.0,0),Vector3(64,2.30,101),A.DARK)
	for wall: float in [-1,1]:
		base.box(Vector3(wall*30.0,5.9,0),Vector3(2.83,70,102),SHELL)
		base.box(Vector3(0,5.9,wall*49.4),Vector3(59,70,2.15),SHELL)
	A.batch(room,"RelayChamber",base,false,false)
	var signature: Array = [side,balance,snappedf(rise,.001)]
	for bay in 6:
		var fittings := G.new()
		var z := -42.2+bay*15.9
		for wall: float in [-1,1]:
			fittings.box(Vector3(wall*27.0,2.9,z),Vector3(4.4,66,6.75),STEEL.darkened(.26))
			for ledge in 6:
				var y := -20.2+ledge*9.8+rng.randf_range(-1.16,1.23)
				var tint := STEEL.darkened(.16 if (ledge+bay)%3==0 else .0)
				fittings.box(Vector3(wall*24.95,y,z),Vector3(2.65,.52,7.56),tint)
				fittings.box(Vector3(wall*26.52,y+1.67,z+.80),Vector3(.66,2.95,4.87),SHELL)
				A.buried_window(fittings,Vector3(wall*26.14,y+1.98,z+.80),Vector2(2.56,.70),
					-wall*PI*.5,.19 if (ledge+bay)%2==0 else .0)
				for q: float in [-2.8,2.8]:
					fittings.beam(Vector3(wall*27.81,y-3.32,z+q),Vector3(wall*24.12,y-.46,z+q),
						.36,.52,RUST)
			for lane in 4:
				var q := Vector3(wall*(24.8+lane*.39),-23.6,z+2.6-lane*.57)
				A.elbow(fittings,q,q+Vector3(0,51.6-lane*.84,0),
					q+Vector3(-wall*5.9,52.4-lane*.84,3),.078+lane*.026,2.1,SHELL)
		if bay%2==0:
			A.bridge(fittings,Vector3(-26.5,23.5+bay*.93,z),Vector3(26.5,24.4+bay*.93,z-2.2),
				3.3,false,true,0,STEEL)
		A.batch(room,"SwitchgearWall%02d"%bay,fittings,false)
	# A wide central stack is surrounded by several different vessel assemblies.
	var cells := [Vector2(-5.4,3.8),Vector2(5.1,-7.1),Vector2(-6.2,-11.3),Vector2(6.8,9.6),Vector2(-5.7,16.3)]
	for i in cells.size():
		var assembly := G.new()
		var p: Vector2 = cells[i]
		var radius := 3.75 if i==0 else rng.randf_range(2.2,3.7)
		var shift := rng.randf_range(-1.05,1.20)
		var top := rng.randf_range(23.2,36.5)
		var major := (i+balance)%3
		var at := Vector3(p.x+shift,0,p.y)
		signature.append([snappedf(radius,.001),snappedf(shift,.001),snappedf(top,.001),major])
		vessel(assembly,at,radius,top,major,rng)
		attachments(assembly,at,radius,major,i)
		A.batch(room,"RelayStack%02d"%i,assembly,false)
	var buses := G.new()
	for k in 5:
		var s := float(k%3-1)
		var z := -15.3+k*6.6
		var h := 12.9+k*4.1
		var curve := A.curve(Vector3(-24.1,h+2.5,z+s*2.),Vector3(-9.7,h+1.1,z-1.9),
			Vector3(7.2,h-1.7,z+3.),Vector3(24.7,h+7.2,z+s*3.9),22)
		A.corrugated(buses,curve,.51+float(k%3)*.24,SHELL,.69,1.12)
	for k in 6:
		var z := -19.0+k*7.1
		A.catenary(buses,Vector3(13.9,-7.0+k*.55,z),Vector3(-14.1,-2.6+k*.31,z+4.9),
			2.65+k*.35,.089+.012*k,RUST)
	A.batch(room,"ReturnManifolds",buses,false)
	A.light(room,Vector3(u*.90,8.0,20.8),Color("#eff3da"),24.5,1.47)
	A.light(room,Vector3(-8.9,16.6,-16.2),Color("#cbdad2"),28.5,1.75)
	A.light(room,Vector3(1.8,-17.5,2.9),Color("#dce4b7"),29.5,1.65)
	A.light(room,Vector3(-u,12.5,3.0),Color("#d8deb0"),18.,.88)
	A.end_sign(room,path[-1]+Vector3(0,0,1.39),"RELAY ISOLATION",PI)
	room.set_meta("layout_signature",hash(signature))
	A.marker(room,"Eye",Vector3(u-side*.36,1.68,22.8),Vector3(-u*.31,7.8,-2.2))
	A.marker(room,"Detail",Vector3(u*.36,rise+1.68,b),Vector3(-u*.23,-1.7,9.3))


static func vessel(g: G, at: Vector3, radius: float, top: float, motif: int, rng: RandomNumberGenerator) -> void:
	var bottom := -22.6
	var rings := 5 if motif==0 else (8 if motif==1 else 6)
	var slice := (top-bottom)/rings
	for i in rings:
		var low := bottom+i*slice
		var high := low+slice
		var r := radius*(1.06 if i==0 or i==rings-1 else rng.randf_range(.83,1.04))
		var a := at+Vector3.UP*low
		var b := at+Vector3.UP*high
		var tint := STEEL if (i+motif)%3 != 0 else BANDS
		g.tube(a+Vector3.UP*.20,b-Vector3.UP*.10,r,tint)
		g.tube(b-Vector3.UP*.54,b+Vector3.UP*.20,radius*1.095,A.DARK)
		g.tube(b-Vector3.UP*.23,b-Vector3.UP*.11,radius*1.117,BANDS)
		g.tube(a+Vector3.UP*.20,a+Vector3.UP*.57,radius*1.04,SHELL)
		for k in 7:
			var t := k*TAU/7.0 + motif*.19
			var radial := Vector3(cos(t),0,sin(t))
			var q := a+radial*r+Vector3.UP*(slice*.55)
			g.beam(q-Vector3.UP*(slice*.40),q+Vector3.UP*(slice*.40),
				.17,.115,A.DARK)
			g.box(b+radial*radius*1.096-Vector3.UP*.23,Vector3(.26,.42,.29),STEEL)
		if i%2==motif%2:
			for k in 3:
				var x := (k-1)*radius*.44
				var p := at+Vector3(x,low+slice*.72,r*.97)
				g.box(p,Vector3(.28,.75,.41),A.SHELL)
				g.box(p+Vector3(0,.06,.23),Vector3(.15,.23,.09),LIGHT,
					Basis.IDENTITY,false,.57,.44)
	for i in 4:
		var q := float(i)*TAU/4.0 + motif*.27
		var radial := Vector3(cos(q),0,sin(q))
		var r := radius*(1.32+.135*(i%3))
		var a := at+radial*r+Vector3.UP*(6.8+i*2.26)
		var b := at+radial*r*1.18+Vector3.UP*(bottom+1.7)
		A.elbow(g,a-radial*radius*.95,a,b,.29+.13*(i%3),2.6,SHELL)
		var p := at+radial*radius*.89+Vector3.UP*(top*.61+i*1.35)
		var q2 := at+radial*(radius+1.98)+Vector3.UP*(top*.48-i*1.6)
		A.elbow(g,p,p+radial*1.95,q2,.24+.086*i,1.25,RUST)

static func attachments(g: G, at: Vector3, radius: float, motif: int, index: int) -> void:
	var direction := 1.0 if index%2==0 else -1.0
	var x := at.x + direction*(radius+.49)
	if motif == 1:
		var y := 11.4 if index%2==0 else 9.2
		var shell := Vector3(x,y,at.z+.8)
		g.box(shell,Vector3(4.7,6.5,7.0),STEEL,Basis.IDENTITY,false,.57)
		for h: float in [-3.32,3.33]:
			g.box(shell+Vector3(0,h,.0),Vector3(4.98,.34,7.38),A.DARK)
		for k in 5:
			var q := shell+Vector3(direction*2.38,-1.9+k*.74,2.17)
			g.box(q,Vector3(.101,.123,1.63),A.DARK)
		A.buried_window(g,shell+Vector3(direction*2.40,1.52,-.91),
			Vector2(2.8,.67),direction*PI*.5,.28)
		for dx: float in [-.72,.83,1.67]:
			var q := shell+Vector3(direction*dx,-3.18,2.1)
			A.elbow(g,q,q+Vector3(0,-3.90,0),q+Vector3(0,-4.35,-3.27),.20,1.5,RUST)
	elif motif == 2:
		var y := -4.8 if index%2==1 else 15.1
		var origin := Vector3(x,y,at.z+1.4)
		g.tube(origin+Vector3(0,-4.1,0),origin+Vector3(0,3.5,0),1.47,STEEL)
		for h: float in [-3.79,-2.2,1.6,3.26]:
			g.tube(origin+Vector3(0,h-.145,0),origin+Vector3(0,h+.145,0),1.58,A.DARK)
		for i in 3:
			var q := origin+Vector3(direction*.70,3.10,-.52+i*.46)
			A.elbow(g,q,q+Vector3(direction*2.94,1.2,0),q+Vector3(direction*2.44,7.7,0),
				.19+i*.033,1.35,RUST)
	else:
		var mount := Vector3(at.x,22.7,at.z)
		g.tube(mount-Vector3.UP*.59,mount+Vector3.UP*.71,radius*1.42,A.DARK)
		g.tube(mount+Vector3.UP*.41,mount+Vector3.UP*.72,radius*1.46,STEEL)
		for j in 10:
			var ang := j*TAU/10.0
			var q := Vector3(cos(ang),0,sin(ang))
			g.beam(mount+q*radius*1.38,mount+q*radius*.94-Vector3.UP*2.69,.22,.28,RUST)
