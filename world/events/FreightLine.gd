extends "res://world/city/CivilWorks.gd"
## The bridge owner builds both landing cuts, the cantilevers and the rail.
## Distances are in metres along the span (x) and out from its parapet (z).
const C:=preload("res://world/city/CityConfig.gd")
const P:=preload("res://world/city/CityPlan.gd")
const PITCH:=14.4
const EDGE:=4.6
const GAP:=2.45
const WIDTH:=6.3
const AXLE:=EDGE+GAP+WIDTH*0.5
const TOP:=0.46
const RAIL:=8.66
const DARK:=Color("#253238")
const INOX:=Color("#8e9d9f")

static func plan(b:Dictionary,occupied:Dictionary,dock:Dictionary) -> Dictionary:
	if not C.DISTRICT_EVENTS or not occupied.is_empty() or b.is_empty(): return {}
	if b.a in C.PINNED_LOTS or b.b in C.PINNED_LOTS: return {}
	if not dock.is_empty() and dock.a==b.a and dock.t==b.t and dock.axis==b.axis: return {}
	var length:=float(b.to)-float(b.from)
	if length<(310 if b.long else 150): return {}
	var k:Vector2i=b.a
	var s:=P.PX if b.axis==0 else P.PZ
	var a:=P.lot(k)
	var end:=P.lot(b.b)
	if a.get("colossus",false) or end.get("colossus",false): return {}
	if P._drum_blocks(k,s,b.y) or P._drum_blocks(b.b,-s,b.y): return {}
	# Leave space for the underside ribs. A diagonal can run down to the
	# lower gallery. Never use either slot of such a brace.
	if not b.long:
		var st:=P.strut(k,s,b.t)
		if not st.is_empty() and (st.rise!=0 or st.y-st.thick*0.5-b.y<13.6): return {}
		if P.strut(k,s,b.t-1).get("rise",0)!=0: return {}
		var pipes:=P.trunk(k,s,b.t)
		if not pipes.is_empty() and pipes.y-pipes.radius*1.4-b.y<12: return {}
	var roll:=P.h5(k.x,k.y,b.t*2+b.axis,11620)
	if not b.long and b.t!=0 and roll%100>=52: return {}
	# Prefer the side facing the centre of the narrower facade. The end
	# stops leave the galleries and the tower's landing shafts untouched.
	var wa:Rect2=P.deck(k,b.t).wall
	var wb:Rect2=P.deck(b.b,b.t).wall
	var i:=1-int(b.axis)
	var lo:=maxf(wa.position[i],wb.position[i])
	var hi:=minf(wa.end[i],wb.end[i])
	var direction:=1 if b.lateral<(lo+hi)*0.5 else -1
	var side:=Vector2i(s.y,s.x)*direction
	var x:=Vector3(s.x,0,s.y)
	var z:=Vector3(side.x,0,side.y)
	var origin:Vector3=x*b.from+Vector3.UP*b.y+Vector3(s.y,0,s.x)*b.lateral+z*b.width*0.5
	var cars:=9 if b.long else 5
	var berth:=PITCH*cars*0.5+8.0
	var stops:=[berth,length-berth]
	var gates:=[]
	for u:float in stops: gates.append(Vector2(b.from+u-4.0,b.from+u+4.0))
	return {"a":k,"t":b.t,"x":x,"z":z,"side":side,"origin":origin,"length":length,
		"centre":origin+x*length*0.5,"stops":stops,"gates":gates,"roll":roll,"cars":cars,
		"tone":a.tint.lerp(end.tint,0.44)}

func build() -> void:
	var old:=mesh.collide
	mesh.collide=false
	for u:float in q.stops: _berth(u)
	var end:=float(q.length)-3.0
	# Twin running faces, with the central gap left for the suspension yokes.
	for s:float in [-1,1]:
		var v:=AXLE+1.02*s
		block(3,end,RAIL,8.97,v-0.49,v+0.49,DARK,Parts.METAL)
		block(3,end,8.97,10.06,v-0.26,v+0.26,STEEL,Parts.METAL)
	block(3,end,10.06,10.42,AXLE-1.86,AXLE+1.86,shadow)
	var n:=ceili((end-9.0)/25.0)
	for i in n+1:
		var u:=lerpf(6.0,end-3.0,float(i)/n)
		# C frames transfer load to the underside of the old bridge. No
		# braces, columns or lamp boxes intersect the open boarding lane.
		block(u-0.84,u+0.84,-3.97,-1.92,-1.9,16.5,shadow,Parts.CONCRETE,false)
		block(u-0.68,u+0.68,-1.92,10.42,14.52,16.3,cast)
		block(u-0.96,u+0.96,10.42,11.55,7.95,16.66,cast)
		block(u-0.41,u+0.41,0.05,10.13,16.3,16.58,STEEL,Parts.METAL,false)
		block(u-0.31,u+0.31,8.59,8.83,16.58,16.72,COLD,Parts.LAMP,false)
		mesh.beam(point(Vector3(u,-3.92,14.53)),point(Vector3(u,-9.27,-0.65)),0.85,1.08,STEEL,Parts.METAL)
		mesh.beam(point(Vector3(u,-9.22,-0.61)),point(Vector3(u,-3.58,-0.61)),1.03,1.01,STEEL,Parts.METAL)
		if i==0 or i==n:
			var d:=1.0 if i==0 else -1.0
			block(u-0.76,u+0.76,5.88,8.66,AXLE-1.84,AXLE+1.84,DARK,Parts.METAL)
			for side:float in [-1,1]:
				var a:=point(Vector3(u+d*0.74,6.72,AXLE+side*1.2))
				mesh.tube(a,a+q.x*d*0.56,0.42,INOX)
	mesh.collide=old

func _berth(u:float) -> void:
	block(u-5.35,u+5.35,-1.05,0,0,EDGE,stone,Parts.DECK)
	block(u-3.98,u+3.98,-0.37,-0.19,EDGE,EDGE+0.05,INOX,Parts.METAL,false)
	for s:float in [-1,1]:
		var at:=u+4.67*s
		block(at-0.56,at+0.56,0,1.04,0,EDGE-0.04,cast)
		block(at-0.42,at+0.42,1.04,3.47,2.82,4.32,STEEL,Parts.METAL)
		block(at-0.48,at+0.48,3.47,3.75,2.72,4.39,DARK,Parts.METAL)
		for i in 6:
			block(at-0.29,at+0.29,1.34+i*0.28,1.44+i*0.28,2.68,2.82,DARK,Parts.METAL,false)
		mesh.beam(point(Vector3(at,-1.1,4.19)),point(Vector3(at,-4.68,-0.81)),0.56,0.68,STEEL,Parts.METAL)
