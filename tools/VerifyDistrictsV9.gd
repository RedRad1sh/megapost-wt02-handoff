extends SceneTree
## godot --headless --fixed-fps 60 --path . -s res://tools/VerifyDistrictsV9.gd
const B=preload("res://world/city/CityBuild.gd")
const Job=preload("res://world/city/ChunkJob.gd")
const P=B.P
const A=B.Facade.A
const V=B.Viaduct
const Parts=B.Parts
var errors:=0
var actor:CharacterBody3D
var pose:Transform3D
var wall_seen:=false
var meshes:=0

func _initialize():
	run.call_deferred()

func check(ok:bool,what:String) -> bool:
	if not ok:
		if errors<10: push_error(what)
		errors+=1
	return ok

func survey():
	var totals:={"lots":0,"connected":0,"through":0,"corner":0,"loops":0,"deck0":0,"bridges":0,"jump":0,"wall":0}
	var before:Dictionary={}
	for i in range(-8,9):
		for j in range(-8,9):
			var k:=Vector2i(i,j)
			if P.lot(k).is_empty() or P.deck_tiers(k).is_empty(): continue
			totals.lots+=1
			var m:=A.plan(k)
			before[k]=hash(m.courts)
			if not m.courts.is_empty():totals.connected+=1
			var used:={}
			for c:Dictionary in m.courts:
				check(not used.has(c.t) and c.ports.size()==2,"duplicate or blind court "+str(k))
				used[c.t]=true
				geometry(c,false)
				totals["corner" if c.corner else "through"]+=1
				totals.deck0+=int(c.t==0)
				totals.loops+=int(c.upper.get("loop",false))
				check(not k in B.C.PINNED_LOTS,"pinned lot")
				check(c.length>=41 and c.width>=23 and c.height>=16,"clearance")
				for hole:AABB in m.cuts:
					if c.cavity!=hole: check(not hole.intersects(c.cavity.grow(2.0)),"overlapping cuts")
			for t in P.deck_tiers(k):
				for s in [P.PX,P.PZ]:
					var b:=P.bridge(k,s,t)
					if b.is_empty(): continue
					totals.bridges+=1
					var v:=V.plan(b)
					if v.is_empty(): continue
					check(not b.long and not k in B.C.PINNED_LOTS and not b.b in B.C.PINNED_LOTS,"reserved span")
					check(v.joint-v.gap/2-v.entry-v.level*1.94>8.0 and v.exit-v.joint-v.gap/2-v.level*1.94>8.0,"short roof")
					geometry(v,true)
					totals["wall" if v.wall else "jump"]+=1
	A._cache.clear()
	var keys:=before.keys()
	keys.reverse()
	for k in keys:
		check(before[k]==hash(A.plan(k).courts),"stream order "+str(k))
	check(totals.connected*2>totals.lots and mini(totals.corner,totals.through)>20,"too few distinct courts")
	check(mini(totals.wall,totals.jump)>10,"missing crossing type")
	print("17x17 ",JSON.stringify(totals)," reverse order checked ",before.size()," meshes ",meshes)

func geometry(q:Dictionary,bridge:bool):
	for near in [false,true]:
		var m:=Parts.new()
		var shapes:=[]
		if bridge: V.new(m,shapes,q,near).build()
		else: B.Works.new(m,shapes,q,near).court()
		check(m.collide and shapes.is_empty()!=near,"collision ownership "+str(q.origin))
		for group in [m.boxes,m.tubes]:
			for item in group:
				var xf:Transform3D=item[0]
				if not xf.is_finite() or xf.basis.determinant()<=0:
					check(false,"degenerate geometry "+str(q.origin))
				meshes+=1

func streaming():
	# Real chunk coordinates include a negative origin. Switch away and rebuild
	# with the plan cache empty, then probe both decks and the open joint.
	var k:=Vector2i(-1,2)
	var key:=Vector3i(floori(float(k.x)/B.C.CHUNK_LOTS),0,floori(float(k.y)/B.C.CHUNK_LOTS))
	var c:Dictionary=A.plan(k).courts[0]
	var frame:=Transform3D(Basis(c.x,Vector3.UP,c.z),c.origin)
	var space:=root.world_3d.direct_space_state
	var steps:=0
	for kind in [Job.Kind.MASS_FAR,Job.Kind.MASS_NEAR,Job.Kind.MASS_FAR,Job.Kind.MASS_NEAR]:
		A._cache.clear()
		var job:=Job.new(kind,key)
		while not job.step(Time.get_ticks_usec()+2000):
			steps+=1
			if not check(steps<5000,"chunk stalled"):
				job.discard()
				return
		var chunk:=job.finish()
		root.add_child(chunk)
		await physics_frame
		await physics_frame
		check(A.plan(k).courts[0]==c,"different court after swap")
		for pos:Vector3 in [Vector3(c.start+1,c.level,3.8),Vector3(c.joint,0,3.8),Vector3(-1,c.upper.y,6)]:
			var at:=frame*pos
			var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*2.1,at-Vector3.UP*0.25)
			var hit:=space.intersect_ray(ray)
			if kind==Job.Kind.MASS_NEAR:
				check(not hit.is_empty() and absf(hit.position.y-at.y)<0.02,"chunk floor "+str(pos))
			else: check(hit.is_empty(),"stale far collision")
		if kind==Job.Kind.MASS_NEAR:
			var at:=frame*Vector3(c.joint,c.level,3.8)
			check(space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP,at-Vector3.UP*1.5)).is_empty(),"filled joint")
		chunk.free()
		await physics_frame
	print("ChunkJob ",key," FAR / NEAR / FAR / NEAR, yields=",steps)

