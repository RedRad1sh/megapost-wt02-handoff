extends "res://world/city/CivilWorks.gd"
## The air main joins previously disconnected gallery faces. One WALK
## owner for the entire span. Each landing cuts only its own parapet.
const P:=preload("res://world/city/CityPlan.gd")
const C:=preload("res://world/city/CityConfig.gd")
const Bypass:=preload("res://world/city/BypassV7.gd")
const Transfer:=preload("res://world/parkour/TierTransferPipe.gd")
const Routes:=preload("res://world/parkour/FacadeRouteSites.gd")
const Grips:=preload("res://world/parkour/FacadeGrips.gd")
const JUMP:=2.68
const WALL:=7.6
const HALF:=3.15
const LIP:=Color("#8e9e9f")
const DARK:=Color("#29353b")

static func plan(k:Vector2i,s:Vector2i,t:int) -> Dictionary:
	if not C.DISTRICT_EVENTS or (s!=P.PX and s!=P.PZ): return {}
	var b:=k+s
	if k in C.PINNED_LOTS or b in C.PINNED_LOTS: return {}
	var a0:=P.deck(k,t)
	var b0:=P.deck(b,t)
	if a0.is_empty() or b0.is_empty() or not P.bridge(k,s,t).is_empty(): return {}
	if not Bypass.plan(k,s,t).is_empty() or not P.strut(k,s,t).is_empty(): return {}
	var axis:=Vector3(s.x,0,s.y)
	var along:=Vector3(s.y,0,s.x)
	var i:=0 if s.x else 1
	var start:=P._edge(a0.wall,s)+float(a0.depth)
	var end:=P._edge(b0.wall,-s)-float(b0.depth)
	if end-start<90 or end-start>215: return {}
	var span:=Vector2(maxf(a0.wall.position[1-i],b0.wall.position[1-i])+7.0,
		minf(a0.wall.end[1-i],b0.wall.end[1-i])-7.0)
	if span.y<=span.x: return {}
	var banned:Array[Vector2]=[]
	for pair:Array in [[k,s,a0],[b,-s,b0]]:
		var at:Vector2i=pair[0]
		var side:Vector2i=pair[1]
		var lot:=P.lot(at)
		if lot.get("colossus",false) or P._drum_blocks(at,side,a0.y): return {}
		if P.platform(at,t).get("side")==side: return {}
		if Routes.at(at,t).get("side")==side or Grips.at(at,t,pair[2]).get("side")==side: return {}
		for gap:Vector2 in Transfer.parapet_gaps(at,t).get(side,[]):
			banned.append(gap+Vector2(-7,7))
		for hole:Rect2 in P.lift_holes(at,t):
			banned.append(Vector2(hole.position[1-i]-6,hole.end[1-i]+6))
	var space:=P.subtract_bands(span,banned)
	if space.is_empty(): return {}
	var roll:=P.h5(k.x,k.y,t*2+i,11612)
	var pick:=space[roll%space.size()]
	var u:=lerpf(pick.x,pick.y,0.33+float((roll>>10)%35)/100.0)
	var centre:=axis*((start+end)*0.5)+along*u+Vector3.UP*float(a0.y)
	return {"a":k,"s":s,"t":t,"origin":centre,"x":axis,"z":axis.cross(Vector3.UP),
		"gate":Vector2(u-2.98,u+2.98),"half":(end-start)*0.5,
		"tone":lot_tone(k,b),"roll":roll}

static func lot_tone(a:Vector2i,b:Vector2i) -> Color:
	return P.lot(a).tint.lerp(P.lot(b).tint,0.45)

static func walk(k:Vector2i,t:int,gaps:Dictionary,mesh:Parts=null,solids:Array=[],parent:Node3D=null) -> void:
	if not C.DISTRICT_EVENTS: return
	for side:Vector2i in P.SIDES:
		var own:=side.x+side.y>0
		var link:=plan(k if own else k+side,side if own else -side,t)
		if link.is_empty(): continue
		gaps[side].append(link.gate)
		if not own or mesh==null: continue
		new(mesh,solids,link,true).build()
		var links:Array=parent.get_meta(&"fan_links",[])
		links.append(link)
		parent.set_meta(&"fan_links",links)

