extends RefCounted
## One maintenance line on a real exterior gallery. The walk chunk owns all of it;
## planning never reads physics or depends on which neighbouring chunk loaded first.
const P := preload("res://world/city/CityPlan.gd")
const I := preload("res://world/city/CityInteriors.gd")
const R := preload("res://world/city/CityResidential.gd")
const W := preload("res://world/city/CityWarren.gd")
const Post := preload("res://world/city/CityPostal.gd")
const HALF_SPAN := 12.15
const WALL_OFFSET := 1.10 # Existing service lights are closer to the wall.
const RUN_DEPTH := 5.15   # Includes pipe, capsule, and its unobstructed exit.
const FREE_LANE := 2.70   # Clear ordinary delivery lane outside the optional route.
const HEADROOM := 8.90
static var _sites: Dictionary = {}
static var _attachment_bands: Dictionary = {}

static func has_clear_band(key: Vector2i, side: Vector2i, lo: float, hi: float) -> bool:
	var id := Vector3i(key.x,P.SIDES.find(side),key.y)
	if not _attachment_bands.has(id):
		if _attachment_bands.size() >= 1024: _attachment_bands.clear()
		_attachment_bands[id] = P.side_clear(key,side)
	for band: Vector2 in _attachment_bands[id]:
		if band.x < hi and band.y > lo: return false
	return true

static func at(key: Vector2i, tier: int) -> Dictionary:
	var id := Vector3i(key.x,tier,key.y)
	var starter := id == Vector3i.ZERO
	# At most one candidate in any three successive storeys of the same tower.
	if not starter and (posmod(tier,3) != P.h(key.x,key.y,0,1520)%3 or P.r(key.x,key.y,tier,1521)>0.53): return {}
	if _sites.has(id): return _sites[id]
	var deck := P.deck(key,tier)
	if deck.is_empty() or float(deck.depth) < WALL_OFFSET+RUN_DEPTH+FREE_LANE: return {}
	var lot := P.lot(key); var y := float(deck.y); var wall: Rect2 = deck.wall
	if lot.has("giga") or lot.get("colossus",false) or P.rect_at(lot,y+HEADROOM+0.12)!=wall or P.rect_at(lot,y-2.20)!=wall: return {}
	var out := _choose(key,tier,lot,deck,wall,starter)
	if _sites.size() >= 2048: _sites.clear()
	_sites[id]=out
	return out

static func _choose(key:Vector2i,tier:int,lot:Dictionary,deck:Dictionary,wall:Rect2,starter:bool)->Dictionary:
	var y := float(deck.y); var interiors := I.plan(key); var mail := Post.at(key,tier)
	var warrens := W.at(key,tier); var nests := R.nests(key,tier); var floor_rects := P.gallery_rects(key,tier)
	var excluded:Array[Rect2]=[]
	for pair:Array in P.bridges_at(key,tier): excluded.append(P.bridge_rect(pair[1]).grow(FREE_LANE))
	var platform := P.platform(key,tier)
	if not platform.is_empty(): excluded.append((platform.rect as Rect2).grow(FREE_LANE))
	for hole:Rect2 in P.lift_holes(key,tier): excluded.append(hole.grow(2.0))
	if not interiors.is_empty() and int(interiors.tier)==tier: excluded.append(_foot(interiors.door).grow(3.0))
	if not mail.is_empty(): excluded.append(_foot(mail.mouth).grow(3.2))
	for w:Dictionary in warrens: excluded.append(_foot(w.niche).grow(2.0))
	for nest:Dictionary in nests: excluded.append(_foot(nest.bounds).grow(1.6))
	var first := P.h(key.x,key.y,tier,1522)%4
	var start_face := Vector2i.RIGHT if lot.lift_side!=Vector2i.RIGHT else Vector2i.LEFT
	if starter: first=P.SIDES.find(start_face)
	for k in 4:
		var side:Vector2i=P.SIDES[(first+k)%4]
		if side==lot.lift_side or P._drum_blocks(key,side,y): continue
		if not platform.is_empty() and side == platform.side: continue # Keep the freight/warden frontage clear.
		var si := P.SIDES.find(side)
		if not has_clear_band(key,side,y+0.10,y+HEADROOM+0.12): continue
		var along_z:=side.x!=0
		var lo:float=(wall.position.y if along_z else wall.position.x)+HALF_SPAN+1.3
		var hi:float=(wall.end.y if along_z else wall.end.x)-HALF_SPAN-1.3
		if hi<lo: continue
		var n:=Vector3(side.x,0,side.y)
		var tangent:=Vector3.BACK if along_z else Vector3.RIGHT
		var seed_u:=P.r(key.x,key.y,tier*4+si,1523)
		if starter and side==start_face:
			# Default camera looks along -Z. Both the handhold and the blue exit are ahead, not directly under spawn.
			tangent=Vector3.FORWARD; seed_u=clampf((wall.get_center().y+6.0-25.0-lo)/maxf(hi-lo,.01),0,1)
		elif P.h(key.x,key.y,tier*4+si,1524)%2!=0: tangent=-tangent
		for f:float in [seed_u,0.15,0.85,0.50,0.0,1.0]:
			var u:=lerpf(lo,hi,f); var edge:=P._edge(wall,side)
			var base:Vector3=(Vector3(edge,y,u) if along_z else Vector3(u,y,edge))+n*WALL_OFFSET
			var horizontal:=tangent.abs()*HALF_SPAN+n.abs()*((RUN_DEPTH+0.93)*0.5)
			var mid:=base+n*((RUN_DEPTH-0.93)*0.5)
			var foot:=Rect2(Vector2(mid.x-horizontal.x,mid.z-horizontal.z),2.0*Vector2(horizontal.x,horizontal.z))
			var safe_floor:=false
			for floor_rect:Rect2 in floor_rects:
				if floor_rect.encloses(foot): safe_floor=true; break
			if not safe_floor: continue
			var clear:=true
			for r:Rect2 in excluded:
				if r.intersects(foot,true): clear=false; break
			if clear:
				return {"id":Vector3i(key.x,tier,key.y),"base":base,"normal":n,"tangent":tangent,"side":side,
					"variant":0 if starter else P.h(key.x,key.y,tier,1525)%3,"anchor_depth":WALL_OFFSET+0.10,"footprint":foot}
	return {}

static func _foot(b:AABB)->Rect2:
	return Rect2(b.position.x,b.position.z,b.size.x,b.size.z)
