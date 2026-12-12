extends SceneTree
## godot --headless --path . -s res://tools/VerifyFacadesV5.gd
## Проверяет расчёт геометрии и проходимость контрольного пролёта. Не сохраняет сцены.
const C = preload("res://world/city/CityConfig.gd")
const P = preload("res://world/city/CityPlan.gd")
const B = preload("res://world/city/CityBuild.gd")
const F = preload("res://world/city/FacadeV5.gd")
const A = preload("res://world/city/FacadePlanV5.gd")
const Parts = preload("res://world/city/CityParts.gd")
var errors := 0
var counts := {"lots":0,"bays":0,"wings":0,"risers":0,"shafts":0,"tier0_bays":0,"lifts":0,"bridge_samples":0,"near":0,"far":0,"walk_trim":0,"motion":0,"spans":0,"span_samples":0}
var samples: Array = []
var visual_hashes := {}
var unit := AABB(Vector3.ONE*-0.5,Vector3.ONE)
var physics_body: StaticBody3D

func check(ok: bool, description: String):
	if not ok:
		errors+=1
		if errors<16: push_error(description)

func _initialize():
	call_deferred("_run")

func _run():
	if not C.FACADE_V5:
		push_error("Enable FACADE_V5 for the test")
		quit(1)
		return
	var mat := Parts.material()
	check(mat.shader.get_shader_uniform_list().size()>0,"shader")
	for x in range(-2,3):
		for z in range(-2,3): _lot(Vector2i(x,z))
	var signature := var_to_bytes(samples).hex_encode().sha256_text()
	print("route signature ",signature)
	# Повторная генерация с другим порядком обхода без кэша архитектуры.
	A._cache.clear()
	for i in range(24,-1,-1):
		var k := Vector2i(floori(i/5.0)-2,i%5-2)
		check(hash(F.plan(k))==visual_hashes[k],"non-deterministic plan "+str(k))
	if C.LAYOUT_VERSION==4 and C.SEED==418273:
		var k := Vector2i(1,0)
		var ports: Array=F.plan(k).bays
		var port := {}
		for q in ports:
			if q.t==0 and q.s==-P.PX: port=q
		check(not port.is_empty(),"reference dock missing")
		if not port.is_empty():
			check(port.w==20.0 and port.h==11.0 and port.depth==6.0,"dock dimensions")
			await _test_bridge(port)
	await _test_spans()
	if C.SEED==418273:
		if C.LAYOUT_VERSION==4:
			check(signature=="3d5820202987ed8bf668657a417162793d15aebd6634ae342772df0acbf57328","baseline route signature")
		if C.PINNED_LOTS.has(Vector2i(3,2)):
			var pinned:=P.lot(Vector2i(3,2))
			check(absf(pinned.top-477.4321)<0.001 and pinned.lift_side==-P.PX and P.deck_tiers(Vector2i(3,2))==[-5,-3,-2],"pinned lot changed")
	print("v5 ",C.LAYOUT_VERSION," ",JSON.stringify(counts)," errors=",errors)
	quit(1 if errors else 0)

func _lot(k: Vector2i):
	var l := P.lot(k)
	if l.is_empty():
		visual_hashes[k]=hash(F.plan(k))
		return
	var m := F.plan(k)
	visual_hashes[k] = hash(m)
	samples.append([k,l.vols,B.Warren.plan(k),B.Postal.plan(k),B.Interiors.plan(k)])
	counts.lots+=1
	counts.bays+=m.bays.size()
	counts.wings+=m.wings.size()
	counts.risers+=m.risers.size()
	counts.shafts+=m.shafts.size()
	for q in m.bays:
		if q.t==0: counts.tier0_bays+=1
		var b:=P.bridges_at(k,q.t)
		check(b.any(func(pair):return pair[0]==q.s and absf(pair[1].lateral-q.u)<0.01),"dock off axis")
	var deny:=B.Warren.cavities(k,true)
	deny.append_array(B.Postal.cavities(k))
	var inside:=B.Interiors.plan(k)
	if not inside.is_empty():
		deny.append(inside.door)
		deny.append(inside.cavity)
	for box: AABB in m.cuts:
		check(not A._overlap(box,deny,2.0),"interior clearance "+str(k))
		deny.append(box)
	var exits: Array[AABB]=[]
	for t in P.deck_tiers(k):
		var lift:=P.lift(k,t)
		samples.append([t,P.deck(k,t),P.bridges_at(k,t),lift,P.platform(k,t),P.gallery_rects(k,t)])
		if not lift.is_empty():
			var side: Vector2i = l.lift_side
			var u:=float(lift.origin.z) if side.x!=0 else float(lift.origin.x)
			var half:=float(lift.travel)*0.5
			exits.append(A.local_box(side,P._edge(P.deck(k,t).wall,side),u,float(lift.origin.y)+half,3.0,7.85,half*2+3.0,5.2))
			counts.lifts+=1
		var trim:=Parts.new()
		F.gallery(trim,k,t,P.deck(k,t))
		check(trim.solid_specs().is_empty(),"trim collision")
		counts.walk_trim+=trim.count()
	for near in [true,false]:
		var p:=Parts.new()
		B.mass(p,[],k,near)
		for vi in l.vols.size():
			for si in 4: B.face(p,k,vi+1,si,near)
		counts["near" if near else "far"]+=p.count()
		check(p.collide,"leaked collide flag")
		for batch: Array in [p.boxes,p.tubes,p.drums]:
			for data in batch:
				var xf:Transform3D=data[0]
				if not xf.is_finite() or xf.basis.determinant()<=0.0:check(false,"mesh "+str(k))
				if near and data[2].r>=7.0:counts.motion+=1
		# Проёмы должны реально остаться открытыми при обоих уровнях детализации.
		for q in m.bays:
			var void_box:=A.local_box(q.s,q.edge,q.u,q.y+1.5,-1.9,4.0,2.86,3.98)
			for data in p.boxes:
				if data[3] and void_box.intersects((data[0] as Transform3D)*unit):
					check(false,"blocked dock "+str(k)+str(q.t)+" "+str(data[0]))
		if near:
			var skin := Parts.new()
			F.structure(skin,k,true,l)
			for vi in l.vols.size():
				for si in 4:B.face(skin,k,vi+1,si,true)
			for data in skin.solid_specs():
				var box: AABB=(data[0] as Transform3D)*unit
				for lift in exits:
					if box.intersects(lift):check(false,"lift hit "+str(k))

