extends "res://world/city/CivilWorks.gd"
## Short transverse access to the loading well. WALK owns the pier only.
## X follows the outgoing track (unchanged on the return), +Z faces the car.
const Plan:=preload("res://world/events/ExpressPlan.gd")
const Metal:=preload("res://world/events/MachineMetal.gd")
const PITCH:=14.4
const EDGE:=4.6
const GAP:=2.45
const WIDTH:=6.3
const AXLE:=Plan.OFFSET
const TOP:=0.46
const RAIL:=8.66
const DARK:=Color("#253238")
const INOX:=Color("#8e9d9f")

static func plan(b:Dictionary,occupied:Dictionary,dock:Dictionary) -> Dictionary:
	if not occupied.is_empty() or b.is_empty() or b.long: return {}
	if b.t!=0 and (absi(b.t)<3 or absi(b.t)>6): return {}
	var route:=Plan.route(Plan.sector(b.a),dock)
	if route.is_empty(): return {}
	for t:Dictionary in route.terminals:
		if t.a==b.a and t.axis==b.axis and t.t==b.t: return t
	return {}

func build() -> void:
	var old:=mesh.collide
	mesh.collide=false
	var s:=1 if q.back else -1
	var a:=5.35 if q.back else -Plan.BERTH
	var b:=Plan.BERTH if q.back else -5.35
	block(a,b,-1.14,0,-4.18,4.18,stone,Parts.DECK)
	block(a+0.12,b-0.12,-3.3,-1.14,-3.93,3.93,shadow)
	for sign_z:float in [-1,1]:
		var z:=3.91*sign_z
		block(a,b,0,1.06,z-0.22,z+0.22,cast)
		block(a+0.14,b-0.14,1.06,1.19,z-0.25,z+0.25,STEEL,Parts.METAL,false)
		for i in 4:
			var u:=s*(10.0+i*11)
			block(u-1.7,u+1.7,0.43,0.54,z-sign_z*0.22-0.04,z-sign_z*0.22+0.04,COLD,Parts.LAMP,false)
		mesh.beam(point(Vector3(s*4,-3,z*0.72)),point(Vector3(s*(Plan.BERTH+2),-9,z*0.72)),1.32,1.6,STEEL,Parts.METAL)
	# Timetable over the branch entrance. The two faces of the pier are
	# mirrored, but the text always faces the street.
	var panel_x:=s*(Plan.BERTH-3.0)
	for v:float in [-3.63,3.63]:
		block(panel_x-0.53,panel_x+0.53,1.19,4.04,v-0.45,v+0.45,cast)
	block(panel_x-0.65,panel_x+0.65,4.04,6.21,-4.32,4.32,DARK,Parts.METAL)
	block(panel_x-0.74,panel_x+0.74,6.21,6.48,-4.47,4.47,cast)
	# Portal and cantilever carry the terminal behind the two signal posts.
	for u:float in [s*26, -s*4.68]:
		block(u-0.87,u+0.87,-2.71,11.17,-5.91,-4.18,cast)
		block(u-1.17,u+1.17,11.17,12.62,-6.14,12.73,shadow)
		block(u-0.75,u+0.75,10.85,11.17,8.58,11.82,STEEL,Parts.METAL,false)
		block(u-0.64,u+0.64,10.88,11.17,-3.3,3.25,DARK,Parts.METAL,false)
		block(u-0.11,u+0.11,10.8,10.88,-2.94,2.94,COLD,Parts.LAMP,false)
		mesh.beam(point(Vector3(u,4.44,-5.16)),point(Vector3(u,11.48,4.25)),0.88,1.03,STEEL,Parts.METAL)
	# A single top face at the approach joint.
	block(-5.35,5.35,-1.05,0,-4.18,EDGE,stone,Parts.DECK)
	block(-5.21,5.21,-3.19,-1.05,-4.03,4.1,shadow)
	block(-3.98,3.98,-0.37,-0.19,EDGE,EDGE+0.05,INOX,Parts.METAL,false)
	for side:float in [-1,1]:
		var at:=4.67*side
		block(at-0.56,at+0.56,0,1.04,2.54,EDGE-0.04,cast)
		block(at-0.42,at+0.42,1.04,3.47,2.82,4.32,STEEL,Parts.METAL)
		block(at-0.48,at+0.48,3.47,3.75,2.72,4.39,DARK,Parts.METAL)
		for i in 6:
			block(at-0.29,at+0.29,1.34+i*0.28,1.44+i*0.28,2.68,2.82,DARK,Parts.METAL,false)
	block(-5.3,5.3,0,1.02,-4.12,-3.68,cast)
	var x:float=-s*5.1
	block(x-0.2,x+0.2,0,1.11,-3.68,2.54,shadow)
	mesh.collide=old

