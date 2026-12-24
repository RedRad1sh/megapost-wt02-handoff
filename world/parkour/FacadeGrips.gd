extends RefCounted
## Sparse maintenance grips on safe gallery walls. The WALK batch owns both the paint
## and the solid profiles; no extra nodes, activation radius or iteration from the player.
const P := preload("res://world/city/CityPlan.gd")
const Parts := preload("res://world/city/CityParts.gd")
const Sites := preload("res://world/parkour/FacadeRouteSites.gd")
const Pipe := preload("res://world/parkour/TierPipePlan.gd")
const Kit := preload("res://world/parkour/FacadeRouteKit.gd")
const Edge := preload("res://player/parkour/LedgeGeometry.gd")
const I := preload("res://world/city/CityInteriors.gd")
const R := preload("res://world/city/CityResidential.gd")
const W := preload("res://world/city/CityWarren.gd")
const Postal := preload("res://world/city/CityPostal.gd")
const HEADROOM := 7.65
const HALF_WIDTH := 2.25
const FRONT := 3.08
const LIP_DEPTH := 1.24
const PAINT := Color("#c0aa73")
static var _cached: Dictionary = {}

static func at(key: Vector2i, tier: int, deck: Dictionary) -> Dictionary:
	var id := Vector3i(key.x,tier,key.y)
	var starter := id == Vector3i.ZERO
	if not starter and P.r(key.x,key.y,tier,27810) > 0.52: return {}
	if _cached.has(id): return _cached[id]
	var site := _plan(key,tier,deck,starter)
	if _cached.size() >= 2048: _cached.clear()
	_cached[id] = site
	return site

static func _plan(key: Vector2i, tier: int, deck: Dictionary, starter: bool) -> Dictionary:
	if deck.is_empty() or float(deck.depth) < FRONT + 2.7: return {}
	var lot := P.lot(key)
	if lot.get("giga",false) or lot.get("colossus",false): return {}
	var wall: Rect2 = deck.wall
	var y: float = deck.y
	if P.rect_at(lot,y+HEADROOM) != wall: return {}
	var blocked: Array[Rect2] = []
	var original := Sites.at(key,tier)
	if not original.is_empty(): blocked.append((original.footprint as Rect2).grow(0.75))
	for h in P.lift_holes(key,tier): blocked.append(h.grow(1.15))
	for pair in P.bridges_at(key,tier): blocked.append(P.bridge_rect(pair[1]).grow(1.1))
	var platform := P.platform(key,tier)
	if not platform.is_empty(): blocked.append((platform.rect as Rect2).grow(1.35))
	var interior := I.plan(key)
	if not interior.is_empty() and int(interior.tier)==tier: blocked.append(_xz(interior.door).grow(2.4))
	var postal := Postal.at(key,tier)
	if not postal.is_empty(): blocked.append(_xz(postal.mouth).grow(2.0))
	for alcove: Dictionary in W.at(key,tier): blocked.append(_xz(alcove.niche).grow(1.5))
	for home: Dictionary in R.nests(key,tier): blocked.append(_xz(home.bounds).grow(1.2))
	for t in [tier,tier+1]:
		var pipe := Pipe.at(key,t)
		if not pipe.is_empty():
			var at: Vector3 = pipe.axis
			blocked.append(Rect2(at.x-3.1,at.z-3.1,6.2,6.2))
	var floor_rects := P.gallery_rects(key,tier)
	var first := P.h(key.x,key.y,tier,27811)%4
	if starter: first = 1 if lot.lift_side == Vector2i.RIGHT else 0
	for j in 4:
		var side := P.SIDES[(first+j)%4]
		if side == lot.lift_side or P._drum_blocks(key,side,y): continue
		if not platform.is_empty() and side == platform.side: continue
		# Kept in the same cache as the other facade routes: no repeated whole-tower searches.
		if not Sites.has_clear_band(key,side,y+0.2,y+HEADROOM): continue
		var n := Vector3(side.x,0,side.y)
		var tangent := Vector3.BACK if side.x != 0 else Vector3.RIGHT
		var lo := (wall.position.y if side.x != 0 else wall.position.x)+HALF_WIDTH+3.0
		var hi := (wall.end.y if side.x != 0 else wall.end.x)-HALF_WIDTH-3.0
		if hi < lo: continue
		var sign_u := P.r(key.x,key.y,tier*4+j,27812)
		var options: Array[float] = [lerpf(lo,hi,sign_u),lerpf(lo,hi,0.24),lerpf(lo,hi,0.73),lerpf(lo,hi,0.45)]
		if starter and j==0:
			options.push_front(clampf(wall.get_center().y-4.0,lo,hi))
			options.insert(1,clampf(wall.get_center().y-7.0,lo,hi))
		for u in options:
			var edge := P._edge(wall,side)
			var base := Vector3(edge,y,u) if side.x != 0 else Vector3(u,y,edge)
			var center := base+n*(FRONT+0.04)*0.5
			var radius := tangent*HALF_WIDTH+n.abs()*(FRONT-0.04)*0.5
			var foot := Rect2(center.x-radius.x,center.z-radius.z,radius.x*2.0,radius.z*2.0)
			if not floor_rects.any(func(f: Rect2) -> bool: return f.encloses(foot)): continue
			if blocked.any(func(f: Rect2) -> bool: return f.intersects(foot,true)): continue
			return {"id":Vector3i(key.x,tier,key.y), "base":base, "side":side,"normal":n,"along":tangent,
				"entry":base+n*2.78,"bounds":foot,"variant":0 if starter else P.h(key.x,key.y,tier,27813)%3}
	return {}

