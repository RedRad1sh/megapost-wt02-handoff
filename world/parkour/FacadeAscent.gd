extends RefCounted
## A bay in the facade, shared by MASS, WALK, the upper floor and the street.
const P=preload("res://world/city/CityPlan.gd")
const C=preload("res://world/city/CityConfig.gd")
const A=preload("res://world/city/FacadePlanV5.gd")
const G=preload("res://world/parkour/FacadeGrips.gd")
const Parts=preload("res://world/city/CityParts.gd")
const Shell=preload("res://world/city/PlantElevation.gd")
const Front=Shell.Front
const FRONT=Shell.FACE
const HALF=Shell.HALF
const OPEN=4.95
static var cache:={}

static func routes(k:Vector2i) -> Array:
	if not C.FACADE_V5 or k in C.PINNED_LOTS:return []
	if cache.has(k):return cache[k]
	var lot:=P.lot(k)
	if lot.is_empty() or lot.has("giga") or lot.get("colossus",false):return []
	var m:=A.plan(k)
	var result:=[]
	for i in m.tiers.size():
		var t:int=m.tiers[i]
		var d:=P.deck(k,t)
		var top:int=m.tiers[i+1] if i+1<m.tiers.size() else t
		var high:=P.deck(k,top)
		var through:bool=top>t and top-t<=2 and high.wall==d.wall and high.depth>=9.0
		if not through and absi(t)>3:continue
		var roll:=P.h5(k.x,k.y,t,61150)
		var count:=0
		for pass_id in 2:
			var tall:=pass_id==0
			if tall and not through:continue
			if not tall and absi(t)>3:continue
			for j in 4:
				var side:Vector2i=P.SIDES[(roll+j)%4]
				if side==lot.lift_side or P._drum_blocks(k,side,d.y):continue
				var salt:=P.h5(k.x,k.y,t*4+j,61151)
				var h:float=high.y-d.y if tall else 9.6+float(salt%5)*1.25
				if P.rect_at(lot,d.y+h+2.8)!=d.wall:continue
				var band:=_space(k,m,result,side,t,top if tall else t,d,h)
				if band.y<=band.x:continue
				var u:=lerpf(band.x,band.y,0.28+0.01*((salt>>4)%45))
				var n:=Vector3(side.x,0,side.y)
				var a:=Vector3.BACK if side.x else Vector3.RIGHT
				var base:Vector3=n.abs()*P._edge(d.wall,side)+a*u+Vector3.UP*d.y
				# Keep the longer free return for a service roof across a
				# lateral jump. Leave room for the capsule on both sides.
				var sign_u:=1 if band.y-u>u-band.x else -1
				var room:=maxf(band.y-u,u-band.x)
				var wing:=minf(room,6.0+float((salt>>9)%7)) if room>=3.1 else 0.0
				var q:={"wing":wing,"dir":sign_u,"base":base,"side":side,"a":a,"n":n,"u":u,"h":h,"t":t,
					"top":top if tall else t,"tall":tall,"salt":salt}
				# Wide low equipment halls use this whole reservation as
				# a long transverse approach instead of a separate roof.
				q.apron=minf(8.6,wing) if not tall and wing>=5 and salt%3!=2 else 0.0
				q.elevation=Shell.schedule(h,q.apron,sign_u,salt,m.role)
				q.runs=trace(q.elevation)
				if q.runs.is_empty():continue
				q.entry=base+n*(FRONT+1.9)+a*q.runs[0].x
				result.append(q)
				count+=1
				if tall or count>=2:break
			if count>=2:break
	if cache.size()>=2048:cache.clear()
	cache[k]=result
	return result

