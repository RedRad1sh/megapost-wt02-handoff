extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tools/VerifyDistrictEvents.gd
const Cycle:=preload("res://world/events/DistrictCycle.gd")
const Shuttle:=preload("res://world/events/DispatchShuttle.gd")
const Job:=preload("res://world/city/ChunkJob.gd")
const B:=Job.B
const P:=Job.P
const Dock:=B.Dispatch
class TestHost extends Node3D:
	var stream_ready:=false
	var player:CharacterBody3D
	var district:=Cycle.new()
	func _physics_process(delta:float) -> void:
		if stream_ready: district.seconds+=delta

var errors:=0
var host:TestHost
var q:Dictionary
var vehicle:Shuttle

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,msg:String) -> bool:
	if not ok:
		if errors<10: push_error(msg)
		errors+=1
	return ok

func _run() -> void:
	host=TestHost.new()
	host.add_to_group("world_streamer")
	root.add_child(host)
	_clock()
	_plans()
	if Job.C.DISTRICT_EVENTS:
		await _cross(Vector2i(0,-1),P.PZ,0.0)
		await _cross(Vector2i(1,0),P.PX,80.0)
	host.free()
	print("District events errors=",errors)
	quit(int(errors>0))

func _clock() -> void:
	var cycle:=Cycle.new()
	var at:=Vector3(0,494,0)
	check(Cycle.phase(at,18.0)==0 and Cycle.phase(at-Vector3.RIGHT*Cycle.SPAN,18.0)==143,"Sector offset")
	cycle.seconds=17.99
	cycle.advance(host,at,0.02)
	check(host.get_child_count()==1,"Start horn")
	cycle.seconds=168.99
	cycle.advance(host,at,0.02)
	cycle.advance(host,at,3.55)
	check(host.get_child_count()==3,"Missing shaft signal or reply")
	cycle.seconds=1199.99
	cycle.advance(host,at,0.02)
	check(cycle.wake.z==Cycle.WAKE_DURATION,"Tower did not wake")
	cycle.advance(host,at,18)
	check(cycle.wake.z==0,"Tower still lit")
	cycle.release()
	for node in host.get_children(): node.free()
	var prev:=Shuttle.schedule(0)
	for frame in range(1,10801):
		var state:=Shuttle.schedule(fposmod(frame/60.0,Cycle.PERIOD))
		check(absf(state.x-prev.x)<0.0024 and absf(state.y-prev.y)<0.021 and absf(state.z-prev.z)<0.021,"Schedule jump at "+str(frame))
		prev=state

func _plans() -> void:
	var count:=0
	var ground:=0
	for x in range(-2,3):
		for z in range(-2,3):
			var k:=Vector2i(x,z)
			for t in P.deck_tiers(k):
				for side in [P.PX,P.PZ]:
					var b:=P.bridge(k,side,t)
					if b.is_empty(): continue
					var roof:=B.Viaduct.plan(b)
					var plan:=Dock.plan(b,roof,{})
					check(Dock.plan(b,roof,{"a":k,"t":t,"axis":b.axis}).is_empty(),"Story dock taken")
					if plan.is_empty(): continue
					check(roof.is_empty() and not b.long,"Reserved bridge")
					check(plan==Dock.plan(b,roof,{}),"Unstable route")
					var m:=Job.Parts.new()
					var shapes:=[]
					Dock.new(m,shapes,plan,true).build()
					check(m.collide and m.solid_specs().is_empty(),"Leaked detail collision")
					for a:float in plan.stops:
						for spec in shapes:
							var p:Vector3=spec[1].origin-plan.origin
							var half:Vector3=spec[0]*0.5
							var dx:=absf(p.dot(plan.x)-a)-half.dot(plan.x.abs())
							var dz:=p.dot(plan.z)+half.dot(plan.z.abs())
							if dx<2.58 and dz>=0 and p.y+half.y>0.001:
								check(p.y-half.y>=Dock.OPEN-0.001,"Blocked passage")
					count+=1
					if t==0: ground+=1
	print("Dispatch lines in 25 lots=",count," tier zero=",ground)
	check(ground>=1 if Job.C.DISTRICT_EVENTS else count==0,"Coverage")