static func emit(parts: Parts, solids: Array, site: Dictionary) -> void:
	var d := float(site.variant)
	var sway: float = [0.35,-0.43,0.55][site.variant]
	# Flush fronts keep a clear line for the capsule; the short rises let the
	# lead hand touch the next lip before the trail hand has to let go.
	var first:=2.40+d*0.04
	var middle:=3.15+d*0.05
	_piece(parts,solids,site,0.0,first,LIP_DEPTH,1.92+d*.11,0.26,1,0)
	_piece(parts,solids,site,sway,middle,LIP_DEPTH,1.68+d*.15,0.26,1,first)
	_piece(parts,solids,site,sway*.55,3.90+d*0.06,LIP_DEPTH,2.82+d*.18,0.35,2,middle)

static func build_for_tier(parts: Parts, solids: Array, parent: Node3D, key: Vector2i, tier: int, deck: Dictionary) -> void:
	var site := at(key,tier,deck)
	if site.is_empty(): return
	emit(parts,solids,site)
	var routes: Array = parent.get_meta(&"facade_grip_routes",[])
	routes.append(site)
	parent.set_meta(&"facade_grip_routes",routes)

static func _point(s: Dictionary, x: float,y: float,z: float) -> Vector3:
	return s.base+s.along*x+Vector3.UP*y+s.normal*z

static func _piece(parts: Parts, solids: Array, s: Dictionary,x: float,y: float,depth: float,width: float,h: float,kind: int, below:float) -> void:
	var axis: Vector3 = s.along
	var face: Vector3 = (s.normal as Vector3).abs()
	# Sink the back into the facade; only the outside box is a grip shape.
	var sz := axis*width + Vector3.UP*h + face*(depth+0.06)
	var at := _point(s,x,y-h*0.5,(depth-0.06)*0.5)
	parts.box(at,sz,Color("#596366") if kind == 1 else Kit.TREAD, Parts.METAL if kind == 1 else Parts.DECK)
	solids.append([sz,Transform3D(Basis.IDENTITY,at),false,kind])
	# Build down to the previous cap. The old fixed-height braces overlapped
	# on the same plane and stopped in midair under the first hold.
	var recess:=depth-0.20
	var height:=y-h-below
	var brace_size:=axis*(width-0.30)+Vector3.UP*height+face*recess
	var brace_at:=_point(s,x,below+height*0.5,recess*0.5)
	# Seat the first footing through the decorative drainage strip.
	# The physics stops at floor height to keep the deck continuous.
	var seat:=0.12 if below==0 else 0.0
	var embed:Vector3=(Vector3.UP+s.normal)*seat
	parts.box(brace_at-embed*0.5,brace_size+(Vector3.UP+face)*seat,Color("#697275"),Parts.CONCRETE)
	solids.append([brace_size,Transform3D(Basis.IDENTITY,brace_at),false,Edge.NO_GRIP])
	if below==0:
		parts.box(_point(s,x,height*0.55,recess+0.025),axis*0.98+Vector3.UP*1.32+face*0.05,Color("#314048"),Parts.PANEL)
		for i in 4:
			parts.box(_point(s,x,height*0.55+0.41-i*0.16,recess+0.098),axis*0.76+Vector3.UP*0.064+face*0.096,Color("#465256"),Parts.METAL)
	if kind==1:
		parts.box(_point(s,x,y-0.065,depth+0.018),axis*0.49+Vector3.UP*0.07+face*0.036,PAINT,Parts.ROUTE_PAINT)

static func _xz(box: AABB) -> Rect2:
	return Rect2(box.position.x,box.position.z,box.size.x,box.size.z)
