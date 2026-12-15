extends "res://world/city/CivilWorks.gd"
## A pair of transfer houses on the unused back of a V7 cable trunk.
## Local X is along the bridge, Z points away from the old running ledge.
const V:=preload("res://world/events/VentLink.gd")
const P:=V.P
const LOWER:=10.6
const UPPER:=19.45
const RISE:=4.0
const GAP:=2.7
const DARK:=Color("#253035")
const RIM:=Color("#96a5a5")

static func plan(k:Vector2i,s:Vector2i,t:int) -> Dictionary:
	if not V.C.DISTRICT_EVENTS: return {}
	var v:=V.Bypass.plan(k,s,t)
	if v.is_empty() or v.length<114: return {}
	if P.strut(k,s,t-1).get("rise",0)!=0: return {}
	var brace:=P.strut(k,s,t)
	if not brace.is_empty() and (brace.rise!=0 or brace.y-brace.thick*0.5-P.tier_y(t)<18): return {}
	var normal:Vector3=v.side
	var sign_u:=normal.x+normal.z
	var u:float=v.u+LOWER*sign_u
	for key:Vector2i in [k,k+s]:
		var face:=s if key==k else -s
		var deck:=P.deck(key,t)
		var wall:Rect2=deck.wall
		var depth:float=wall.end[s.x]-v.u if sign_u>0 else v.u-wall.position[s.x]
		if depth<25 or V.Routes.at(key,t).get("side")==face or V.Grips.at(key,t,deck).get("side")==face: return {}
		for cut:Vector2 in V.Transfer.parapet_gaps(key,t).get(face,[]):
			if cut.x<u+6 and cut.y>u-6: return {}
	var roll:=P.h5(k.x,k.y,t*2+s.x,11641)
	var half:float=v.length*0.5
	var reach:=clampf(floorf(half*0.2)+float(roll%3),12,19)
	var center:Vector3=v.origin+v.dir*half
	return {"a":k,"s":s,"t":t,"origin":center,"x":Vector3.UP.cross(normal),"z":normal,
		"half":half,"reach":reach,"gate":Vector2(u-3.12,u+3.12),
		"tone":V.lot_tone(k,k+s),"roll":roll}

static func walk(k:Vector2i,t:int,gaps:Dictionary,m:Parts=null,solids:Array=[],parent:Node3D=null) -> void:
	if not V.C.DISTRICT_EVENTS: return
	for side:Vector2i in P.SIDES:
		var own:=side.x+side.y>0
		var link:=plan(k if own else k+side,side if own else -side,t)
		if link.is_empty(): continue
		gaps[side].append(link.gate)
		if not own or m==null: continue
		new(m,solids,link,true).build()
		var sites:Array=parent.get_meta(&"exchange_sites",[])
		sites.append(link)
		parent.set_meta(&"exchange_sites",sites)

func build() -> void:
	var was:=mesh.collide
	mesh.collide=false
	for s:float in [-1,1]: _house(s)
	mesh.collide=was

func _span(s:float,a:float,b:float,y0:float,y1:float,z0:float,z1:float,c:Color,kind:=Parts.CONCRETE,solid:=true) -> void:
	block(a if s>0 else -b,b if s>0 else -a,y0,y1,z0,z1,c,kind,solid)

