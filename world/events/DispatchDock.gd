extends "res://world/city/CivilWorks.gd"
## Side loading berths on the unoccupied flank of an ordinary bridge.
## X runs along the span, Z points OUT from its old parapet.
const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const EDGE := 4.8
const JUMP := 2.15
const WIDTH := 5.2
const AXLE := EDGE+JUMP+WIDTH*0.5
const HALF_GATE := 2.6
const OPEN := 3.75
const RAIL := Color("#343d41")
const VENT := Vector3(3.35,5.92,2.95)

static func plan(b:Dictionary,roof:Dictionary,dock:Dictionary) -> Dictionary:
	if not C.DISTRICT_EVENTS or b.long or not roof.is_empty(): return {}
	if b.a in C.PINNED_LOTS or b.b in C.PINNED_LOTS: return {}
	if not dock.is_empty() and dock.a==b.a and dock.t==b.t and dock.axis==b.axis: return {}
	var length:=float(b.to)-float(b.from)
	if length<100.0 or length>214.0: return {}
	var k:Vector2i=b.a
	var s:Vector2i=b.b-k
	if not P.strut(k,s,b.t).is_empty(): return {}
	if P._drum_blocks(k,s,b.y) or P._drum_blocks(b.b,-s,b.y): return {}
	if P.lot(k).get("colossus",false) or P.lot(b.b).get("colossus",false): return {}
	var roll:=P.h5(k.x,k.y,int(b.t)*2+int(b.axis),11604)
	if b.t!=0 and roll%100>=38: return {}
	var side:=Vector2i(s.y,s.x)*(1 if roll&1 else -1)
	var x:=Vector3(s.x,0,s.y)
	var z:=Vector3(side.x,0,side.y)
	var origin:=x*float(b.from)+Vector3.UP*float(b.y)+Vector3(s.y,0,s.x)*float(b.lateral)+z*float(b.width)*0.5
	var stops:=[12.0,length-12.0]
	var gates:=[]
	for a:float in stops:
		gates.append(Vector2(float(b.from)+a-HALF_GATE,float(b.from)+a+HALF_GATE))
	return {"origin":origin,"side":side,"x":x,"z":z,"stops":stops,"gates":gates,"length":length,
		"centre":origin+x*length*0.5,"tone":P.lot(k).tint.lerp(P.lot(b.b).tint,0.5)}

func build() -> void:
	var old:=mesh.collide
	mesh.collide=false
	for a:float in q.stops:
		# The bridge ends exactly at Z=0. Only this cheek carries the apron.
		block(a-4.1,a+4.1,-1.26,0,0,EDGE,stone,Parts.DECK)
		var outlet:=point(Vector3(a,0,0)+VENT)
		mesh.tube(outlet-q.z*0.97,outlet-q.z*0.25,0.31,STEEL)
		mesh.tube(outlet-q.z*0.25,outlet-q.z*0.065,0.43,RAIL)
		mesh.tube(outlet-q.z*0.065,outlet,0.265,Color("#151c1d"),Parts.DARK,0.001)
		for sign_x:float in [-1,1]:
			var u:=a+sign_x*3.35
			block(u-0.75,u+0.75,0,7.88,0,1.98,cast)
			block(u-0.67,u+0.67,0,1.02,1.98,EDGE-0.12,shadow)
			block(u-0.49,u+0.49,1.02,1.21,2.1,EDGE-0.16,STEEL,Parts.METAL)
			block(u-0.48,u+0.48,1.15,6.99,-0.16,0,RAIL,Parts.METAL,false)
			for i in 4:
				block(u-0.31,u+0.31,1.42+i*0.24,1.5+i*0.24,-0.23,-0.16,STEEL,Parts.METAL,false)
			block(u-0.4,u+0.4,6.29,6.46,-0.22,-0.16,COLD,Parts.LAMP,false)
			mesh.beam(point(Vector3(u,-1.40,EDGE-0.5)),point(Vector3(u,-6.7,-0.9)),0.69,0.72,STEEL,Parts.METAL)
		# Twin housings leave a real pocket for the raised shutter.
		block(a-HALF_GATE,a+HALF_GATE,OPEN,7.88,0,0.43,shadow)
		block(a-HALF_GATE,a+HALF_GATE,OPEN,7.88,1.24,1.98,cast)
		block(a-4.41,a+4.41,7.88,8.48,-0.35,2.48,stone)
		block(a-2.28,a+2.28,4.35,5.45,-0.22,0,RAIL,Parts.METAL,false)
		for i in 7:
			var u:=a-1.89+0.59*i
			block(u,u+0.26,4.43,5.33,-0.31,-0.22,STEEL,Parts.METAL,false)
		block(a-2.41,a+2.41,-0.36,-0.23,EDGE,EDGE+0.08,COLD,Parts.LAMP,false)
	# Load path from the twin rails to the existing bridge truss. No walkable
	# ribbon across the takeoff gap. Shoes run below the freight deck.
	for dz:float in [-1.52,1.52]:
		var z:=AXLE+dz
		block(3.0,q.length-3.0,-2.36,-1.48,z-0.29,z+0.29,STEEL,Parts.METAL)
		block(3.0,q.length-3.0,-1.48,-1.29,z-0.41,z+0.41,RAIL,Parts.METAL)
	var n:=ceili((float(q.length)-12.0)/15.0)
	for i in n+1:
		var u:=lerpf(6.0,q.length-6.0,float(i)/n)
		block(u-0.49,u+0.49,-3.3,-2.36,-0.42,AXLE+2.56,shadow,Parts.METAL,false)
		mesh.beam(point(Vector3(u,-3.29,AXLE+1.91)),point(Vector3(u,-7.0,-0.94)),0.47,0.55,STEEL,Parts.METAL)
		if i%2==0:
			block(u-0.29,u+0.29,-3.10,-2.74,AXLE+2.56,AXLE+2.7,COLD,Parts.LAMP,false)
	mesh.collide=old
