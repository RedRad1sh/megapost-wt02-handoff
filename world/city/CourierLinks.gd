extends RefCounted
## Pure routing between existing walking surfaces. No RNG or node lookups.
const P := preload("res://world/city/CityPlan.gd")
const C := preload("res://world/city/CityConfig.gd")
const Span := preload("res://world/city/CourierSpan.gd")
const Vent := preload("res://world/events/VentLink.gd")
const Express := preload("res://world/events/ExpressPlan.gd")
const Exchange := preload("res://world/events/ExchangeSite.gd")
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
	if P.lot(key).lift_side==side:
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

## A gallery without a crossing can borrow an adjacent tower's connected
## tier. Only the blind end owns geometry. The other chunk plans the same
## opening from the source coordinates, even when it streams in first.
static var _plans:Dictionary={}

static func at(key:Vector2i,t:int) -> Dictionary:
	if not C.COURIER_LINKS or t==0 or key in C.PINNED_LOTS or P.deck(key,t).is_empty():return {}
	var id:=Vector3i(key.x,t,key.y)
	if not _plans.has(id):
		if _plans.size()>=4096:_plans.clear()
		_plans[id]=_choose(key,t)
	return _plans[id]

static func _choose(k:Vector2i,t:int) -> Dictionary:
	if P.lot(k).get("colossus",false) or not P.bridges_at(k,t).is_empty():return {}
	for s:Vector2i in P.SIDES:
		var positive:=s.x+s.y>0
		var a:=k if positive else k+s
		var axis:=s if positive else -s
		if not Vent.Bypass.plan(a,axis,t).is_empty() or not Vent.plan(a,axis,t).is_empty():return {}
	var roll:=P.h5(k.x,k.y,t,24072)
	# Descend toward the main network first. For lots with a blocked
	# diagonal a shorter lateral gallery can still reach a bridge.
	for tier:int in [t-signi(t),t]:
		for i in 4:
			var s:Vector2i=P.SIDES[(roll+i)%4]
			var b:=k+s
			if b in C.PINNED_LOTS or P.deck(b,tier).is_empty() or P.bridges_at(b,tier).is_empty():continue
			var link:=_fit(k,s,t,tier,roll)
			if link.is_empty():continue
			# One arrival per face. Conflicts resolve outward to the tier
			# limit, never back toward the querying deck.
			if tier==0 and t<0 and at(k,1).get("side")==s:continue
			if tier==t and at(k,t+signi(t)).get("dest")==link.dest:continue
			return link
	return {}

