extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tools/VerifyExchange.gd -- res://exchange.tmp
const Job:=preload("res://world/city/ChunkJob.gd")
const Drive:=Job.ExchangeDrive
const Site:=Drive.Site
const P:=Job.P
class Host extends Node3D:
	var district:=Drive.Cycle.new()
	var stream_ready:=false
	var player:CharacterBody3D
	func _physics_process(delta:float) -> void:
		if stream_ready: district.seconds+=delta

var host:=Host.new()
var link:Drive
var errors:=0
var jumps:=0
var q:Dictionary

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,label:String) -> bool:
	if not ok:
		errors+=1
		if errors<10: push_error(label)
	return ok

func survey() -> void:
	var file:FileAccess
	var args:=OS.get_cmdline_user_args()
	if args.size(): file=FileAccess.open(args[0],FileAccess.WRITE)
	var count:=0
	for x in range(-4,5):
		for z in range(-4,5):
			var k:=Vector2i(x,z)
			for t in P.deck_tiers(k):
				for s:Vector2i in [P.PX,P.PZ]:
					var r:=Site.plan(k,s,t)
					if r.is_empty(): continue
					count+=1
					check(Site.plan(k,s,t)==r and P.bridge(k,s,t).is_empty(),"Unstable plan or bridge")
					check(Basis(r.x,Vector3.UP,r.z).determinant()>0.999,"Left handed")
					var v:=Job.B.Bypass.plan(k,s,t)
					for key:Vector2i in [k,k+s]:
						var gaps:=P.gallery_gaps(key,t)
						Job.B.Bypass.walk(key,t,[],gaps)
						Site.walk(key,t,gaps)
						var side:=s if key==k else -s
						check(gaps[side].count(r.gate)==1 and gaps[side].has(v.gate),"Lost a landing")
					var m:=Job.Parts.new()
					var shapes:=[]
					Site.new(m,shapes,r,true).build()
					check(m.collide and m.solid_specs().is_empty(),"Leaked collision")
					var inv:=Transform3D(Basis(r.x,Vector3.UP,r.z),r.origin).affine_inverse()
					for entry in m.boxes:
						var xf:=Job.Parts.draw_transform(entry)
						var size:=xf.basis.get_scale()
						if not xf.basis.is_equal_approx(Basis.from_scale(size)): continue
						var c:=xf.origin
						var box:=inv*AABB(c-size/2,size)
						for lane in 2:
							var y:=lane*Site.RISE
							var w:=2.30 if lane else 3.05
							var mid:=Site.UPPER if lane else Site.LOWER
							var pocket:=AABB(Vector3(-2*r.reach-2.56,y-2.71,mid-w),Vector3(4*r.reach+5.12,2.08,2*w))
							check(not pocket.intersects(box),"Obstructed return stroke "+str(box))
						if file: file.store_csv_line(PackedStringArray([count,entry[1].to_html(),c.x,c.y,c.z,size.x,size.y,size.z]))
	print("Exchange sites in 9x9=",count)
	check((count>0)==Job.C.DISTRICT_EVENTS,"Coverage")

func load_pair() -> void:
	for k:Vector2i in [q.a,q.a+q.s]:
		var key:=Vector3i(floori(float(k.x)/Job.C.CHUNK_LOTS),0,floori(float(k.y)/Job.C.CHUNK_LOTS))
		var job:=Job.new(Job.Kind.WALK,key)
		while not job.step(Time.get_ticks_usec()+10000): pass
		var chunk:=job.finish()
		host.add_child(chunk)
		for n in chunk.get_children():
			if n is Drive and n.q.origin==q.origin:
				check(link==null,"Two owners")
				link=n

func at() -> Vector3:
	return link.to_local(host.player.global_position)

func reset(p:Vector3,t:float) -> void:
	host.stream_ready=false
	if is_instance_valid(host.player): host.player.free()
	host.district.seconds=180.0-link.phase(0)+t
	host.player=load("res://player/PlayerCourier.tscn").instantiate()
	host.player.position=link.to_global(p+Vector3.UP*0.08)
	host.add_child(host.player)
	var owner:=link.get_parent()
	owner.remove_child(link)
	owner.add_child(link)
	host.stream_ready=true
	for i in 18: await physics_frame

func go(x:float,z:float,y:float=0,jump_at:=INF) -> bool:
	var actor:=host.player
	var first:=at()
	var s:=signf(x-first.x)
	var jumped:=false
	for i in 1950:
		var p:=at()
		var delta:=Vector3(x-p.x,0,z-p.z)
		if delta.length()<0.27 or p.y< -1.3: break
		var heading:=link.global_basis*delta
		var yaw:=atan2(-heading.x,-heading.z)
		actor.rotation.y=yaw
		actor.parkour.set_yaw(yaw)
		# A keyboard approach must not stall inside the stick dead zone.
		Input.action_press("move_forward")
		if delta.length()>3.0: Input.action_press("sprint")
		else: Input.action_release("sprint")
		if jump_at!=INF and not jumped and s*(p.x-jump_at)>=0:
			jumped=true
			jumps+=1
			Input.action_press("jump")
		else: Input.action_release("jump")
		await physics_frame
	for action in ["jump","sprint","move_forward"]: Input.action_release(action)
	for i in 16: await physics_frame
	return check(at().distance_to(Vector3(x,y,z))<0.95 and actor.is_on_floor(),"From %s to %s stopped %s, clock %.2f"%[first,Vector3(x,y,z),at(),link.cursor])

