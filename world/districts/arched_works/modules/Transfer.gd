extends RefCounted

const G := preload("../kit/Geometry.gd")
const A := preload("../kit/Parts.gd")
const WALL := Color("#777f82")
const COLD := Color("#a0a9ab")
const BLUE := Color("#424b52")
const FRAME := Color("#636970")
const LIGHT := Color("#dbe6ef")


static func build(room: Node3D, seed_value: int, solids: bool) -> void:
	var rng := A.generator(seed_value,"Transfer")
	var start_side := -1.0 if rng.randi_range(0,1)==0 else 1.0
	var cross_z := rng.randf_range(-17.2,-7.0)
	var half := 24.30
	var rise := rng.randf_range(2.8,4.8)
	var begin := start_side*half
	var offset_landing := rng.randi_range(0,1)==1
	var path: Array[Vector3] = [Vector3(begin,0,39),Vector3(begin,0,13),
		Vector3(begin,rise,-3.7), Vector3(begin,rise,cross_z),Vector3(-begin,rise,cross_z),
		Vector3(-begin,rise,cross_z-8.0)]
	if offset_landing:
		var balcony := -begin*.64
		path.append(Vector3(balcony,rise,cross_z-8.0))
		path.append(Vector3(balcony,rise,cross_z-12.3))
		path.append(Vector3(balcony,rise-2.7,-34.4))
		path.append(Vector3(balcony,rise-2.7,-38.0))
	path.append(Vector3(-begin,rise-2.7,-38.0))
	path.append(Vector3(-begin,rise-2.7,-46.3))
	A.route(room,path,3.48,solids,FRAME)
	var shell := G.new()
	shell.box(Vector3(0,-41,0),Vector3(70,3,111),BLUE)
	for side: float in [-1,1]:
		shell.box(Vector3(side*32.0,7,0),Vector3(3.5,96,110),BLUE)
		shell.box(Vector3(side*20.5,49.0,0),Vector3(25.4,2.2,110),COLD)
	for z: float in [-54.5,54.5]:
		shell.box(Vector3(0,6,z),Vector3(67,90,2.2),WALL)
	# Diffuse light above a narrow, enclosed clerestory.
	shell.box(Vector3(0,56.5,0),Vector3(68,.42,110),LIGHT,Basis.IDENTITY,false,.56,.69)
	A.batch(room,"ClerestoryHull",shell,false,false)

	var signature: Array = [start_side,snappedf(cross_z,.001),snappedf(rise,.001),offset_landing]
	for i in 7:
		var bay := G.new()
		var z := -47.8+i*15.9+rng.randf_range(-1.7,1.7)
		var mantle := rng.randf_range(10.2,13.55)
		var sidelip := rng.randi_range(0,2)
		signature.append([snappedf(z,.001),snappedf(mantle,.001),sidelip])
		for side: float in [-1,1]:
			var x := side*(33.3+rng.randf_range(-.42,.75))
			var width := rng.randf_range(5.9,8.35)
			var spring := 5.0+rng.randf_range(-4.4,6.85)
			bay.box(Vector3(x,-1.5,z),Vector3(width,77.6,mantle),WALL.darkened(float(sidelip)*.060))
			bay.box(Vector3(x-side*1.2,11.1,z+mantle*.38),
				Vector3(width+1.8,55.8,2.14),COLD.darkened(.19))
			A.arc(bay,Vector3(side*27.3,spring,z),mantle*.36,mantle*.66,1.01,1.88,PI*.5,
				COLD.darkened(.13),18)
			for row in 7:
				var y := -28+row*10.5+rng.randf_range(-.72,.72)
				var rail := Vector3(x-side*(width*.5+.60),y,z)
				var ledge := Vector3(1.85,.39,mantle*.89)
				bay.box(rail,ledge,BLUE)
				A.railing(bay,rail+Vector3(-side*.75,.22,-ledge.z*.5),rail+Vector3(-side*.75,.22,ledge.z*.5),false)
				for w in 5:
					if rng.randf() < .23:
						continue
					var p := rail+Vector3(side*.57,rng.randf_range(1.35,3.3),-mantle*.35+w*mantle*.16)
					A.buried_window(bay,p,Vector2(.47+rng.randf_range(0,.45),.75),-side*PI*.5,
						.19 if rng.randf()<.65 else .0,Color("#aab9c0"))
			for wire in 3:
				var p := Vector3(x-side*width*.55,-36,z-mantle*.28+wire*.32)
				var q := Vector3(p.x,27.6,p.z+wire*.08)
				A.duct(bay,[p,q],.075+wire*.031,BLUE,7.0)
		if i%2==0:
			var base := 30.0 if i%4==2 else 20.0
			A.arc(bay,Vector3(0,base,z),24.8,rng.randf_range(13.0,17.4),2.40,
				3.62 if sidelip==0 else 2.27,0,COLD.darkened(.08))
		var span_y := 13.9 + (i%3)*10.25
		var offset := (sidelip-1)*3.2
		A.bridge(bay,Vector3(-27.5,span_y,z+offset),Vector3(27.5,span_y,z-offset),
			rng.randf_range(3.85,6.10),false,true,.0,FRAME)
		if i%3 != 1:
			A.bridge(bay,Vector3(-27.5,-12.5-i*.96,z-1.09),Vector3(27.5,-12.1-i*.96,z+2.3),
				2.64,false,true,.0,BLUE)
		A.batch(room,"TransferBays%02d"%i,bay,false)
		if i%2==0:
			A.light(room,Vector3(0,39.0,z),Color("#d6e8f5"),46.5,1.13)
	var ducts := G.new()
	for side: float in [-1,1]:
		A.elbow(ducts,Vector3(side*28,-30.5,46),Vector3(side*28,-9.9,40),
			Vector3(side*25.0,-9.0,-50.1),1.67,6.9,BLUE)
		for k in 9:
			var z := 41.8-k*10.2
			ducts.beam(Vector3(side*31.9,-9.3,z),Vector3(side*23.4,-9.3,z),.68,.81,FRAME)
	A.batch(room,"TransferTrunkLines",ducts,false)
	A.light(room,Vector3(begin,7.8,28.6),Color("#d7e7ed"),20.6,1.11)
	A.light(room,Vector3(0,-18.0,-21.0),Color("#a5bfc5"),36.2,.92)
	A.end_sign(room,path[-1]+Vector3(0,0,-1.54),"TRANSFER TO ROUTE 17")
	room.set_meta("layout_signature",hash(signature))
	room.set_meta("route_variant",int(offset_landing))
	if offset_landing:
		A.marker(room,"Alternate",Vector3(-begin*.64,rise+1.68,cross_z-10.7),
			Vector3(-begin*.96,rise+2.9,-41.0))
	A.marker(room,"Eye",Vector3(begin-start_side*.79,1.68,34.7),Vector3(-begin*.77,28.0,-20.5))
	A.marker(room,"Detail",Vector3(begin*.33,rise+1.68,cross_z),Vector3(-begin*.91,18.5,-35.0))
