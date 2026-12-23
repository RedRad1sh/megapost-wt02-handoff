extends RefCounted
## Each group belongs to the same WALK chunk as its floor and colliders.
## All choices are local hashes. No shared random stream or neighbouring nodes.
const P := preload("res://world/city/CityPlan.gd")
const C := preload("res://world/city/CityConfig.gd")
const F := preload("res://world/city/FacadeV5.gd")
const A := preload("res://world/city/FacadePlanV5.gd")
const Res := preload("res://world/city/CityResidential.gd")
const Sites := preload("res://world/parkour/FacadeRouteSites.gd")
const Grips := preload("res://world/parkour/FacadeGrips.gd")
const Kit := preload("res://world/city/StreetKit.gd")
const K := Kit.Kind
const HALF := 3.1
const RAIL_OFFSET := 1.94
# Districts follow CityPlan._district. Repeat the signature more often.
const GROUPS := [
	[K.RECLAIM,K.RECLAIM,K.POST,K.REPAIR],
	[K.POST,K.POST,K.RECLAIM,K.POWER],
	[K.ARCHIVE,K.ARCHIVE,K.POST,K.RECLAIM],
	[K.PRESSURE,K.PRESSURE,K.POWER,K.REPAIR],
	[K.REPAIR,K.REPAIR,K.PRESSURE,K.POWER],
	[K.POWER,K.POWER,K.REPAIR,K.PRESSURE],
]

static func _keep(roll:int,percent:int) -> bool:
	return roll%10000 < percent*clampi(C.V10_DETAIL_PERCENT,0,100)

static func _site(out:Array,kind:int,origin:Vector3,front:Vector3,roll:int,zone:String) -> void:
	var site:={"kind":kind,"origin":origin,"front":front,"roll":roll,"zone":zone}
	out.append(site)
	if C.DISTRICT_EVENTS and kind==K.LOADING and (roll>>16)%100<28:
		site.fault=5.8+float(roll%5)*0.36
	if not C.DISTRICT_EVENTS or zone not in ["court","gallery"]: return
	# Reuse occupied footprints. The low digits already select the equipment.
	var coin:=(roll>>16)%100
	if kind==K.RECLAIM and origin.y<C.TIER0_Y and coin<23:
		site.trace=&"coals"
	elif kind==K.POWER and coin<16:
		site.trace=&"tape"
	elif kind==K.POST and zone=="gallery" and coin==85:
		site.trace=&"lantern"

static func emit(parts,solids:Array,sites:Array) -> void:
	if sites.is_empty(): return
	var group := Kit.Parts.new()
	for site:Dictionary in sites:
		Kit.new(group,solids,site)
		if site.has("trace"): parts.human_traces.append(site)
		if site.has("fault"): parts.failed_hoists.append(site)
	parts.street_notes.append_array(group.street_notes)
	parts.add_street("case",group.boxes)
	parts.add_street("pipe",group.tubes)
	for id in group.street:
		parts.add_street(id,group.street[id])

## Called after all parapet openings (including bypasses and pipe landings).
static func deck(k:Vector2i,t:int,d:Dictionary,gaps:Dictionary) -> Array:
	var result:=[]
	if C.V10_DETAIL_PERCENT<=0 or not F.enabled(k) or d.is_empty(): return result
	var m:=F.plan(k)
	var y:=float(d.y)
	for q:Dictionary in m.courts:
		if q.t==t: _court(result,q)
	if d.depth<8.6: return result
	var route:=Sites.at(k,t)
	var grip:=Grips.at(k,t,d)
	var homes:=Res.nests(k,t)
	for s:Vector2i in P.SIDES:
		var id:=t*4+P.SIDES.find(s)
		var roll:=P.h5(k.x,k.y,id,10011)
		if not _keep(roll,83 if t==0 else (49 if absi(t)<=3 else 32)): continue
		if s==P.lot(k).lift_side or P._drum_blocks(k,s,y): continue
		if not Sites.has_clear_band(k,s,y+0.07,y+3.0): continue
		var banned:Array[Vector2]=[]
		for mask in F.Ascent.occupied(k,s,t): banned.append(mask+Vector2(-1,1))
		for gap:Vector2 in gaps[s]:
			banned.append(gap+Vector2(-4.3,4.3))
		for area:Rect2 in m.doors[s]:
			if area.position.y<y+3.1 and area.end.y>y-0.1:
				banned.append(Vector2(area.position.x-2.0,area.end.x+2.0))
		if route.get("side")==s: banned.append(A.span(route.footprint,s)+Vector2(-6,6))
		if grip.get("side")==s: banned.append(A.span(grip.bounds,s)+Vector2(-4,4))
		for home:Dictionary in homes:
			if home.s!=s: continue
			var b:AABB=home.bounds
			var axis:=2 if s.x else 0
			banned.append(Vector2(b.position[axis]-2.0,b.end[axis]+2.0))
		var span:=A.span(d.wall,s)+Vector2(4.0,-4.0)
		var available:=P.subtract_bands(span,banned)
		var options:Array[Vector2]=[]
		for v in available:
			if v.y-v.x>2.0*HALF: options.append(v)
		if options.is_empty(): continue
		var interval:=options[(roll>>14)%options.size()]
		var u:=lerpf(interval.x+HALF,interval.y-HALF,A.draw(k,id,10012))
		var n:=Vector3(s.x,0,s.y)
		var edge:=P._edge(d.wall,s)
		var anchor:=Vector3(edge,y,u) if s.x else Vector3(u,y,edge)
		var origin:=anchor+n*(float(d.depth)-RAIL_OFFSET)
		var kind:int=GROUPS[m.role][(roll>>22)%4]
		_site(result,kind,origin,-n,roll,"gallery")
	return result