func build() -> void:
	var prev:=mesh.collide
	mesh.collide=false
	var length:=float(q.half)
	var gap:=length*0.57
	# Two independent expansion joints. The duct skin below the gap
	# turns down out of reach instead of supporting a walk across it.
	block(-gap,gap,-0.89,0,-HALF,HALF,stone,Parts.DECK)
	block(-gap,gap,-4.83,-0.89,-2.91,2.91,shadow,Parts.CONCRETE)
	for s:float in [-1,1]:
		var a:float=gap+JUMP
		_section(s,a,length,-0.89,0,-HALF,HALF,stone,Parts.DECK)
		_section(s,a,length,-4.83,-0.89,-2.91,2.91,shadow,Parts.CONCRETE)
		_section(s,gap-1.08,a+1.08,-6.84,-4.83,-2.68,2.68,STEEL,Parts.METAL,false)
		for u:float in [gap-0.46,a+0.46]:
			_section(s,u-0.42,u+0.42,-4.9,-0.23,-3.37,3.37,STEEL,Parts.METAL,false)
			_section(s,u-0.28,u+0.28,-0.23,0.078,-3.31,-2.53,LIP,Parts.METAL,false)
		for v:float in [-2.73,2.73]:
			for seg:Vector2 in [Vector2(21,gap-1),Vector2(a+1,length-0.3)]:
				_section(s,seg.x,seg.y,0,0.22,v-0.14,v+0.14,STEEL,Parts.METAL)
				_section(s,seg.x+0.21,seg.x+1.35,0.22,0.31,v-0.08,v+0.08,COLD,Parts.LAMP,false)
			mesh.tube(point(Vector3(s*17,-2.52,v*1.19)),point(Vector3(s*length,-2.52,v*1.19)),0.51,STEEL)
		for j in range(1,ceili(length/9.0)):
			var u:=9.0*j
			if u>length-1.0 or (u>gap-2 and u<a+2): continue
			_section(s,u-0.39,u+0.39,-5.3,-0.95,-3.8,3.8,cast,Parts.CONCRETE,false)
		# Split at the intake. Smooth outer wall, no lips or hardware on the run.
		_section(s,WALL*0.5,19,-0.91,0,-10.75,-HALF,cast,Parts.DECK)
		for u:float in [5.3,12.6,17.4]:
			_section(s,u-0.49,u+0.49,-1.54,-0.91,-10.64,-2.91,STEEL,Parts.METAL,false)
			mesh.beam(point(Vector3(u*s,-1.47,-10.24)),point(Vector3(u*s,-4.51,-2.7)),0.57,0.71,STEEL,Parts.METAL)
		_section(s,4.12,5.36,-0.52,-0.32,-10.86,-10.75,COLD,Parts.LAMP,false)
		_section(s,6.19,8.01,2.77,2.89,-7.97,-7.91,COLD,Parts.LAMP,false)
		# The intake sits on the lower truss. Two guide cheeks on each face.
		for z:float in [-1,1]:
			var v:=2.35*z
			_section(s,1.55,4.24,0,3.49,v-0.77,v+0.77,cast,Parts.CONCRETE)
			_section(s,1.55,3.54,-4.75,0.84,minf(z*HALF,z*6.61),maxf(z*HALF,z*6.61),shadow,Parts.CONCRETE)
			_section(s,1.55,2.96,0.84,4.78,minf(z*3.14,z*6.6),maxf(z*3.14,z*6.6),STEEL,Parts.METAL)
			for j in 5:
				_section(s,2.96,3.18,1.24+j*0.63,1.46+j*0.63,z*4.67-1.24,z*4.67+1.24,DARK,Parts.METAL,false)
			_section(s,4.24,4.32,0.43,2.94,v-0.069,v+0.069,LIP,Parts.METAL,false)
		_section(s,1.55,4.24,3.13,3.49,-1.58,1.58,DARK,Parts.METAL)
		# The saddle carries the motor but leaves its silhouette and the vane
		# tips visible from each approach, including at courier eye height.
		_section(s,2.94,4.13,3.49,3.82,-1.82,1.82,STEEL,Parts.METAL)
		_section(s,3.07,3.81,3.82,4.59,-0.69,0.69,DARK,Parts.METAL)
		for z:float in [-1,1]:
			_section(s,3.04,3.93,3.82,3.98,z*1.4-0.13,z*1.4+0.13,LIP,Parts.METAL,false)
	block(-10,10,0,6.9,-7.91,-6.63,cast)
	block(-10,10,6.9,7.48,-8.22,-6.34,shadow,Parts.CONCRETE)
	block(-3.51,3.51,-3.71,-0.94,-7.8,-3.24,shadow,Parts.CONCRETE)
	block(-3.52,3.52,-0.94,0,-7.76,-3.18,STEEL,Parts.METAL)
	mesh.collide=prev

func _section(sign_x:float,a:float,b:float,lo:float,hi:float,left:float,right:float,col:Color,kind:=Parts.CONCRETE,hard:=true) -> void:
	block(a if sign_x>0 else -b,b if sign_x>0 else -a,lo,hi,left,right,col,kind,hard)