func _house(s:float) -> void:
	var h:float=q.half
	var r:float=q.reach
	var head:=2*r+4
	var foot:=head+7.2
	var mouth:=foot+8
	var high:=13.8 if (s>0)==bool(q.roll&4) else 10.8
	# A continuous walkway over a hollow sleeve. No slab across either void.
	_span(s,r,mouth,-0.54,0,6.84,22.65,stone,Parts.DECK)
	_span(s,mouth,h,-0.54,0,6.84,14.36,stone,Parts.DECK)
	_span(s,r+0.25,mouth,-5.72,-3.44,6.96,22.48,shadow)
	_span(s,mouth,h,-4.51,-0.54,7.13,14.16,shadow)
	_span(s,r,mouth,-3.44,-0.54,6.94,7.39,STEEL,Parts.METAL)
	_span(s,r,mouth,-3.44,-0.54,13.81,22.54,shadow)
	_span(s,head,mouth,-3.44,-0.54,7.39,13.81,cast)
	# The upper pocket stops at the stair. Its concrete webs enclose the
	# return stroke, leaving room for both the apron and the trailing rack.
	_span(s,r,head,RISE-0.54,RISE,16.55,22.35,stone,Parts.DECK)
	_span(s,r,head,0,RISE-0.54,16.61,17.01,STEEL,Parts.METAL)
	_span(s,r,head,0,RISE-0.54,21.89,22.29,STEEL,Parts.METAL)
	_span(s,r+0.19,head,0,0.59,17.01,21.89,shadow)
	_span(s,head-1.16,head,0.59,RISE-0.54,17.01,21.89,cast)
	flight(Vector3(s*foot,0,UPPER),Vector3(s*head,RISE,UPPER),5.8)
	# Unequal counterweight towers with a high cross head, windows onto the
	# canyon and recessed roller pits. No crossbar in either approach.
	for a:float in [r+1.55,head-3.4]:
		_span(s,a-1.43,a+1.43,0,high,14.48,16.55,cast)
		_span(s,a-1.85,a+1.85,high-2.96,high,6.46,14.48,shadow)
		_span(s,a-1.75,a+1.75,high-2.54,high,16.55,22.91,stone)
		_span(s,a-1.17,a+1.17,0,high-2.96,6.86,7.64,cast)
		_span(s,a-0.89,a+0.89,RISE,high-2.54,21.96,22.3,cast)
		_span(s,a-1.04,a+1.04,1.3,high-3.24,14.19,14.48,DARK,Parts.METAL,false)
		for j in 4:
			var x:=a-0.88+0.5*j
			_span(s,x,x+0.23,1.44,high-3.45,14.06,14.19,STEEL,Parts.METAL,false)
		_span(s,a-1.32,a+1.32,high-3.28,high-2.96,8.12,13.81,STEEL,Parts.METAL,false)
		_span(s,a-0.12,a+0.12,high-3.36,high-3.28,8.37,13.56,COLD,Parts.LAMP,false)
	_span(s,r-0.33,head-0.7,high,high+1.53,6.25,16.94,cast)
	_span(s,r+2.98,head-4.83,7.09,high,14.64,16.38,shadow)
	_span(s,r+0.2,head-0.52,high,high+0.86,16.94,22.96,shadow)
	_span(s,r+0.59,head-0.93,high+1.53,high+2.18,7.32,15.69,stone)
	# A slot between the two lanes keeps the machinery visible at eye level.
	_span(s,r+3.21,head-5.1,0,1.28,14.68,16.31,shadow)
	for i in 2:
		var z:=15.0+0.87*i
		mesh.tube(point(Vector3((r+2.98)*s,4.3,z)),point(Vector3((head-4.83)*s,4.3,z)),0.33,STEEL)
	_span(s,r+3.4,head-5.25,RISE,RISE+0.86,16.61,16.98,cast)
	_span(s,r+3.15,head-4.29,RISE,RISE+0.83,21.98,22.32,shadow)
	# Bearing knees and lateral ties run back into the existing cable spine.
	var count:=maxi(3,ceili((mouth-r)/8.4))
	for i in count:
		var u:=lerpf(r+1.12,mouth-1.32,(i+0.28)/count)
		_span(s,u-0.67,u+0.67,-6.78,-5.72,2.46,22.36,cast,Parts.CONCRETE,false)
		mesh.beam(point(Vector3(u*s,-4.1,2.45)),point(Vector3(u*s,-6.33,6.43)),1.04,1.13,STEEL,Parts.METAL)
		mesh.beam(point(Vector3(u*s,-6.31,20.34)),point(Vector3(u*s,-10.4,8.27)),1.03,1.12,STEEL,Parts.METAL)
		_span(s,u-0.43,u+0.43,-10.63,-6.78,7.65,8.79,shadow,Parts.CONCRETE,false)
	# Cantilevered approach with low edge blocks. Keep the stair entrance clear.
	_span(s,foot+0.8,mouth-0.31,0,1.01,22.13,22.55,shadow)
	_span(s,mouth-0.52,mouth-0.11,0,0.96,14.84,22.13,cast)
	_span(s,mouth+0.1,h-0.2,0,0.8,13.89,14.29,cast)
	_span(s,head+0.3,h-0.25,0,0.76,6.92,7.38,shadow)
	_span(s,mouth+0.75,h-0.72,-0.46,-0.18,14.36,14.44,STEEL,Parts.METAL,false)
	for i in maxi(1,int((h-mouth)/9)):
		var u:=mouth+1.41+i*9
		_span(s,u,u+0.24,0.8,0.84,13.94,14.23,COLD,Parts.LAMP,false)
	_facade(s,r,head,high)

