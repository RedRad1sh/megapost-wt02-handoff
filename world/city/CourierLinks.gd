extends RefCounted
## Pure routing between existing walking surfaces. No RNG or node lookups.
const P := preload("res://world/city/CityPlan.gd")
const C := preload("res://world/city/CityConfig.gd")
const Span := preload("res://world/city/CourierSpan.gd")
const Vent := preload("res://world/events/VentLink.gd")
const Express := preload("res://world/events/ExpressPlan.gd")
const HALF_GATE := 3.8
const MARGIN := 10.0

static func _axis(s:Vector2i) -> Vector3:
	return Vector3(s.x,0,s.y)

static func _edge(d:Dictionary,s:Vector2i) -> float:
	return P._edge(d.wall,s)+d.depth*(s.x+s.y)

static func _gate(u:float) -> Vector2:
	return Vector2(u-HALF_GATE,u+HALF_GATE)

static func _exclude(key:Vector2i, t:int, side:Vector2i, blocked:Array[Vector2]) -> void:
	var axis:=absi(side.x)
	var d:=P.deck(key,t)
	if d.is_empty(): return
	for gap:Vector2 in P.gallery_gaps(key,t)[side]:
		blocked.append(gap+Vector2(-MARGIN,MARGIN))
	for gap:Vector2 in Vent.Transfer.parapet_gaps(key,t).get(side,[]):
		blocked.append(gap+Vector2(-8,8))
	for hole:Rect2 in P.lift_holes(key,t):
		blocked.append(Vector2(hole.position[axis]-6,hole.end[axis]+6))
	var f:=Vent.Routes.at(key,t)
	var g:=Vent.Grips.at(key,t,d)
	for row in [[f,"footprint"],[g,"bounds"]]:
		if row[0].get("side")!=side: continue
		var r:Rect2=row[0][row[1]]
		blocked.append(Vector2(r.position[axis]-5,r.end[axis]+5))

static func _train_clear(q:Dictionary, key:Vector2i, dock:Dictionary={}) -> bool:
	var rail:=Express.route(Express.sector(key),dock)
	if rail.is_empty(): return true
	var end:Vector3=q.origin+q.x*q.length+Vector3.UP*q.rise
	var bounds:=AABB(q.origin,Vector3.ZERO).expand(end).grow(24)
	if not bounds.intersects(rail.bounds):return true
	for d in range(0,ceili(rail.length)+8,8):
		if bounds.has_point(Express.point(rail,minf(d,rail.length))): return false
	return true

## On the unoccupied side of the long scenario bridge, first try to reach
## an actual gallery on the next tower, preferably one storey up.
static func dock_route(site:Dictionary) -> Dictionary:
	var axis:=P.PX if site.axis==0 else P.PZ
	var b:=P.bridge(site.a,axis,site.t)
	var side:Vector2i=-site.side
	var x:=_axis(side)
	var along:=_axis(axis)
	var lip:float=b.lateral+float(side.x+side.y)*b.width*0.5
	var target:Vector2i=site.lot+side
	var roll:=P.h5(site.lot.x,site.lot.y,site.t,24071)
	var l:=P.lot(target)
	if not l.is_empty() and not l.get("colossus",false) and not l.has("giga") and target not in C.PINNED_LOTS:
		for dt in [1,-1,0]:
			var t:int=site.t+dt
			var d:=P.deck(target,t)
			if d.is_empty() or P.bridges_at(target,t).is_empty() or P._drum_blocks(target,-side,d.y):continue
			var length:=(_edge(d,-side)-lip)*(side.x+side.y)
			if length<121.0 or length>237.0:continue
			var wall:Rect2=d.wall
			var window:=Vector2(maxf(site.at-32,wall.position[site.axis]+12), minf(site.at+32,wall.end[site.axis]-12))
			if window.y<window.x:continue
			var banned:Array[Vector2]=[]
			_exclude(target,t,-side,banned)
			var u:=INF
			for seg:Vector2 in P.subtract_bands(window,banned):
				var at:=clampf(site.at,seg.x,seg.y)
				if absf(at-site.at)<absf(u-site.at):u=at
			if not is_finite(u): continue
			var start:Vector3=along*u+x.abs()*lip+Vector3.UP*b.y
			var q:=Span.layout(start,x,along,length,d.y-b.y,roll,Span.Cut.WALL,l.tint)
			if not _train_clear(q,target,site): continue
			q.merge({"side":side,"gates":[_gate(u)],"gate":_gate(u),"dest":Vector3i(target.x,t,target.y)})
			return q
	# No facing gallery. Both ends bolt to the outside of the same truss.
	var sign_x:=1 if b.to-site.at>=site.at-b.from else -1
	var length:float=maxf(b.to-site.at,site.at-b.from)-24.0
	var cell:Vector2i=b.b if sign_x>0 else b.a
	var start:Vector3=along*(site.at+sign_x*8.0)+x.abs()*lip+x*(HALF_GATE+6.7)+Vector3.UP*b.y
	var q:=Span.layout(start,along*sign_x,-x,length,0.0,roll,Span.Cut.SHAFT,P.lot(cell).tint)
	var gates:=[]
	for distance:float in [Span.END*0.5,length-Span.END*0.5]:
		var u:float=site.at+sign_x*(8.0+distance)
		gates.append(Vector2(u-3.5,u+3.5))
	q.merge({"side":side,"gates":gates,"flank":true,"dest":Vector3i(cell.x,site.t,cell.y)})
	return q