func cross(s:float,upper:bool) -> void:
	var h:float=q.half+1.5
	var l:=Site.LOWER
	var u:=Site.UPPER
	var y:=Site.RISE
	var r:float=q.reach
	var fork:=2*r+15.3
	await reset(Vector3(-s*h,0,l),Drive.LEG if upper else 0.0)
	print("Start ",host.player.position," upper=",upper)
	if not check(link.lights[int(upper)].visible,"Dark route"): return
	if upper:
		if not await go(-s*fork,l): return
		if not await go(-s*fork,u): return
		if not await go(-s*(r+9),u,y): return
		if not await go(0,u,y,-s*(r+0.91)): return
		if not await go(s*(r+9),u,y,s*(r-Site.GAP-0.91)): return
		if not await go(s*fork,u): return
		if not await go(s*fork,l): return
	if not await go(s*h,l): return
	print("Arrival ",host.player.position," jumps=",jumps," phase=",link.cursor)

func floor_at(lane:int) -> bool:
	var p:=Vector3(2,lane*Site.RISE,Site.UPPER if lane else Site.LOWER)
	var ray:=PhysicsRayQueryParameters3D.create(link.to_global(p+Vector3.UP),link.to_global(p-Vector3.UP*0.4))
	return not root.world_3d.direct_space_state.intersect_ray(ray).is_empty()

func late_jump() -> void:
	var z:=Site.LOWER
	# The deck is already down inside the mouth and its tip is receding.
	await reset(Vector3(-q.reach-3.8,0,z),Drive.START+1.28)
	if not await go(-q.reach+7.8,z,-Drive.DROP,-q.reach-0.85): return
	var stopped:=link.cursor
	check(link.held and stopped>Drive.START and not link.lights[0].visible,"No emergency brake")
	for i in 90: await physics_frame
	check(link.cursor==stopped and host.player.is_on_floor(),"Carried under sleeve")
	if not await go(-q.reach-8.2,z,0,-q.reach+1.35): return
	for i in 550: await physics_frame
	check(not link.held and floor_at(1) and not floor_at(0),"No restart after braking")
	print("Late jump braked at ",stopped," returned ",at())

func long_hold() -> void:
	# Simulate a hold of half a cycle. Both pairs should regain district
	# time without jumping from one configuration to the other.
	var rig:=Drive.new()
	rig.q=q
	rig.assemble()
	var zero:=180.0-rig.phase(0)
	rig._last=zero
	var previous:=Vector2.ZERO
	for tick in range(1,144*20):
		var t:=tick/20.0
		rig.advance(zero+t,Vector3(2,0,Site.LOWER) if t<76 else Vector3.INF)
		var state:=Drive.stroke(rig.cursor,0)
		if t<76: check(state==Vector2.ZERO,"Closed during long hold")
		check(previous.distance_to(state)<0.061,"Discontinuous stroke")
		previous=state
	check(not rig._offset and absf(rig.cursor-53.95)<0.01,"District clock drift")
	print("Resynchronised after long hold at ",rig.cursor)
	rig.free()

func protect(lane:int) -> void:
	var z:=Site.UPPER if lane else Site.LOWER
	var h:=lane*Site.RISE
	await reset(Vector3(-q.reach-5,h,z),lane*Drive.LEG+27)
	if not await go(-2,z,h,-q.reach-0.91 if lane else INF): return
	for i in 830: await physics_frame
	check(link.held and floor_at(lane) and not floor_at(1-lane),"Lost floor on timeout")
	var owner:=link.get_parent()
	owner.remove_child(link)
	owner.add_child(link)
	for i in 10: await physics_frame
	check(link.held and host.player.is_on_floor() and absf(at().y-h)<0.1,"Lost floor on reload")
	if not await go(q.reach+6,z,h,q.reach-Site.GAP-0.88 if lane else INF): return
	var warning:=false
	var motor:=false
	for i in 920:
		warning=warning or link.callout.playing
		motor=motor or link.drive.playing
		await physics_frame
	check(warning and motor and not link.held,"Missing release warning/drive")
	check(not floor_at(lane) and floor_at(1-lane),"Failed to change levels")
	print("Interlock lane=",lane," empty lower=",not floor_at(0)," empty upper=",not floor_at(1)," warning=",warning," drive=",motor)

func _run() -> void:
	survey()
	host.add_to_group("world_streamer")
	root.add_child(host)
	if Job.C.DISTRICT_EVENTS:
		q=Site.plan(Vector2i(1,-1),P.PZ,0)
		if check(not q.is_empty(),"Missing reference"): load_pair()
		if check(link!=null,"No exchange"):
			long_hold()
			await late_jump()
			jumps=0
			for high in [false,true]:
				for s:float in [1,-1]: await cross(s,high)
			check(jumps==4,"Expected two jumps each way")
			await protect(0)
			await protect(1)
	host.free()
	for i in 40: await physics_frame
	print("Exchange errors=",errors)
	quit(int(errors>0))