static func _fit(k:Vector2i,s:Vector2i,t:int,tier:int,roll:int) -> Dictionary:
	var b:=k+s
	var axis:=absi(s.x)
	var sign_x:=s.x+s.y
	var first:=k if sign_x>0 else b
	var dir:=s.abs()
	var lo:=mini(t,tier)
	var start:=P.deck(k,t)
	var end:=P.deck(b,tier)
	var length:=(_edge(end,-s)-_edge(start,s))*sign_x
	if length<(92 if t==tier else 121) or length>235 or P.lot(b).get("colossus",false):return {}
	var ra:Rect2=start.wall
	var rb:Rect2=end.wall
	var window:=Vector2(maxf(ra.position[axis],rb.position[axis])+7.0,minf(ra.end[axis],rb.end[axis])-7.0)
	if window.y<=window.x:return {}
	var banned:Array[Vector2]=[]
	for pair in [[k,s,t],[b,-s,tier]]:
		var key:Vector2i=pair[0]
		var side:Vector2i=pair[1]
		if P._drum_blocks(key,side,P.tier_y(lo)-8):return {}
		_exclude(key,pair[2],side,banned)
	# A same-storey bridge may own a viaduct or a lateral dispatch dock.
	# Reserve both flanks as well as exposed pipes and diagonal supports.
	for i in ([lo] if tier==t else [lo,lo+1]):
		var bridge:=P.bridge(first,dir,i)
		if not bridge.is_empty():
			# The landing is narrow at bridge height. The wide return
			# sits halfway between tiers. Keep the free flank usable.
			var roof:=Express.Viaduct.plan(bridge)
			var dock:=Express.Dispatch.plan(bridge,roof,{})
			var flank:=dock if roof.is_empty() else roof
			var gap:float=bridge.width*0.5+MARGIN
			var band:=Vector2(bridge.lateral-gap,bridge.lateral+gap)
			if not flank.is_empty():
				var reach:float=14.0 if roof.is_empty() else roof.width+1
				if flank.side.x+flank.side.y>0:band.y+=reach
				else:band.x-=reach
			banned.append(band)
		var bypass:=Vent.Bypass.plan(first,dir,i)
		if not bypass.is_empty():
			var reach:=17 if Exchange.plan(first,dir,i).is_empty() else 42
			banned.append(Vector2(bypass.u-reach,bypass.u+reach))
		var vent:=Vent.plan(first,dir,i)
		if not vent.is_empty():banned.append(vent.gate+Vector2(-18,18))
		for key:Vector2i in [first,first+dir]:
			var p:=P.platform(key,i)
			if p.get("side")== (dir if key==first else -dir):
				banned.append(Vector2(p.rect.position[axis]-17,p.rect.end[axis]+17))
	for i in [lo-1,lo]:
		var brace:=P.strut(first,dir,i)
		if not brace.is_empty() and (i==lo or brace.rise!=0):
			if t==tier and brace.rise==0 and brace.y-0.5*brace.thick>start.y+18.0:continue
			var w:float=brace.width*0.5+18
			banned.append(Vector2(brace.lateral-w,brace.lateral+w))
	var tr:={} if t==tier else P.trunk(first,dir,lo)
	if not tr.is_empty():banned.append(Vector2(tr.lateral-18,tr.lateral+tr.count*tr.radius*2.6+18))
	if t!=tier and P._cable_on(first,dir,lo):
		var y:=P.tier_y(lo)+40
		var r0:=P.rect_at(P.lot(first),y)
		var r1:=P.rect_at(P.lot(first+dir),y)
		var lat:=lerpf(maxf(r0.position[axis],r1.position[axis])+2,minf(r0.end[axis],r1.end[axis])-2,P.r(first.x,first.y,lo,61))
		banned.append(Vector2(lat-17,lat+22))
	var space:=P.subtract_bands(window,banned)
	if space.is_empty():return {}
	var band:=space[(roll>>3)%space.size()]
	var u:=lerpf(band.x,band.y,0.28+float((roll>>11)%45)*0.01)
	var along:=_axis(s)
	var cross_axis:=_axis(Vector2i(dir.y,dir.x))
	var pos:=along.abs()*_edge(start,s)+cross_axis*u+Vector3.UP*float(start.y)
	var cut:=(roll>>7)%3
	# The two-wall shortcut must climb in the uphill direction.
	var reversed:=tier<t
	if reversed:pos+=along*length-Vector3.UP*C.TIER_STEP
	var q:=Span.layout(pos,-along if reversed else along,cross_axis,length,absf(end.y-start.y),roll,cut,Vent.lot_tone(k,b))
	if not _train_clear(q,k) or (Express.sector(k)!=Express.sector(b) and not _train_clear(q,b)):return {}
	q.merge({"side":s,"gate":_gate(u),"dest":Vector3i(b.x,tier,b.y),"source":Vector3i(k.x,t,k.y),"reversed":reversed})
	return q

static func walk(k:Vector2i,t:int,gaps:Dictionary,parent:Node3D=null) -> void:
	if not C.COURIER_LINKS:return
	var owned:=at(k,t)
	if not owned.is_empty():
		gaps[owned.side].append(owned.gate)
		if parent:Span.register_span(parent,owned)
	if P.bridges_at(k,t).is_empty():return
	for s:Vector2i in P.SIDES:
		for far_t in ([-1,1] if t==0 else [t+signi(t),t]):
			var link:=at(k+s,far_t)
			if not link.is_empty() and link.dest==Vector3i(k.x,t,k.y):
				gaps[s].append(link.gate)