func _test_bridge(q: Dictionary):
	var p:=Parts.new()
	var solids: Array=[]
	for k in [Vector2i.ZERO,Vector2i(1,0)]:
		B.mass(p,solids,k,true)
		for vi in P.lot(k).vols.size():
			for si in 4:B.face(p,k,vi+1,si,true)
	for spec in p.solid_specs():
		var xf: Transform3D=spec[0]
		var box:=xf*unit
		if box.end.y<489.0 or box.position.y>499.0:continue
		solids.append([xf.basis.get_scale(),Transform3D(xf.basis.orthonormalized(),xf.origin),spec[1]==1])
	physics_body=B.solids_body(solids,Vector3.ZERO)
	root.add_child(physics_body)
	await physics_frame
	await physics_frame
	var space:=root.world_3d.direct_space_state
	var capsule:=CapsuleShape3D.new()
	capsule.height=1.89
	capsule.radius=0.39
	var shape:=PhysicsShapeQueryParameters3D.new()
	shape.shape=capsule
	for lane in [-1.6,0.0,1.6]:
		for i in range(26,241):
			var pos:=Vector3(i,q.y,q.u+float(lane))
			shape.transform=Transform3D(Basis.IDENTITY,pos+Vector3.UP)
			var result:=space.intersect_ray(PhysicsRayQueryParameters3D.create(pos+Vector3.UP*0.30,pos-Vector3.UP*0.30))
			check(not result.is_empty() and absf(result.position.y-pos.y)<0.04,"missing floor "+str(pos))
			check(space.intersect_shape(shape,1).is_empty(),"blocked "+str(pos))
			counts.bridge_samples+=1
	physics_body.free()

## Все внутренние пролёты яруса 0. Срез физики строится из массы и её твёрдых деталей.
## У торцов захватываем два метра галереи, не проходим через шахты у самой стены.
func _test_spans():
	var solids: Array = []
	var links: Array = []
	var y:=P.tier_y(0)
	for x in range(-2,3):
		for z in range(-2,3):
			var k:=Vector2i(x,z)
			var l:=P.lot(k)
			if l.is_empty(): continue
			var p:=Parts.new()
			var shell: Array=[]
			B.mass(p,shell,k,true)
			for vi in l.vols.size():
				for si in 4:B.face(p,k,vi+1,si,true)
			for ob in shell:
				var size: Vector3=ob[0]
				var bounds: AABB=(ob[1] as Transform3D)*AABB(-size*0.5,size)
				if bounds.end.y>y-0.5 and bounds.position.y<y+2.5:solids.append(ob)
			for spec in p.solid_specs():
				var xf: Transform3D=spec[0]
				var box:=xf*unit
				if box.end.y<y-0.5 or box.position.y>y+2.5: continue
				solids.append([xf.basis.get_scale(),Transform3D(xf.basis.orthonormalized(),xf.origin),spec[1]==1])
			for s:Vector2i in [P.PX,P.PZ]:
				var b:=P.bridge(k,s,0)
				if b.is_empty():continue
				if maxi(absi(b.b.x),absi(b.b.y))<=2: links.append(b)
	physics_body=B.solids_body(solids,Vector3.ZERO)
	root.add_child(physics_body)
	await physics_frame
	await physics_frame
	var space:=root.world_3d.direct_space_state
	var capsule:=CapsuleShape3D.new()
	capsule.height=1.89
	capsule.radius=0.39
	var shape:=PhysicsShapeQueryParameters3D.new()
	shape.shape=capsule
	for b in links:
		var start:=float(b.from)-2.0
		var end:=float(b.to)+2.0
		var steps:=ceili(end-start)
		for lane: float in [-1.6,0.0,1.6]:
			for i in range(steps+1):
				var u:=float(b.lateral)+lane
				var dist:=lerpf(start,end,float(i)/steps)
				var pos:=Vector3(dist,y,u) if b.axis==0 else Vector3(u,y,dist)
				shape.transform=Transform3D(Basis.IDENTITY,pos+Vector3.UP)
				var ray:=space.intersect_ray(PhysicsRayQueryParameters3D.create(pos+Vector3.UP*0.30,pos-Vector3.UP*0.30))
				check(not ray.is_empty() and absf(ray.position.y-y)<0.04,"floor "+str(b.a)+" "+str(pos))
				check(space.intersect_shape(shape,1).is_empty(),"span blocked "+str(b.a)+" "+str(pos))
				counts.span_samples+=1
		counts.spans+=1
	physics_body.free()
