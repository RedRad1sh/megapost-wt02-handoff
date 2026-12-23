extends SceneTree
## godot --headless --path . -s tools/VerifyStreetV10.gd -- res://street.tmp
## python tools/check_planes_v8.py street.tmp
const B := preload("res://world/city/CityBuild.gd")
const S := B.Street
const P := B.P
const Parts := B.Parts
var errors := 0
var decks := 0
var total := 0
var tier_zero := 0
var pieces := 0
var models := {}
var groups := {}
var kinds := {}
var export_file: FileAccess
const Meshes := Parts.StreetMeshes

func check(ok: bool, message: String) -> void:
	if ok: return
	if errors < 8: push_error(message)
	errors += 1

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		export_file = FileAccess.open(args[0],FileAccess.WRITE)
		if not export_file:
			push_error("Cannot export " + args[0])
			quit(1)
			return
	for x in range(-2,3):
		for z in range(-2,3):
			var k := Vector2i(x,z)
			for t in P.deck_tiers(k): _tier(k,t)
	if export_file:
		check(export_file.get_error()==OK,"Could not write geometry")
		export_file.close()
	if B.C.V10_DETAIL_PERCENT==100:
		check(kinds.size()==S.K.size() and groups.size()==4,"Missing equipment or locations")
		check(tier_zero>0,"No street equipment on the starting tier")
	if B.C.V10_DETAIL_PERCENT==0: check(total==0,"Disabled dressing still generated")
	print("V10 decks=",decks," groups=",total," tier0=",tier_zero," pieces=",pieces,
		" models=",models," zones=",groups," kinds=",kinds," errors=",errors)
	quit(1 if errors else 0)

func _tier(k:Vector2i,t:int) -> void:
	decks+=1
	var d:=P.deck(k,t)
	var gaps:=P.gallery_gaps(k,t)
	B.Bypass.walk(k,t,[],gaps)
	var transfers:=B.TransferPipe.parapet_gaps(k,t)
	for s in transfers: gaps[s].append_array(transfers[s])
	B.Vent.walk(k,t,gaps)
	B.Exchange.walk(k,t,gaps)
	B.Links.walk(k,t,gaps)
	var slots:=S.deck(k,t,d,gaps)
	check(slots==S.deck(k,t,d,gaps),"Unstable deck %s/%d" % [k,t])
	var pad:=P.platform(k,t)
	var occupied:=not B.Freight.from_platform(k,t,pad).is_empty() or not B.Wardens.from_platform(k,t,pad).is_empty()
	var freight:=S.platform(k,t,pad,occupied)
	if occupied: check(freight.is_empty(),"Actor platform obstructed")
	slots.append_array(freight)
	for side in [P.PX,P.PZ]:
		var b:=P.bridge(k,side,t)
		if b.is_empty(): continue
		var roof:=B.Viaduct.plan(b)
		var dispatch:=B.Dispatch.plan(b,roof,{})
		if not dispatch.is_empty(): roof=dispatch
		var line:=B.Line.plan(b,roof,{})
		if not line.is_empty(): roof=line
		var dock:={"a":k,"t":t,"axis":b.axis}
		check(S.bridge(b,roof,dock).is_empty(),"Scenario dock obstructed")
		for item in S.bridge(b,roof,{}):
			if not roof.is_empty():
				check(item.front==Vector3(roof.side.x,0,roof.side.y),"Bridge entrance obstructed")
			slots.append(item)
	for site in slots:
		var label:="%s/%d/%s" % [k,t,site.zone]
		groups[site.zone]=groups.get(site.zone,0)+1
		kinds[site.kind]=kinds.get(site.kind,0)+1
		total+=1
		if t==0: tier_zero+=1
		var geo:=Parts.new()
		var bodies:=[]
		S.emit(geo,bodies,[site])
		check(geo.collide and geo.solid_specs().is_empty(),"Leaked collision flags "+label)
		check(bodies.size()>0 and bodies.size()<=12 and geo.count()<=120,"Group budget "+label)
		pieces+=geo.count()
		var front:Vector3=site.front
		var local:=Transform3D(Basis(Vector3.UP.cross(front),Vector3.UP,front),site.origin).affine_inverse()
		var bounds:=AABB()
		for shape in bodies:
			var box:AABB=local*shape[1]*AABB(shape[0]*-0.5,shape[0])
			check(box.has_volume(),"Empty hull "+label)
			if site.zone=="bridge": check(box.end.z<0,"Bridge lane obstructed "+label)
			else: check(box.position.y>=-0.001,"Buried collider "+label)
		check(geo.street_notes.size()==geo.street.get("note",[]).size(),"Read target mismatch "+label)
		for id in geo.street:
			models[id]=models.get(id,0)+geo.street[id].size()
			var unit := Meshes.mesh(id).get_aabb()
			for e in geo.street[id]:
				var xf:=Parts.draw_transform(e)
				check(xf.is_finite() and xf.basis.determinant()>0.0,"Invalid mesh "+label)
				var box:=local*xf*unit
				bounds=box if bounds.size==Vector3.ZERO else bounds.merge(box)
		if export_file: _export(geo)
		if site.zone=="bridge":
			check(bounds.end.z<0.31 and bounds.position.y<0,"Bad cantilever "+label)
			continue
		check(absf(bounds.position.y)<0.001,"Group not seated "+label)
		var world:=local.affine_inverse()*bounds
		var footprint:=Rect2(world.position.x,world.position.z,world.size.x,world.size.z)
		if site.zone=="gallery":
			check(P.gallery_rects(k,t).any(func(f:Rect2)->bool:return f.encloses(footprint)),"No gallery floor "+label)
			check(bounds.position.x>=-S.HALF and bounds.end.x<=S.HALF and float(d.depth)-S.RAIL_OFFSET-bounds.end.z>5.8,"Narrow gallery "+label)
			var side:=Vector2i(-int(front.x),-int(front.z))
			var span:=S.A.span(footprint,side)
			for gate:Vector2 in gaps[side]:
				check(span.y<gate.x-4 or span.x>gate.y+4,"Blocked opening "+label)
			for route in [S.Sites.at(k,t),S.Grips.at(k,t,d)]:
				if not route.is_empty():
					var area:Rect2=route.get("footprint",route.get("bounds"))
					check(not footprint.intersects(area.grow(1.0)),"Blocked parkour "+label)
		elif site.zone=="pad":
			check(pad.rect.grow(-1.0).encloses(footprint),"Cargo outside platform "+label)
		else:
			var found:=false
			for q in S.F.plan(k).courts:
				if q.t!=t: continue
				var x:float=(site.origin-q.origin).dot(q.x)
				var z:float=(site.origin-q.origin).dot(q.z)
				found=found or ((x-S.HALF>q.start and x+S.HALF<q.a or x-S.HALF>q.b and x+S.HALF<q.end)
					and z+bounds.end.z<2.0 and absf(site.origin.y-q.origin.y-q.level)<0.001)
			check(found,"Landing or stair obstructed "+label)

func _export(geo:Parts) -> void:
	for e in geo.street.get("case",[]):
		var xf:=Parts.draw_transform(e)
		var s:=xf.basis.get_scale()
		if xf.basis!=Basis.from_scale(s): continue
		var c:=xf.origin
		export_file.store_csv_line(PackedStringArray([total,e[1].to_html(),c.x,c.y,c.z,s.x,s.y,s.z]))
