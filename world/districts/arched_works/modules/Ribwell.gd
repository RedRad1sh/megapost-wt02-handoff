extends RefCounted

const G := preload("../kit/Geometry.gd")
const A := preload("../kit/Parts.gd")
const CONCRETE := Color("#838078")
const LIMESTONE := Color("#a6a397")
const DUCT := Color("#3b4341")
const EDGE := Color("#5d6158")


static func build(room: Node3D, seed_value: int, solids: bool) -> void:
	var rng := A.generator(seed_value,"Ribwell")
	var side := -1.0 if rng.randi_range(0,1)==0 else 1.0
	var layout := rng.randi_range(0,2)
	var run := 11.0 + layout*2.4
	var rise := rng.randf_range(4.0,5.3)
	var lane := 11.5*side
	var path: Array[Vector3] = [Vector3(lane,0,18), Vector3(lane,0,6.0),
		Vector3(lane,rise,6.0-run),Vector3(lane,rise,-15.2),
		Vector3(-lane,rise,-15.2),Vector3(-lane,rise,-12.0),Vector3(-lane,rise+3.30,-3.2),
		Vector3(-lane,rise+3.30,7.0)]
	A.route(room,path,2.52,solids,LIMESTONE.darkened(.31))
	var signature: Array = [side,layout,snappedf(rise,.001)]
	var shell := G.new()
	for sign_value: float in [-1,1]:
		shell.box(Vector3(sign_value*16.5,-9.0,0),Vector3(2.7,91,55.2),CONCRETE)
	shell.box(Vector3(0,-9,-27),Vector3(33,91,2.4),EDGE)
	shell.box(Vector3(0,-54.0,0),Vector3(36,2.8,56),A.SHELL)
	A.batch(room,"ShaftShell",shell,false,false)

	for i in 5:
		var g := G.new()
		var z := 20.9-i*10.3+rng.randf_range(-1.22,1.22)
		var rib_y := rng.randf_range(8.0,15.0)
		var rib_depth := rng.randf_range(2.35,4.35)
		var arch_height := rng.randf_range(11.0,15.0)
		signature.append([snappedf(z,.001),snappedf(rib_y,.001),snappedf(arch_height,.001)])
		for side_wall: float in [-1,1]:
			g.box(Vector3(side_wall*14.98,-8.4,z),Vector3(2.19,89,2.85),CONCRETE.darkened(.17))
			for lift in 6:
				var y := -44.0+lift*13.5+rng.randf_range(-2.1,2.1)
				g.box(Vector3(side_wall*13.62,y,z),Vector3(.60,1.72,3.42),LIMESTONE.darkened(.21))
				var parallel := -z*.14+3.3
				g.box(Vector3(side_wall*15.03,y+2.0,z+parallel),Vector3(.32,rng.randf_range(1.6,4.8),.25),A.DARK)
				var n := z+3.9
				g.beam(Vector3(side_wall*15.07,y-2.3,n),Vector3(side_wall*14.99,y-5.5,n+.7),.042,.068,A.DARK)
			for tower in 3:
				var x := side_wall*(14.67-tower*.31)
				g.tube(Vector3(x,-46,z+.7+tower*.42),Vector3(x,29,z+.7+tower*.42),.05,DUCT)
		A.arc(g,Vector3(0,rib_y,z),13.30,arch_height,2.1,rib_depth,0,LIMESTONE.darkened(.09))
		A.arc(g,Vector3(0,-34.5+i*1.4,z),13.10,9.7,1.73,2.18,0,EDGE)
		if i%2==0:
			A.bridge(g,Vector3(-14,rib_y+8,z-2.98),Vector3(14,rib_y+7.5,z-2.98),1.33,false,true,0,EDGE)
			A.catenary(g,Vector3(-14.5,7.25,z+2.9),Vector3(14.5,4.4,z+2.9),3.71,.038,DUCT)
		A.batch(room,"VaultBay%02d"%i,g,false)

	var trunks := G.new()
	for i in 3:
		var x := -side*(5.6+i*3.1)
		var shifted := float(i)*2.25
		var runline := A.curve(Vector3(x,-50,-23+shifted),Vector3(x,16,-20+shifted),
			Vector3(x+side*3.9,31,-25+shifted),Vector3(x+side*5.7,34,-26+shifted),23)
		A.corrugated(trunks,runline,1.38+i*.15,DUCT,.58)
		for height: float in [-33,-10,6.7,21.0]:
			trunks.beam(Vector3(-side*15,height,-19+shifted),Vector3(x,height,-19+shifted),
				.43,.65,EDGE)
			trunks.box(Vector3(-side*14.55,height,-19+shifted),Vector3(.70,1.85,.93),A.IRON)
	for y: float in [-24.0,-9.7,18.0,32.0]:
		var z := -23.6+(y+24.0)*.18
		for i in 4:
			A.catenary(trunks,Vector3(-14.95,y+i*.61,z),Vector3(14.95,y-2+i*.58,z-6),
				4.4+i*.75,.05,DUCT)
	for x: float in [-8.6,1.2,7.2]:
		A.buried_window(trunks,Vector3(x,11.8,-25.68),Vector2(1.35,9.9),0,.50)
	A.batch(room,"RisersAndWasteLines",trunks,false)
	A.light(room,Vector3(0,20,-13.7),Color("#dce4ce"),40.,1.10)
	A.light(room,Vector3(lane,4.1,0),Color("#e3e8cc"),14.,1.10)
	A.light(room,Vector3(lane*.65,-23,-16.4),Color("#c2ccc3"),24.,.91)
	A.end_sign(room,path[-1]+Vector3(0,0,1.12),"STAIR DISCHARGE",PI)
	room.set_meta("layout_signature",hash(signature))
	A.marker(room,"Eye",path[0]+Vector3(0,1.68,-1.6),Vector3(lane*.18,5.8,-17))
	A.marker(room,"Detail",Vector3(lane*.65,rise+1.68,-15.2),Vector3(-lane*.68,9.8,-11.8))
