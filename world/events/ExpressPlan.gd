extends RefCounted
## One right of way per non-overlapping sector. The bridges are transverse
## access streets only. The two berths, track and train share one solution.
const C:=preload("res://world/city/CityConfig.gd")
const P:=preload("res://world/city/CityPlan.gd")
const Viaduct:=preload("res://world/city/Viaduct.gd")
const Dispatch:=preload("res://world/events/DispatchDock.gd")
const Bypass:=preload("res://world/city/BypassV7.gd")
const SIZE:=7
const BASE:=Vector2i(0,1-SIZE)
const RADIUS:=82.0
const ARC:=PI*RADIUS*0.5
const BERTH:=52.0
const FLAT:=41.0
const OFFSET:=10.2
const MAX_GRADE:=0.24
static var _sectors:={}

static func sector(k:Vector2i) -> Vector2i:
	k-=BASE
	return Vector2i(floori(float(k.x)/SIZE),floori(float(k.y)/SIZE))

static func route(cell:Vector2i,dock:Dictionary={}) -> Dictionary:
	if not C.DISTRICT_EVENTS: return {}
	if not _sectors.has(cell):
		if _sectors.size()>512: _sectors.clear()
		_sectors[cell]=_choose(cell)
	var q:Dictionary=_sectors[cell]
	if q.is_empty() or dock.is_empty(): return q
	for stop:Dictionary in q.terminals:
		if stop.a==dock.a and stop.t==dock.t and stop.axis==dock.axis: return {}
	# Do not change the other end of a line when the scenario is unloaded.
	if dock.has("bounds") and q.bounds.intersects(dock.bounds): return {}
	return q

static func _choose(cell:Vector2i) -> Dictionary:
	var roll:=P.h5(cell.x,cell.y,0,11701)
	for axis in [P.PX,P.PZ]:
		var q:=_pair(cell,roll,axis)
		if not q.is_empty(): return q
	return {}

static func _pair(cell:Vector2i,roll:int,axis:Vector2i) -> Dictionary:
	var low:=cell*SIZE+BASE
	var across:=Vector2i(axis.y,axis.x)
	# Try both directions on both axes. No cross-sector claims and no
	# changes to viaducts, dispatch locks, reserved lots or gallery topology.
	var ends:=[]
	var starts:=[]
	for i in SIZE:
		for j in SIZE:
			var k:=low+Vector2i(i,j)
			if (k-low)[axis.y]<SIZE-1 and P.r(k.x,k.y,axis.y,13)<=0.85:
				var start:=P.bridge(k,axis,0)
				if _available(start): starts.append(start)
			if (k-low)[axis.x]==SIZE-1: continue
			for t in [4,-4,3,-3,5,-5,6,-6]:
				# Cheap rejection before constructing cold tower plans. As in
				# CityPlan.bridge, long spans and colossi cannot host a station.
				if P.r(k.x,k.y,t*2+across.y,13)>0.55: continue
				if P.r(k.x,k.y,t,10)>=0.38 or P.r(k.x+across.x,k.y+across.y,t,10)>=0.38: continue
				var b:=P.bridge(k,across,t)
				if _available(b): ends.append(b)
	if starts.is_empty() or ends.is_empty(): return {}
	if cell==Vector2i.ZERO: starts.sort_custom(func(a,b): return a.a.length_squared()<b.a.length_squared())
	var first:=0 if cell==Vector2i.ZERO else roll%starts.size()
	for i in starts.size():
		var a:Dictionary=starts[(i+first)%starts.size()]
		for j in ends.size():
			var b:Dictionary=ends[(j+(roll>>8))%ends.size()]
			var dx:float=b.a[axis.y]-a.a[axis.y]-0.5
			var dz:float=b.a[axis.x]-a.a[axis.x]+0.5
			if minf(absf(dx),absf(dz))<1.5 or Vector2(dx,dz).length()<3.7: continue
			var q:=_connect(a,b,axis*signi(int(dx)),across*signi(int(dz)),roll)
			if not q.is_empty(): return q
	return {}

static func _available(b:Dictionary) -> bool:
	if b.is_empty() or b.long or b.a in C.PINNED_LOTS or b.b in C.PINNED_LOTS: return false
	if P.lot(b.a).get("colossus",false) or P.lot(b.b).get("colossus",false): return false
	var mid:float=(b.a[b.axis]+0.5)*C.LOT
	if minf(mid-b.from,b.to-mid)<25 or not Viaduct.plan(b).is_empty() or not Dispatch.plan(b,{},{}).is_empty(): return false
	var s:Vector2i=b.b-b.a
	var brace:=P.strut(b.a,s,b.t)
	if not brace.is_empty() and (brace.rise!=0 or brace.y-brace.thick*0.5-b.y<15.3): return false
	if P.strut(b.a,s,b.t-1).get("rise",0)!=0: return false
	return true