func _cross(k:Vector2i,side:Vector2i,phase:float) -> void:
	var b:=P.bridge(k,side,0)
	q=Dock.plan(b,B.Viaduct.plan(b),{})
	if not check(not q.is_empty(),"No test line "+str(k)): return
	host.district.seconds=Cycle.PERIOD+phase-Cycle.phase(q.centre,0)
	var job:=Job.new(Job.Kind.WALK,Vector3i(floori(k.x/float(Job.C.CHUNK_LOTS)),0,floori(k.y/float(Job.C.CHUNK_LOTS))))
	while not job.step(Time.get_ticks_usec()+10000): pass
	var chunk:=job.finish()
	host.add_child(chunk)
	vehicle=null
	for node in chunk.get_children():
		if node is Shuttle and node.q.origin==q.origin: vehicle=node
	if not check(is_instance_valid(vehicle),"Missing vehicle"):
		chunk.free()
		return
	var idx:=1 if phase==80.0 else 0
	var stop:float=q.stops[idx]
	print("Line ",k," ",side," from ",q.origin+q.x*stop," towards ",q.z," travel=",q.length-24)
	host.player=load("res://player/PlayerCourier.tscn").instantiate()
	host.player.position=q.origin+q.x*stop-q.z*2.35+Vector3.UP*0.05
	host.add_child(host.player)
	host.stream_ready=true
	for i in 15: await physics_frame
	var ok:=await _jump(1)
	if ok:
		var wait:=0
		while wait<1400:
			var u:=_local()
			if absf(u.x-q.stops[1-idx])<0.03 and absf(vehicle.deck.position.dot(q.x)-q.stops[1-idx])<0.02: break
			if u.y< -0.5 or absf(u.x-vehicle.deck.position.dot(q.x))>4.9: break
			wait+=1
			await physics_frame
		ok=check(wait<1400 and absf(_local().x-q.stops[1-idx])<0.35,"Lost rider "+str(_local()))
		if ok:
			for i in 10: await physics_frame
			ok=await _jump(-1)
	for action in ["move_forward","sprint","jump"]: Input.action_release(action)
	print("Transit ",k," pass=",ok," local=",_local())
	host.stream_ready=false
	host.player.free()
	chunk.free()
	await physics_frame

func _local() -> Vector3:
	var d:Vector3=host.player.global_position-q.origin
	return Vector3(d.dot(q.x),d.y,d.dot(q.z))

func _jump(dir:int) -> bool:
	var actor:=host.player
	var heading:Vector3=q.z*dir
	var yaw:=atan2(-heading.x,-heading.z)
	actor.rotation.y=yaw
	actor.parkour.set_yaw(yaw)
	var jumped:=false
	var landed:=false
	var goal:=Dock.AXLE if dir==1 else -1.5
	for i in 270:
		var pos:=_local()
		if pos.y< -0.8: break
		var distance:float=(goal-pos.z)*dir
		if distance<0.55:
			Input.action_release("move_forward")
		else:
			Input.action_press("move_forward",minf(1.0,distance/1.65))
		var takeoff:=Dock.EDGE-0.92 if dir==1 else Dock.EDGE+Dock.JUMP+0.64
		if not jumped and (pos.z-takeoff)*dir>=0:
			jumped=true
			Input.action_press("jump")
		else: Input.action_release("jump")
		if jumped and distance<1.0 and actor.is_on_floor():
			landed=true
			break
		await physics_frame
	Input.action_release("move_forward")
	Input.action_release("jump")
	for i in 18: await physics_frame
	var expected:=Shuttle.TOP if dir==1 else 0.0
	return check(landed and absf(_local().y-expected)<0.09 and absf(_local().z-goal)<2.08,"Jump failed dir="+str(dir)+" at "+str(_local()))