func run():
	if not OS.get_cmdline_user_args().has("quick"): survey()
	await streaming()
	await test(Vector2i(-1,0))
	await test(Vector2i(-1,2))
	await test(Vector2i(0,1),P.PZ)
	await test(Vector2i(-2,-1),P.PX)
	print("V9 errors=",errors)
	quit(int(errors>0))

func local_pos() -> Vector3:
	return pose.affine_inverse()*actor.global_position

func drive(target:Vector2,leap:=INF) -> bool:
	var jumped:=false
	var release:=0
	for tick in 1600:
		var pos:=local_pos()
		var delta:=target-Vector2(pos.x,pos.z)
		if delta.length()<0.45: break
		if pos.y< -1.0 or tick==1599:
			return check(false,"stopped "+str(pos)+" -> "+str(target)+" state "+str(actor.parkour.state))
		var d:=pose.basis*Vector3(delta.x,0,delta.y)
		var yaw:=atan2(-d.x,-d.z)
		actor.rotation.y=yaw
		actor.parkour.set_yaw(yaw)
		Input.action_press("move_forward",minf(1.0,delta.length()/1.6))
		if delta.length()>3.0: Input.action_press("sprint")
		else: Input.action_release("sprint")
		if not jumped and pos.x>=leap:
			Input.action_press("jump")
			jumped=true
			release=tick+5
		elif tick>=release: Input.action_release("jump")
		await physics_frame
		wall_seen=wall_seen or actor.parkour.state==ParkourMotor.S.WALLRUN
	for action in ["move_forward","sprint","jump"]:Input.action_release(action)
	for i in 20:await physics_frame
	return check(actor.is_on_floor() and (leap==INF or jumped),"missed "+str(target)+" "+str(local_pos()))

func test(k:Vector2i,side:=Vector2i.ZERO):
	var bridge:=side!=Vector2i.ZERO
	var q:Dictionary=V.plan(P.bridge(k,side,0)) if bridge else A.plan(k).courts[0]
	if not check(not q.is_empty() and q.t==0,"missing site "+str(k)):return
	pose=Transform3D(Basis(q.x,Vector3.UP,q.z),q.origin)
	# Assemble real mass, faces, gallery, parapets and detail shapes, not a surrogate track.
	var parent:=Node3D.new()
	root.add_child(parent)
	var m:=Parts.new()
	var solids:=[]
	for key in ([k,k+side] if bridge else [k]):
		B.mass(m,solids,key,true)
		for vi in P.lot(key).vols.size():
			for face in 4:B.face(m,key,vi+1,face,true)
		B.walk(m,solids,parent,key,q.t)
	for e in m.solid_specs():
		var xf:Transform3D=e[0]
		var size:=xf.basis.get_scale()
		if absf(xf.origin.y-q.origin.y)>size.length()*0.5+19: continue
		solids.append([size,Transform3D(xf.basis.orthonormalized(),xf.origin),e[1]==1])
	parent.add_child(B.solids_body(solids,Vector3.ZERO))
	var lane:=3.8
	var from:=Vector3(-1,0.06,lane)
	var path:Array[Vector3]=[]
	if bridge:
		lane=q.width-0.58 if q.wall else q.width*0.5
		from=Vector3(q.entry,0.06,-3.0)
		path.append(Vector3(q.entry,0,q.width*0.5))
		if q.wall: path.append(Vector3(q.joint-11,0,lane))
		path.append(Vector3(q.exit,1,lane))
		path.append(Vector3(q.exit,0,-3.0))
	else:
		if q.corner:
			var u:Dictionary=q.upper
			check(u.get("loop",false) and u.x>q.b,"missing upper circuit")
			# From the second landing up through the court, across the facade and back.
			var street:float=u.z+1.12
			path.append_array([Vector3(u.x,1,lane),Vector3(u.x,2,street),
				Vector3(u.walk,2,street),Vector3(u.walk,2,3.8),Vector3(-1,2,3.8),
				Vector3(-0.88,2,street),Vector3(u.x,2,street),Vector3(u.x,0,lane)])
			path.append(Vector3(q.length-5,0,lane))
			path.append(Vector3(q.length-5,0,q.width+1))
		else:
			path.append(Vector3(q.length+1,1,lane))
	actor=load("res://player/PlayerCourier.tscn").instantiate()
	actor.position=pose*from
	parent.add_child(actor)
	for i in 30:await physics_frame
	wall_seen=false
	var passed:=true
	for step in path:
		if not await drive(Vector2(step.x,step.z),q.joint-q.gap*0.5-0.88 if step.y==1 else INF):
			passed=false
			break
		if step.y==2 and not check(absf(local_pos().y-q.upper.y)<0.12,"missed top floor "+str(local_pos())):
			passed=false
			break
	check(absf(local_pos().y)<0.15,"exit height "+str(local_pos()))
	if q.get("wall",false): check(wall_seen,"wall run not engaged")
	print("courier ",k," ",side," passed=",passed," wallrun=",wall_seen," end=",local_pos())
	for action in ["move_forward","sprint","jump"]:Input.action_release(action)
	parent.queue_free()
	await process_frame
	await physics_frame