static func _terminal(b:Dictionary,dir:Vector3,back:bool) -> Dictionary:
	var z:=dir.cross(Vector3.UP)
	var out:Vector3=-dir if back else dir
	var mid:float=(b.a[b.axis]+0.5)*C.LOT
	var rail:=Vector3(0,b.y,0)
	rail[b.axis*2]=mid
	rail[2-b.axis*2]=b.lateral
	var edge:Vector3=rail+out*b.width*0.5-z*OFFSET
	var gate:=edge[b.axis*2]
	return {"a":b.a,"axis":b.axis,"t":b.t,"side":Vector2i(out.x,out.z),
		"gates":[Vector2(gate-4.2,gate+4.2)],"entry":edge,"origin":edge+out*BERTH,
		"x":dir,"z":z,"back":back,"tone":P.lot(b.a).tint,"stop":edge+out*BERTH+z*OFFSET}

static func _connect(a:Dictionary,b:Dictionary,outgoing:Vector2i,incoming:Vector2i,roll:int) -> Dictionary:
	var first:=_terminal(a,Vector3(incoming.x,0,incoming.y),false)
	var last:=_terminal(b,Vector3(outgoing.x,0,outgoing.y),true)
	var delta:Vector3=last.stop-first.stop
	var turn:=delta.dot(first.x)-RADIUS
	var run:=turn+ARC+delta.dot(last.x)-RADIUS
	if Vector2(delta.x,delta.z).length()<950 or run<1050 or absf(delta.y)>0.19*(run-2*FLAT): return {}
	var q:={"terminals":[first,last],"length":run,"turn":turn,"origin":first.stop,
		"roll":roll,"cars":5,"stops":[0.0,run],"centre":(first.stop+last.stop)*0.5,
		"bounds":AABB(first.stop,Vector3.ZERO).expand(last.stop).grow(85)}
	var knots:=[Vector2(FLAT,first.stop.y)]
	# At each row, pass between existing structures. A passage can move
	# vertically, but never sideways into a tower or into another corridor.
	for i in 2:
		var t:Dictionary=q.terminals[i]
		var step:Vector2i=t.side
		var s:=P.PX if t.axis==0 else P.PZ
		var other:Dictionary=q.terminals[1-i]
		var n:=floori(absf(other.a[other.axis]+0.5-t.a[other.axis]))
		for j in range(n+1):
			var k:Vector2i=t.a+step*j
			if not _open(k,s,mini(0,b.t),maxi(0,b.t)): return {}
			if j==0: continue
			var at:float=(k[1-t.axis]*C.LOT-t.stop[2-t.axis*2])*(step.x+step.y)
			if i==1: at=run-at
			var target:=lerpf(first.stop.y,last.stop.y,(at-FLAT)/(run-2*FLAT))
			var y:=_level(k,s,target,signf(delta.y)*(step.x+step.y)*(1 if i==0 else -1))
			if not is_finite(y): return {}
			knots.append(Vector2(at,y))
	knots.append(Vector2(run-FLAT,last.stop.y))
	knots.sort()
	var tangents:=PackedFloat32Array()
	tangents.resize(knots.size())
	for i in range(1,knots.size()-1):
		var d:Vector2=knots[i+1]-knots[i-1]
		tangents[i]=d.y/d.x
	# Check the derivative at both ends and at its interior extremum.
	for i in knots.size()-1:
		var d:Vector2=knots[i+1]-knots[i]
		var start:=tangents[i]
		var end:=tangents[i+1]
		var slope:=d.y/d.x
		var aa:=3*(start+end-2*slope)
		var bb:=6*slope-4*start-2*end
		var u:=clampf(-bb/(2*aa),0,1) if absf(aa)>0.0001 else 0.0
		var peak:=(aa*u+bb)*u+start
		if maxf(absf(start),absf(peak))>MAX_GRADE: return {}
		if minf(peak*signf(delta.y),start*signf(delta.y))<0: return {}
	q.knots=knots
	q.tangents=tangents
	return q

static func _open(k:Vector2i,s:Vector2i,lo:int,hi:int) -> bool:
	var at:=(Vector2(k)+Vector2(s)*0.5)*C.LOT
	if P.Giga.blocks(Rect2(at-Vector2.ONE*95,Vector2.ONE*190)): return false
	for key in [k,k+s]:
		var l:=P.lot(key)
		if l.is_empty(): continue
		if l.get("colossus",false) or l.has("giga"): return false
		var side:=s if key==k else -s
		if P._drum_blocks(key,side,P.tier_y(lo)-8): return false
		for t in range(lo,hi+1):
			var y:=P.tier_y(t)
			var wall:=P.rect_at(l,y)
			if wall.size==Vector2.ZERO: continue
			if absf(P._edge(wall,side)-at[s.y])<31: return false
			var pad:=P.platform(key,t)
			if not pad.is_empty() and pad.side==side and absf(P._edge(pad.rect,side)-at[s.y])<10: return false
	return true