static func hoist_x(site:Dictionary,s:float) -> float:
	return site.reach+6.7 if (s>0)==bool(site.roll&4) else 2*site.reach-4.6

func _facade(s:float,r:float,head:float,high:float) -> void:
	var x:=hoist_x(q,s)
	# The guides extend past the outer wall. The weight passes in front of
	# the sill while its yoke stays between the two steel guide channels.
	_span(s,x-2.67,x+2.67,-3.87,-2.02,22.1,24.75,shadow)
	_span(s,x-2.89,x+2.89,high-0.74,high+1.92,22.37,24.91,cast)
	_span(s,x-2.42,x+2.42,high-0.29,high+1.54,24.91,25.12,DARK,Parts.METAL,false)
	for i in 8:
		var at:=x-2.22+0.57*i
		_span(s,at,at+0.41,high-0.16,high+1.44,25.12,25.27,STEEL,Parts.METAL,false)
	for d:float in [-1,1]:
		var a:=x+d*2.07
		_span(s,a-0.29,a+0.29,-2.02,high-0.74,22.69,24.48,STEEL,Parts.METAL)
		_span(s,a-0.12,a+0.12,-2.02,high-0.74,24.48,24.57,RIM,Parts.METAL,false)
		_span(s,a-0.39,a+0.39,-1.37,0.8,22.49,22.69,DARK,Parts.METAL,false)
		mesh.tube(point(Vector3(x*s+d*1.18,-1.94,23.05)),point(Vector3(x*s+d*1.18,high-0.74,23.05)),0.127,RIM)
		mesh.beam(point(Vector3(s*a,-3.5,24.04)),point(Vector3(s*a,-6.29,19.48)),0.72,0.86,STEEL,Parts.METAL)
	# Cast fins around the cable escape and a recessed ribbed soffit.
	_span(s,r+0.69,head-0.77,0.12,3.36,22.29,22.43,DARK,Parts.METAL,false)
	for i in int(head-r)-2:
		var a:=r+1.07+i
		_span(s,a,a+0.32,0.26,3.22,22.43,22.64,cast,Parts.CONCRETE,false)
	for i in 3:
		var z:=17.4+1.79*i
		_span(s,r+3.32,head-5.16,high-0.94,high,z,z+0.61,cast,Parts.CONCRETE)
	# Split indicator tower on the approach. The two routes diverge here.
	_span(s,head-1.35,head+0.03,0,6.37,14.55,16.39,shadow)
	_span(s,head+0.03,head+0.26,1.02,4.34,14.69,16.28,DARK,Parts.METAL,false)
	_span(s,head-1.55,head+0.62,4.34,4.81,14.46,16.48,STEEL,Parts.METAL)
	for i in 5:
		var y:=5.02+i*0.23
		_span(s,head+0.03,head+0.14,y,y+0.12,14.82,16.12,STEEL,Parts.METAL,false)