# One continuous section. Adjacent strips share an exact edge even on a
# grade change or the inside of a turn. There is no walkable bridge below.
static func track(parent:Node3D,route:Dictionary) -> void:
	var m:=Metal.new()
	var details:=Parts.new()
	details.collide=false
	var prev:=[]
	# Cross-section (transverse distance, height). Two wear strips under
	# the box girder match the paired suspension shoes on each car.
	var section:=[Vector2(-1.58,RAIL),Vector2(-0.51,RAIL),Vector2(-0.51,9.45),
		Vector2(0.51,9.45),Vector2(0.51,RAIL),Vector2(1.58,RAIL),
		Vector2(1.58,9.09),Vector2(1.29,9.09),Vector2(1.29,10.26),
		Vector2(1.91,10.26),Vector2(1.91,10.85),Vector2(-1.91,10.85),
		Vector2(-1.91,10.26),Vector2(-1.29,10.26),Vector2(-1.29,9.09),Vector2(-1.58,9.09)]
	var end:float=route.length+39.0
	var d:=-39.0
	var joint:=0
	while true:
		var xf:=Plan.frame(route,d)
		var ring:=[]
		for p:Vector2 in section:
			ring.append(xf.origin+xf.basis.z*p.x+Vector3.UP*p.y)
		if not prev.is_empty():
			for i in ring.size():
				var j:=(i+1)%ring.size()
				m._face([prev[i],ring[i],ring[j],prev[j]],INOX if i in [0,4] else DARK if i in [7,13] else STEEL,Metal.Finish.STEEL)
		if d>=end or d==-39.0:
			details.box(xf.origin+Vector3.UP*9.73,Vector3(4.04,2.58,4.04),DARK,Parts.METAL)
		elif joint%4==0:
			var at:=xf.origin+Vector3.UP*9.65
			for side:float in [-1,1]:
				var lip:=at+xf.basis.z*1.55*side
				details.beam(lip,lip+xf.basis.z*0.58*side,0.59,1.12,STEEL,Parts.METAL)
				if joint%16==0:
					details.beam(lip+xf.basis.z*0.58*side,lip+xf.basis.z*0.74*side,0.37,0.26,COLD,Parts.LAMP)
		if d>=end: break
		prev=ring
		joint+=1
		d=minf(d+(3 if absf(d-route.turn-Plan.ARC*0.5)<Plan.ARC*0.5+10 else 9),end)
	var view:=MeshInstance3D.new()
	view.name="Guideway"
	view.mesh=m._finish()
	view.material_override=Metal.material(Parts.material())
	parent.add_child(view)
	_brackets(details,route)
	details.commit(parent,Vector3.ZERO)


# Take a load to a neighbouring shaft at each intermediate row. A crossing
# with no wall, or with a gallery at the attachment level, stays a free span.
static func _brackets(parts:Parts,route:Dictionary) -> void:
	for i in range(1,route.knots.size()-1):
		var d:float=route.knots[i].x
		var xf:=Plan.frame(route,d)
		var at:Vector3=xf.origin+route.origin
		var s:=Vector2i(roundi(xf.basis.z.x),roundi(xf.basis.z.z))
		var axis:=absi(s.y)
		for side:int in ([1,-1] if (route.roll+i)&1 else [-1,1]):
			var n:=xf.basis.z*side
			var k:=Plan.P.lot_of(at+n*30.0)
			var lot:=Plan.P.lot(k)
			if lot.is_empty() or lot.get("colossus",false): continue
			var y:=at.y+12.75
			var wall:=Plan.P.rect_at(lot,y)
			if wall.size==Vector2.ZERO or wall!=Plan.P.rect_at(lot,y+5.25): continue
			var u:=at[2-2*axis]
			if u<wall.position[1-axis]+4 or u>wall.end[1-axis]-4: continue
			var face:Vector2i=-s*side
			if lot.lift_side==face: continue
			var t:=Plan.P.tier_of(y)
			var gap:=Plan.P.tier_y(t)-y
			if gap> -12 and gap<15 and not Plan.P.deck(k,t).is_empty(): continue
			var reach:float=(Plan.P._edge(wall,face)-at[axis*2])*n[axis*2]
			if reach<24 or reach>147: continue
			var pivot:=xf.origin+Vector3.UP*12.12
			var root:=pivot+n*(reach+0.7)
			parts.beam(pivot-n*2.38,root-n*2.36,2.58,1.52,STEEL,Parts.METAL)
			parts.beam(pivot-n*1.23-Vector3.UP*1.16,pivot+n*1.28-Vector3.UP*1.16,1.83,1.04,DARK,Parts.METAL)
			parts.beam(root-n*3.33+Vector3.UP*2.56,root+Vector3.UP*2.56,6.1,6.98,Color("#536068"),Parts.CONCRETE)
			for sign_u:float in [-1,1]:
				var off:=Vector3.UP.cross(n)*sign_u*0.93
				parts.beam(pivot+n*1.45+off,root-n*1.75+off+Vector3.UP*5.04,0.42,0.63,INOX,Parts.METAL)
			parts.beam(pivot-n*2.42,pivot-n*2.75,1.73,0.34,COLD,Parts.LAMP)
			break