static func _court(out:Array,q:Dictionary) -> void:
	# A landing beside the stair, leaving the central jump and both run-ups clear.
	var span:=Vector2(q.start,q.a) if q.a-q.start>q.end-q.b else Vector2(q.b,q.end)
	if span.y-span.x<2.0*HALF+4.0 or not _keep(q.roll,85): return
	var origin:Vector3=q.origin+q.x*span.dot(Vector2(0.5,0.5))+q.z*1.09+Vector3.UP*q.level
	_site(out,GROUPS[q.role][(int(q.roll)>>12)%4],origin,q.z,q.roll,"court")

static func platform(k:Vector2i,t:int,p:Dictionary,occupied:bool) -> Array:
	var out:=[]
	if occupied or p.is_empty() or not F.enabled(k): return out
	var roll:=P.h5(k.x,k.y,t,10013)
	if not _keep(roll,92): return out
	var s:Vector2i=p.side
	var rect:Rect2=p.rect
	var length:=rect.size.y if s.x else rect.size.x
	var depth:=rect.size.x if s.x else rect.size.y
	var n:=Vector3(s.x,0,s.y)
	var along:=Vector3.UP.cross(-n)
	var mid:=Vector3(rect.get_center().x,p.y,rect.get_center().y)
	var edge:=mid+n*depth*0.5
	var sign_u:=1.0 if roll&1 else -1.0
	if not Sites.has_clear_band(k,s,p.y+0.05,p.y+7.7): return out
	var large:=depth>=15.0 and length>=26.0
	var u:=sign_u*(length*0.5-(7.4 if large else 4.7))
	var kind:=K.LOADING if large else K.POST
	_site(out,kind,edge+along*u-n*(3.25 if large else 2.2),-n,roll,"pad")
	if length>31.0:
		_site(out,K.POST if large else K.REPAIR,edge-along*sign_u*(length*0.5-5.0)-n*2.35,
			-n,P.h5(k.x,k.y,t,10014),"pad")
	return out

static func bridge(b:Dictionary,roof:Dictionary,dock:Dictionary) -> Array:
	var out:=[]
	if b.a in C.PINNED_LOTS or b.b in C.PINNED_LOTS: return out
	if not dock.is_empty() and dock.a==b.a and dock.t==b.t and dock.axis==b.axis: return out
	var length:=float(b.to)-float(b.from)
	if length<35.0: return out
	var roll:=P.h5(b.a.x,b.a.y,b.t*2+b.axis,10015)
	if not _keep(roll,86 if b.t==0 else 53): return out
	var along:=Vector3.RIGHT if b.axis==0 else Vector3.BACK
	var n:=Vector3.BACK if b.axis==0 else Vector3.RIGHT
	var base:=along*float(b.from)+n*float(b.lateral)+Vector3.UP*float(b.y)
	if not roof.is_empty(): n=-Vector3(roof.side.x,0,roof.side.y)
	elif roll&1: n=-n
	var count:=clampi(floori(length/63.0),1,3)
	for i in count:
		var r:=P.h5(b.a.x,b.a.y,b.t*8+b.axis*4+i,10016)
		var at:=length*(i+0.36+float(r%29)*0.01)/count
		var origin:=base+along*at+n*float(b.width)*0.5
		_site(out,K.RELAY if (r>>7)%3==0 else K.BEACON,origin,-n,r,"bridge")
	return out
