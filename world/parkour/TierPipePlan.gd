extends RefCounted
## All coordinates are world metres. The key is the UPPER gallery, never "next available deck".
const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const Inside := preload("res://world/city/CityInteriors.gd")
const Postal := preload("res://world/city/CityPostal.gd")
const Warren := preload("res://world/city/CityWarren.gd")
const Homes := preload("res://world/city/CityResidential.gd")

# u is distance along the positive world lateral axis, v is distance out from the upper fascia.
const UPPER_GATE := Vector2(1.28, 3.72)
const LOWER_GATE := Vector2(-1.44, 3.72)
const SIDE_BUFFER := 3.0
const MIN_DEPTH := 11.0
const MAX_STAGGER := 2.15
const AXIS_STANDOFF := 1.20
const OUTER_MARGIN := 1.05
const FIRST := Vector3i(0, 1, 0)
const BRIDGE_RING := Vector3i(1, 0, 1)
static var _cache := {}

static func _selected(k: Vector2i, t: int) -> bool:
	if t <= C.TIER_MIN or t > C.TIER_MAX: return false
	var id := Vector3i(k.x,t,k.y)
	if k == Vector2i.ZERO or k == Vector2i(1,1): return id == FIRST or id == BRIDGE_RING
	# One parity per tower: two risers never compete for the same landings.
	return posmod(t,2) == P.h(k.x,k.y,0,18291)%2 and P.h(k.x,k.y,t,18292)%4 == 0

static func at(k: Vector2i, t: int) -> Dictionary:
	if not _selected(k,t): return {}
	var id := Vector3i(k.x,t,k.y)
	if not _cache.has(id):
		if _cache.size() >= 2048: _cache.clear()
		_cache[id] = _plan(k,t)
	return _cache[id]

static func _plan(k: Vector2i, t: int) -> Dictionary:
	var high := P.deck(k,t)
	var low := P.deck(k,t-1)
	if high.is_empty() or low.is_empty() or not is_equal_approx(float(high.y)-float(low.y),46.0): return {}
	var wall: Rect2 = high.wall
	var stagger := float(low.depth)-float(high.depth)
	var l := P.lot(k)
	if wall != low.wall or absf(stagger) > MAX_STAGGER or minf(high.depth,low.depth) < MIN_DEPTH: return {}
	if l.has("colossus") or l.has("giga"): return {}
	if P.rect_at(l,float(low.y)-3.0) != wall or P.rect_at(l,float(high.y)+3.0) != wall: return {}
	# Exclude whole faces for shafts, delivery terminals, residences, platform workers and doors.
	var skip := {l.lift_side:true, -(l.lift_side as Vector2i):true}
	var interior := Inside.plan(k)
	if not interior.is_empty() and int(interior.tier) in [t-1,t]: skip[interior.side] = true
	var dr := P.drum(k)
	if not dr.is_empty() and float(dr.top)+9.0 >= float(low.y)-2.5: skip[dr.side] = true
	for level: int in [t-1,t]:
		var plat := P.platform(k,level)
		if not plat.is_empty(): skip[plat.side] = true
		var post := Postal.at(k,level)
		if not post.is_empty(): skip[post.s] = true
		for w in Warren.at(k,level): skip[w.s] = true
		for home in Homes.nests(k,level): skip[home.s] = true
	if skip.size() == 4: return {}
	var mouths := [P.gallery_gaps(k,t),P.gallery_gaps(k,t-1)]
	var first := P.h(k.x,k.y,t,18293)%4
	for i in 4:
		var s := P.SIDES[(first+i)%4]
		if skip.has(s): continue
		var pipe_v := maxf(stagger,0.0)+AXIS_STANDOFF
		# Stay on our half of the canyon even with both neighbouring platforms at maximum reach.
		var needed := float(high.depth)+pipe_v+OUTER_MARGIN+2.0
		if minf(P.free_on_side(k,s,high.y),P.free_on_side(k,s,low.y))*0.5 < needed: continue
		var whole := Vector2(wall.position.y,wall.end.y) if s.x != 0 else Vector2(wall.position.x,wall.end.x)
		whole += Vector2(6.0,-6.0) # corners, cross-face structures and the perpendicular railing
		var blocked: Array[Vector2] = []
		for g in mouths:
			for mouth: Vector2 in g[s]: blocked.append(mouth)
		if not _attachments(k,s,t,blocked): continue
		# Work on our own intervals; never append to a CityPlan array.
		var best := Vector2.ZERO
		for strip in P.subtract_bands(whole,blocked):
			var allowed := Vector2(strip.x-LOWER_GATE.x+SIDE_BUFFER,strip.y-LOWER_GATE.y-SIDE_BUFFER)
			if allowed.y-allowed.x > best.y-best.x: best = allowed
		if best.y <= best.x: continue
		var u := snappedf(best.x+(best.y-best.x)*0.5,0.05)
		var normal := Vector3(s.x,0,s.y)
		var along := Vector3.BACK if s.x != 0 else Vector3.RIGHT
		var edge := P._edge(wall,s) + float(s.x+s.y)*float(high.depth)
		var lip := Vector3(edge,high.y,u) if s.x != 0 else Vector3(u,high.y,edge)
		return {"id":Vector3i(k.x,t,k.y),"side":s,"normal":normal,"along":along,"u":u,
			"high_lip":lip,"low_lip":lip+normal*stagger+Vector3.DOWN*46.0,
			"axis":lip+normal*pipe_v,"v":pipe_v,"stagger":stagger}
	return {}

## Only the three potentially overlapping slots, including a rising/descending brace
## owned by the neighbour. There's no need to generate an entire facade or scan all tiers.
static func _attachments(k: Vector2i, s: Vector2i, t: int, blocked: Array[Vector2]) -> bool:
	var own := s.x+s.y > 0
	var a := k if own else k+s
	var dir := s if own else -s
	var lo := P.tier_y(t-1)-2.5
	var hi := P.tier_y(t)+2.5
	# Cable bundles sag and have laterally offset strands. Reserve the whole side for that story.
	if P._cable_on(a,dir,t-1): return false
	for j in range(t-2,t+1):
		var st := P.strut(a,dir,j)
		if not st.is_empty():
			var y := float(st.y); var y1 := y+float(st.rise)
			var dy := float(st.thick)*1.1+2.0
			if minf(y,y1)-dy <= hi and maxf(y,y1)+dy >= lo:
				var half := float(st.width)*0.5+3.0 # end shoes, ribs and side service tube
				blocked.append(Vector2(st.lateral-half,st.lateral+half))
		var tr := P.trunk(a,dir,j)
		if not tr.is_empty():
			var r := float(tr.radius)
			if float(tr.y)-r*1.5-1.0 <= hi and float(tr.y)+r*1.5+1.0 >= lo:
				blocked.append(Vector2(tr.lateral-1.0,tr.lateral+2.6*r*int(tr.count)+1.0))
	return true