# Obstacles are intervals of forbidden floor height at the crossing centre.
# Extend by the lateral offset times the steepest allowed grade. This covers
# the whole crossing, including side-mounted shuttles and support trusses.
static func _block(bands:Array,lo:float,hi:float,offset:float,slope:float,width:float) -> void:
	var margin:=(absf(offset)*0.5+width)*MAX_GRADE
	var shift:=offset*slope*MAX_GRADE*0.5
	lo-=shift
	hi-=shift
	bands.append(Vector2(lo-13.0-margin,hi+3.0+margin))

static func _level(k:Vector2i,s:Vector2i,target:float,slope:=1.0) -> float:
	var bands:=[]
	var mid:=k[s.x]*C.LOT
	var tier:=P.tier_of(target)
	for t in range(tier-2,tier+2):
		var y:=P.tier_y(t)
		var b:=P.bridge(k,s,t)
		if b.is_empty(): b=P.bridge(k-s,s,t)
		if not b.is_empty() and (b.a==k or b.long):
			_block(bands,y-10,y+9,b.lateral-mid,slope,22)
		var v:=Bypass.plan(k,s,t)
		if not v.is_empty(): _block(bands,y-8,y+17,v.u-mid,slope,24)
		var st:=P.strut(k,s,t)
		if not st.is_empty():
			_block(bands,minf(st.y,st.y+st.rise)-10,maxf(st.y,st.y+st.rise)+9,st.lateral-mid,slope,st.width*0.5)
		var tr:=P.trunk(k,s,t)
		if not tr.is_empty():
			_block(bands,tr.y-tr.radius-2,tr.y+tr.radius*1.4,tr.lateral+tr.radius*1.3*tr.count-mid,slope,tr.radius*1.3*tr.count)
		if P.r(k.x,k.y,t*2+s.y,60)<=0.18 and not P.lot(k).is_empty() and not P.lot(k+s).is_empty():
			var ra:=P.rect_at(P.lot(k),y+40)
			var rb:=P.rect_at(P.lot(k+s),y+40)
			var lo:=maxf(ra.position[s.x],rb.position[s.x])
			var hi:=minf(ra.end[s.x],rb.end[s.x])
			if hi-lo>6: _block(bands,y+33,y+42,lerpf(lo+2,hi-2,P.r(k.x,k.y,t,61))+2.4-mid,slope,4)
	for i in 51:
		var y:=target+ceili(i*0.5)*(1.0 if i%2 else -1.0)
		var clear:=true
		for band:Vector2 in bands:
			if y>=band.x and y<=band.y:
				clear=false
				break
		if clear: return y
	return INF

static func height(q:Dictionary,d:float) -> float:
	var nodes:Array=q.knots
	if d<=nodes[0].x: return nodes[0].y
	for i in nodes.size()-1:
		var a:Vector2=nodes[i]
		var b:Vector2=nodes[i+1]
		if d>b.x: continue
		var u:=(d-a.x)/(b.x-a.x)
		return lerpf(a.y,b.y,u*u*(3-2*u))+(b.x-a.x)*u*(1-u)*((1-u)*q.tangents[i]-u*q.tangents[i+1])
	return nodes.back().y

static func point(q:Dictionary,d:float) -> Vector3:
	var t:float=d-q.turn
	var a:Vector3=q.terminals[0].x
	var b:Vector3=q.terminals[1].x
	var p:Vector3=q.origin+a*minf(d,q.turn)
	if t>0:
		var u:=minf(PI*0.5,t/RADIUS)
		p+=a*(RADIUS*sin(u))+b*(RADIUS*(1-cos(u))+maxf(0,t-ARC))
	p.y=height(q,d)
	return p

# Differentiate the Hermite grade and circular bend directly. Subtracting two
# float world points a metre apart made the suspension jitter on distant lines.
static func grade(q:Dictionary,d:float) -> float:
	var nodes:Array=q.knots
	if d<=nodes[0].x: return 0.0
	for i in nodes.size()-1:
		var a:Vector2=nodes[i]
		var b:Vector2=nodes[i+1]
		if d>b.x: continue
		var u:=(d-a.x)/(b.x-a.x)
		return 6*u*(1-u)*(b.y-a.y)/(b.x-a.x)+(1-u)*(1-3*u)*q.tangents[i]+u*(3*u-2)*q.tangents[i+1]
	return 0.0

# Local X follows the rails. A level platform at either terminal is exact.
static func frame(q:Dictionary,d:float) -> Transform3D:
	var u:=clampf((d-q.turn)/RADIUS,0.0,PI*0.5)
	var heading:Vector3=q.terminals[0].x*cos(u)+q.terminals[1].x*sin(u)
	var x:=(heading+Vector3.UP*grade(q,d)).normalized()
	var z:=x.cross(Vector3.UP).normalized()
	return Transform3D(Basis(x,z.cross(x),z),point(q,d)-q.origin)