static func _space(k:Vector2i,m:Dictionary,prior:Array,s:Vector2i,t:int,top:int,d:Dictionary,h:float) -> Vector2:
	var extent:=A.span(d.wall,s)
	var blocked:Array[Vector2]=[]
	for r:Rect2 in m.block[s]:
		if r.end.y<d.y-0.2 or r.position.y>d.y+h+2.8:continue
		# The gallery slab is cut below. Other reservations stay intact.
		if is_equal_approx(r.size.y,16.0) and is_equal_approx(r.size.x,extent.y-extent.x+8.0):continue
		blocked.append(Vector2(r.position.x-1.2,r.end.x+1.2))
	for prev:Dictionary in prior:
		if prev.side!=s:continue
		if prev.t==t:return Vector2.ZERO
		if prev.top==t:blocked.append(reserved(prev))
	if s==-P.lot(k).lift_side:
		var mid:float=(extent.x+extent.y)*0.5
		blocked.append(Vector2(mid-3,mid+3))
	for level in ([t] if top==t else [t,top]):
		var deck:=P.deck(k,level)
		var old:=G.Sites.at(k,level)
		var grips:=G.at(k,level,deck)
		if old.get("side")==s:blocked.append(A.span(old.footprint,s)+Vector2(-1,1))
		if grips.get("side")==s:blocked.append(A.span(grips.bounds,s)+Vector2(-1,1))
		for nest:Dictionary in G.R.nests(k,level):
			if nest.s==s:blocked.append(A.span(G._xz(nest.bounds),s)+Vector2(-2,2))
		for idx in [level,level+1]:
			var pipe:=G.Pipe.at(k,idx)
			if pipe.get("side")==s:blocked.append(Vector2(pipe.u-3,pipe.u+5))
	var best:=Vector2.ZERO
	for free:Vector2 in P.subtract_bands(extent+Vector2(2,-2),blocked):
		if free.y-free.x>best.y-best.x+12:best=free+Vector2(6,-6)
	return best

static func floors(k:Vector2i,t:int) -> Array[Rect2]:
	var slabs:=P.gallery_rects(k,t)
	for q:Dictionary in routes(k):
		if not q.tall or q.top!=t:continue
		var p:Vector3=q.base+q.n*OPEN*0.5
		var r:Vector3=q.a*HALF+q.n.abs()*OPEN*0.5
		var hole:=Rect2(p.x-r.x,p.z-r.z,2*r.x,2*r.z)
		var cut:Array[Rect2]=[]
		for slab in slabs:
			for piece_rect in P.subtract(slab,hole):
				if minf(piece_rect.size.x,piece_rect.size.y)>0.001:cut.append(piece_rect)
		slabs=cut
	return slabs

static func reserved(q:Dictionary) -> Vector2:
	var room:float=q.wing if q.dir>0 else -q.wing
	return Vector2(q.u-5.75+minf(0,room),q.u+5.75+maxf(0,room))

static func occupied(k:Vector2i,s:Vector2i,t:int) -> Array[Vector2]:
	var result:Array[Vector2]=[]
	for q:Dictionary in routes(k):
		if q.side==s and (q.t==t or q.top==t):
			result.append(reserved(q))
	return result

static func mount(parent:Node3D,k:Vector2i,t:int) -> void:
	for q:Dictionary in routes(k):
		if q.t!=t:continue
		var entries:Array=parent.get_meta(&"climb_bays",[])
		entries.append({"entry":q.entry,"rise":q.h,"tall":q.tall})
		parent.set_meta(&"climb_bays",entries)

# Read the completed elevation. The same bank interval must support both
# hands at each reveal, and concrete must be continuous between banks
# unless the expansion joint can be jumped. Never insert corrective bars.
static func trace(elevation:Array) -> Array:
	var path:=[]
	var last:=Vector2.ZERO
	for level:Dictionary in elevation:
		var aperture:Vector2=level.bank
		var safe:=aperture+Vector2(0.74,-0.74)
		if safe.y<safe.x:return []
		var x:=clampf((aperture.x+aperture.y)*0.5,safe.x,safe.y)
		var edges:=[]
		for y:float in level.courses:
			if y-last.x>1.58 and last.x>0:return []
			if last.x>0 and absf(level.front-last.y)>0.16:return []
			last=Vector2(y,level.front)
			edges.append(last)
		if not path.is_empty():
			var prev:Dictionary=path.back()
			var span:Vector2=prev.face
			if x<span.x+0.3 or x>span.y-0.3:return []
			if prev.gap and (x*prev.x>=0 or 2*Shell.JOINT+0.6>4.42):return []
			prev.to=x
		path.append({"x":x,"to":x,"edges":edges,"face":level.face,"gap":level.shaft})
	return path

static func mass(k:Vector2i,mesh:Parts,shapes:Array,near:bool) -> void:
	for q:Dictionary in routes(k):
		var t:=Front.new(mesh,q.base,q.a,q.n,P.lot(k).tint,near)
		t.bodies=shapes
		t.structural=true
		Shell.build(t,q.elevation,q.wing if q.apron==0 else 0.0,q.dir)
		if q.tall:
			t.block(0,q.h+0.86,OPEN+0.31,2*HALF,0.86,0.31,t.stone,Parts.CONCRETE,-1)
			t.block(0,q.h+0.93,OPEN+0.34,2*HALF,0.07,0.37,Front.IRON,Parts.METAL)
