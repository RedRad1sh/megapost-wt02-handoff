extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tools/VerifyVentLinks.gd -- res://fan.tmp
const Job:=preload("res://world/city/ChunkJob.gd")
const P:=Job.P
const Vent:=Job.B.Vent
const Rotor:=Job.Rotor
const Cycle:=Rotor.Cycle
class Host extends Node3D:
	var district:=Cycle.new()
	var stream_ready:=false
	var player:CharacterBody3D
	func _physics_process(delta:float) -> void:
		if stream_ready: district.seconds+=delta

var errors:=0
var host:=Host.new()
var fan:Rotor
var wall:=false
var jumped:=0

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,msg:String) -> bool:
	if not ok:
		errors+=1
		if errors<7: push_error(msg)
	return ok

func survey() -> void:
	var file:FileAccess
	var args:=OS.get_cmdline_user_args()
	if args.size(): file=FileAccess.open(args[0],FileAccess.WRITE)
	var count:=0
	for x in range(-2,3):
		for z in range(-2,3):
			var k:=Vector2i(x,z)
			for t in P.deck_tiers(k):
				for s:Vector2i in [P.PX,P.PZ]:
					var q:=Vent.plan(k,s,t)
					if q.is_empty(): continue
					count+=1
					check(q==Vent.plan(k,s,t) and P.bridge(k,s,t).is_empty(),"Changed or double link")
					for at:Vector2i in [k,k+s]:
						var gaps:=P.gallery_gaps(at,t)
						Vent.walk(at,t,gaps)
						check(gaps[s if at==k else -s].count(q.gate)==1,"Missing landing")
					var m:=Job.Parts.new()
					Vent.new(m,[],q,true).build()
					if not file: continue
					for entry in m.boxes:
						var xf:=Job.Parts.draw_transform(entry)
						var size:=xf.basis.get_scale()
						if not xf.basis.is_equal_approx(Basis.from_scale(size)): continue
						var c:=xf.origin
						file.store_csv_line(PackedStringArray([count,entry[1].to_html(),c.x,c.y,c.z,size.x,size.y,size.z]))
	print("Vent links 5x5=",count)
	check((count>0)==Job.C.DISTRICT_EVENTS,"Unexpected link density")

func at() -> Vector3:
	return fan.to_local(host.player.global_position)

func spawn(x:float,z:float,clock:float) -> void:
	host.stream_ready=false
	if host.player: host.player.free()
	host.district.seconds=clock
	host.player=load("res://player/PlayerCourier.tscn").instantiate()
	host.player.position=fan.to_global(Vector3(x,0.06,z))
	host.add_child(host.player)
	host.stream_ready=true
	for i in 25: await physics_frame

func run_to(x:float,leap:=INF) -> void:
	var actor:=host.player
	var dir:=fan.global_basis.x*signf(x-at().x)
	var yaw:=atan2(-dir.x,-dir.z)
	var release:=-1
	for i in 1700:
		var p:=at()
		if absf(x-p.x)<0.38 or p.y< -1: break
		actor.rotation.y=yaw
		actor.parkour.set_yaw(yaw)
		Input.action_press("move_forward",minf(1.0,absf(x-p.x)/1.6))
		if absf(x-p.x)>3: Input.action_press("sprint")
		else: Input.action_release("sprint")
		if release<0 and leap!=INF and (p.x>=leap if x>p.x else p.x<=leap):
			Input.action_press("jump")
			release=i+5
			jumped+=1
		if i==release: Input.action_release("jump")
		await physics_frame
		wall=wall or actor.parkour.state==ParkourMotor.S.WALLRUN
	for action in ["move_forward","sprint","jump"]: Input.action_release(action)
	for i in 20: await physics_frame
	check(absf(at().x-x)<1.25 and actor.is_on_floor() and absf(at().y)<0.15,"Stopped at "+str(at())+" target "+str(x))

func crossing(q:Dictionary) -> void:
	var gap:float=q.half*0.57
	await spawn(-q.half-1.7,0,49)
	await run_to(-6,-gap-Vent.JUMP-0.88)
	await run_to(6)
	await run_to(q.half+1.7,gap-0.88)
	check(jumped==2,"Skipped a joint")
	print("Gallery to gallery ",at()," jumps=",jumped)
	await spawn(q.half+1.7,0,49)
	await run_to(6,gap+Vent.JUMP+0.88)
	await run_to(-6)
	await run_to(-q.half-1.7,-gap+0.88)
	check(jumped==4,"Skipped return joint")
	print("Return ",at()," total jumps=",jumped)
	await spawn(-15,-8.4,42)
	await run_to(14,-4.67)
	check(wall,"No wall run")
	print("Outside ",at()," wallrun=",wall)
	wall=false
	await spawn(15,-8.4,42)
	await run_to(-14,4.67)
	check(wall,"No return wall run")
	print("Outside return ",at()," wallrun=",wall)

func across_at_hub() -> bool:
	var query:=PhysicsRayQueryParameters3D.create(fan.to_global(Vector3(-1.5,1.65,0)),fan.to_global(Vector3(1.5,1.65,0)))
	return not root.world_3d.direct_space_state.intersect_ray(query).is_empty()

func interlock() -> void:
	await spawn(-8,0,52)
	Input.action_press("move_forward")
	for i in 160:
		var d:=fan.global_basis.x
		var yaw:=atan2(-d.x,-d.z)
		host.player.rotation.y=yaw
		host.player.parkour.set_yaw(yaw)
		await physics_frame
	Input.action_release("move_forward")
	check(across_at_hub(),"No physical rotor envelope")
	check(at().x< -Rotor.GATE and at().x> -4 and fan._open==0 and fan.motor.playing,"Closed gate "+str(at()))
	for i in 900:
		if fan._open>0.98: break
		await physics_frame
	check(fan._open>0.98 and not fan.motor.playing,"Gate did not open")
	check(not across_at_hub(),"No blade clearance")
	await run_to(0)
	for i in 800: await physics_frame
	var parent:=fan.get_parent()
	parent.remove_child(fan)
	parent.add_child(fan)
	for i in 3: await physics_frame
	check(fan._open==1 and absf(fan.wheel.rotation.x)<0.001,"Closed on courier")
	await run_to(8)
	for i in 360: await physics_frame
	check(fan._open==0 and fan.motor.playing,"No restart")
	print("Interlock exit ",at()," restart=",fan.motor.playing)

func _run() -> void:
	survey()
	host.add_to_group("world_streamer")
	root.add_child(host)
	var q:=Vent.plan(Vector2i(-1,0),P.PZ,0)
	if Job.C.DISTRICT_EVENTS and check(not q.is_empty(),"Missing tier zero intake"):
		var job:=Job.new(Job.Kind.WALK,Vector3i(-1,0,0))
		while not job.step(Time.get_ticks_usec()+10000): pass
		var chunk:=job.finish()
		host.add_child(chunk)
		for n in chunk.get_children():
			if n is Rotor and n.global_position.distance_to(q.origin)<0.1: fan=n
		if check(fan!=null,"Missing rotor"):
			await crossing(q)
			await interlock()
	host.free()
	# The mixer releases the last looping voice on wall time. Fixed FPS can
	# run dozens of simulated ticks before the audio thread mixes once.
	var drain_until:=Time.get_ticks_msec()+200
	while Time.get_ticks_msec()<drain_until:
		OS.delay_msec(4)
		await process_frame
	print("Vent errors=",errors)
	quit(int(errors>0))
