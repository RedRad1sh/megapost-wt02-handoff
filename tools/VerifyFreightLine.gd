extends SceneTree
## Add -- jumps or -- stream jumps for in-motion jumps and render sampling.
## godot --headless --fixed-fps 60 --path . -s tools/VerifyFreightLine.gd -- res://freight.tmp res://stations.tmp
const Job:=preload("res://world/city/ChunkJob.gd")
const Train:=Job.Train
const B:=Job.B
const P:=Job.P
const Line:=B.Line
const Cycle:=Train.Cycle
const Plan:=Line.Plan
class TestHost extends Node3D:
	var stream_ready:=false
	var player:CharacterBody3D
	var district:=Cycle.new()
	func _physics_process(delta:float) -> void:
		if stream_ready: district.seconds+=delta

var host:Node3D
var stream:=false
var jumps:=false
var errors:=0
var q:Dictionary
var vehicle:Train
var terminal:Dictionary

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,msg:String) -> bool:
	if not ok:
		if errors<7: push_error(msg)
		errors+=1
	return ok

func _run() -> void:
	stream=OS.get_cmdline_user_args().has("stream")
	jumps=OS.get_cmdline_user_args().has("jumps")
	if stream:
		host=load("res://world/WorldStreamer.gd").new()
	else:
		host=TestHost.new()
		host.add_to_group("world_streamer")
		root.add_child(host)
	q=Plan.route(Vector2i.ZERO)
	if not Job.C.DISTRICT_EVENTS:
		check(q.is_empty(),"Disabled line")
	elif check(not q.is_empty(),"No central express"):
		if not stream and not jumps: survey()
		await cross()
	if stream and is_instance_valid(host.player): host.player.free()
	host.free()
	# The mixer releases the last looping voice on wall time. Fixed FPS can
	# run dozens of simulated ticks before the audio thread mixes once.
	var drain_until:=Time.get_ticks_msec()+200
	while Time.get_ticks_msec()<drain_until:
		OS.delay_msec(4)
		await process_frame
	print("Freight errors=",errors)
	quit(int(errors>0))

func owner(stop:Dictionary) -> Node3D:
	var k:Vector2i=stop.a
	var key:=Vector3i(floori(float(k.x)/Job.C.CHUNK_LOTS),floori(float(stop.t)/Job.C.BAND_TIERS),floori(float(k.y)/Job.C.CHUNK_LOTS))
	var job:=Job.new(Job.Kind.WALK,key)
	while not job.step(Time.get_ticks_usec()+10000): pass
	var chunk:=job.finish()
	host.add_child(chunk)
	return chunk

func cross() -> void:
	var period:=Train.period(q)
	var chunk:Node3D
	terminal=q.terminals[0]
	host.player=load("res://player/PlayerCourier.tscn").instantiate()
	if stream:
		host._draw_distance=0
		root.add_child(host)
		root.add_child(host.player)
		for i in 3200:
			await physics_frame
			if host.stream_ready: break
		if not check(host.stream_ready and host.freight_trains.has(Vector2i.ZERO),"No train on startup"): return
		vehicle=host.freight_trains[Vector2i.ZERO]
		host.player.position=terminal.entry-terminal.x*3.5+Vector3.UP*0.1
		for i in 12: await physics_frame
		if not await _approach(terminal.x): return
		for i in 1100:
			if vehicle.signals[0].visible: break
			await physics_frame
	else:
		host.district.seconds=period-Train.phase(q,0)
		chunk=owner(terminal)
		vehicle=Train.attach(host,q)
		host.player.position=terminal.origin-terminal.z*2.35+Vector3.UP*0.08
		host.add_child(host.player)
		host.stream_ready=true
	for i in 15: await physics_frame
	print("Board at ",host.player.position," toward ",terminal.z," cycle=",period)
	for idx in 2:
		if not check(vehicle.signals[idx].visible,"Dark loading posts"): break
		if not await _jump(1): break
		var sound:=false
		var bell:=false
		var slip:=0.0
		var grounded:=true
		var handover:=false
		var start:=vehicle.deck.to_local(host.player.position)
		var travelled:=0.0
		var prev:=vehicle.deck.global_position
		print("Rider local ",start)
		var departure:=false
		var in_air:=false
		var landings:=0
		var elapsed:=0.0
		var drift:=0.0
		var shake:=0.0
		var before:Vector3=host.player.global_position
		var arc:=Train._timing(q.turn-40).z+Train.BEND*0.5/Train.CORNER_SPEED
		var duration:=period*0.5-Train.DWELL
		var takeoffs:=[3.0,10.0,arc if idx==0 else duration-arc,duration-3.0]
		for tick in ceili(60*period*0.5):
			# Compare the passenger and the committed body AFTER the motor tick.
			# At physics_frame the floor is already one tick ahead.
			await process_frame
			if stream and not check(is_instance_valid(vehicle),"Train despawned"): return
			if not stream and tick==1100:
				chunk.free()
				chunk=owner(q.terminals[1-idx])
			if not jumps: grounded=grounded and host.player.is_on_floor()
			if stream and tick%45==0:
				var prev_stop:Dictionary=q.terminals[idx]
				handover=handover or not host.walk.wanted.has(host._walk_key(prev_stop.a,prev_stop.t))
			var pos:=vehicle.deck.to_local(host.player.position)
			if jumps:
				Input.action_release("jump")
				if not vehicle.deck.global_position.is_equal_approx(prev): departure=true
				if departure: elapsed+=1.0/60
				if not takeoffs.is_empty() and elapsed>=takeoffs[0]:
					takeoffs.pop_front()
					Input.action_press("jump")
				if not host.player.is_on_floor():
					in_air=true
				elif in_air:
					in_air=false
					landings+=1
					check(host.player.velocity.length()<0.2,"Velocity inherited on landing")
				if host.player.is_on_floor(): drift=maxf(drift,pos.distance_to(start))
				# The POV interpolates the last two physics samples. Test the same
				# fractions against the actual drawn floor, including during turns.
				var view:=vehicle._skins[vehicle.coaches.size()>>1]
				for fraction:float in [0.05,0.54,0.96]:
					vehicle._present(fraction)
					var rider:=view.to_local(before.lerp(host.player.global_position,fraction))
					if host.player.is_on_floor() and pos.y<0.47:
						shake=maxf(shake,Vector2(rider.x-pos.x,rider.z-pos.z).length())
				before=host.player.global_position
			slip=maxf(slip,pos.distance_to(start))
			travelled+=vehicle.deck.global_position.distance_to(prev)
			prev=vehicle.deck.global_position
			sound=sound or vehicle.motors[0].playing
			bell=bell or vehicle.bell.playing
			if tick%600==0: print(tick," ",host.player.position," rel=",pos," floor=",host.player.is_on_floor())
			if pos.y< -1 or slip>4.0 or vehicle.signals[1-idx].visible: break
		terminal=q.terminals[1-idx]
		print("Ride ",idx," exit=",_local()," peak drift=",slip," bell=",bell," drive=",sound," path=",travelled)
		check(sound and bell,"Silent departure")
		check(grounded and travelled>1050,"Interrupted ride")
		if stream: check(handover,"First WALK chunk still required")
		check(vehicle.cabin.text.contains("СТОЯНКА"),"Stale stop display")
		if jumps:
			Input.action_release("jump")
			print("Cabin jumps=",landings," grounded drift=",drift," between-tick shift=",shake)
			check(landings==4 and not in_air and drift<0.14 and shake<0.025,"Cabin movement")
		if not check(slip<(1.7 if jumps else 0.18) and absf(_local().x)<0.18,"Lost rider "+str(_local())+" slip="+str(slip)): break
		for i in 12: await physics_frame
		if not await _jump(-1): break
		if not stream and idx==0:
			if not await _approach(terminal.x): break
			if not await _approach(-terminal.x): break
			for tick in ceili(period*60):
				if vehicle.signals[1].visible: break
				await physics_frame
	if stream:
		print("WALK ",host.walk.stats)
		if not errors: await _approach(-terminal.x)
		return
	host.stream_ready=false
	host.player.free()
	chunk.free()
	vehicle.free()
	host.district.seconds+=28.0
	vehicle=Train.attach(host,q)
	for i in 3: await physics_frame
	var frame:=Train.schedule(q,Train.phase(q,host.district.seconds))
	var xf:=Plan.frame(q,frame.x)
	var pos:=Plan.point(q,frame.x)+(Vector3.UP-xf.basis.y)*Line.RAIL
	check(absf(frame.y)>0 and pos.distance_to(vehicle.deck.global_position)<0.02,"Reload reset")
	if jumps: await _jump_clear()
	vehicle.free()
	await physics_frame

func _jump_clear() -> void:
	# Spawn on the reloaded coach at cruising speed, then clear its open side.
	var actor:CharacterBody3D=load("res://player/PlayerCourier.tscn").instantiate()
	host.player=actor
	actor.position=vehicle.deck.to_global(Vector3(0,Line.TOP+0.02,-0.8))
	host.add_child(actor)
	host.stream_ready=true
	for i in 6: await physics_frame
	if not check(actor.is_on_floor(),"No moving start"):
		actor.free()
		return
	var out:Vector3=-vehicle.deck.global_basis.z
	var yaw:=atan2(-out.x,-out.z)
	actor.rotation.y=yaw
	actor.parkour.set_yaw(yaw)
	var speed:=actor.get_platform_velocity().slide(Vector3.UP)
	Input.action_press("move_forward")
	for i in 65:
		if i==14: Input.action_press("jump")
		if i==16: Input.action_release("jump")
		await physics_frame
		if vehicle.deck.to_local(actor.global_position).z< -3.8: break
	Input.action_release("move_forward")
	Input.action_release("jump")
	var carried:=actor.velocity.dot(speed.normalized())
	print("Exit jumped clear, inherited=",carried," deck=",speed.length())
	check(not actor.is_on_floor() and speed.length()>30 and absf(carried-speed.length())<1.0,"Lost exit momentum")
	actor.free()

func _local() -> Vector3:
	var d:Vector3=host.player.global_position-terminal.origin
	return Vector3(d.dot(terminal.x),d.y,d.dot(terminal.z))

func _jump(dir:int) -> bool:
	var actor:CharacterBody3D=host.player
	var heading:Vector3=terminal.z*dir
	var yaw:=atan2(-heading.x,-heading.z)
	actor.rotation.y=yaw
	actor.parkour.set_yaw(yaw)
	var jumped:=false
	var landed:=false
	var goal:=Line.AXLE if dir==1 else -1.5
	for i in 270:
		var pos:=_local()
		if pos.y< -0.8: break
		var distance:float=(goal-pos.z)*dir
		if distance<0.55:
			Input.action_release("move_forward")
		else:
			Input.action_press("move_forward",minf(1.0,distance/1.65))
		var takeoff:=Line.EDGE-0.92 if dir==1 else Line.EDGE+Line.GAP+0.64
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
	var expected:=Line.TOP if dir==1 else 0.0
	return check(landed and absf(_local().y-expected)<0.09 and absf(_local().z-goal)<2.08,"Jump failed dir="+str(dir)+" at "+str(_local()))


func _approach(dir:Vector3) -> bool:
	var actor:CharacterBody3D=host.player
	var yaw:=atan2(-dir.x,-dir.z)
	actor.rotation.y=yaw
	actor.parkour.set_yaw(yaw)
	var along:=1 if terminal.back else -1
	var goal:=0.0 if dir==terminal.x*(-along) else (Plan.BERTH+3.0)*along
	for tick in 1250:
		var dist:=absf(goal-_local().x)
		# Walk to the centre using the courier's actual stopping distance.
		var v:float=actor.parkour.hspeed()
		var stop:float=0.5*v*v/actor.parkour.tuning.braking_deceleration
		if dist<=stop+0.02: break
		Input.action_press("move_forward")
		await physics_frame
	Input.action_release("move_forward")
	for i in 20: await physics_frame
	print("Approach ",_local()," world ",actor.position)
	return check(actor.is_on_floor() and absf(_local().x-goal)<0.18,"Blocked access")


func survey() -> void:
	var args:=OS.get_cmdline_user_args()
	var out:FileAccess
	var city:FileAccess
	if args.size()>=2 and not stream:
		out=FileAccess.open(args[0],FileAccess.WRITE)
		city=FileAccess.open(args[1],FileAccess.WRITE)
		if not check(out!=null and city!=null,"Cannot write geometry"): return
	var count:=0
	var downhill:=0
	for x in range(-2,3):
		for z in range(-2,3):
			var cell:=Vector2i(x,z)
			var route:=Plan.route(cell)
			if route.is_empty(): continue
			count+=1
			var a:Dictionary=route.terminals[0]
			var b:Dictionary=route.terminals[1]
			if b.t<0: downhill+=1
			check(absf(b.stop.y-a.stop.y)>=3*Job.C.TIER_STEP,"No tier change")
			check(a.x.dot(b.x)==0 and a.a!=b.a and Cycle.zone(a.stop)!=Cycle.zone(b.stop),"Local shuttle")
			check(a.stop.distance_to(b.stop)>950 and route.length>1050,"Short line")
			check(Plan.point(route,0).distance_to(a.stop)<0.01 and Plan.point(route,route.length).distance_to(b.stop)<0.01,"Unaligned terminal")
			for stop:Dictionary in route.terminals:
				var link:=P.bridge(stop.a,P.PX if stop.axis==0 else P.PZ,stop.t)
				var flank:=B.Viaduct.plan(link)
				if flank.is_empty(): flank=B.Dispatch.plan(link,flank,{})
				check(Line.plan(link,flank,{})==stop,"Missing approach")
				check(Plan.sector(stop.a)==cell and Plan.route(cell,stop).is_empty(),"Scenario dock conflict")
				var m:=Job.Parts.new()
				var specs:=[]
				Line.new(m,specs,stop,true).build()
				check(m.collide and m.solid_specs().is_empty(),"Leaked detail collisions")
				if out: _write(m,out,str(stop.a))
			var mounts:=Job.Parts.new()
			Line._brackets(mounts,route)
			if out: _write(mounts,out,"ties"+str(cell),AABB(),[],route.origin)
			var prev:=Train.schedule(route,0)
			var period:=Train.period(route)
			for tick in ceili(period*60):
				var state:=Train.schedule(route,fposmod((tick+1)/60.0,period))
				check(absf(state.x-prev.x)<0.65 and absf(state.y-prev.y)<0.10,"Discontinuous schedule")
				prev=state
			_clearance(route,city)
			print("Sector ",cell," from ",a.a," to ",b.a," t",b.t," length=",snappedf(route.length,0.1))
	if out: out.close()
	if city: city.close()
	print("25 sectors lines=",count," rising=",count-downhill," descending=",downhill)
	check(count>1 and downhill>0 and downhill<count,"Missing bidirectional grades")

func _write(m:Job.Parts,f:FileAccess,id:String,clip:=AABB(),corridor:=[],origin:=Vector3.ZERO) -> void:
	for e in m.boxes:
		var xf:=Job.Parts.draw_transform(e)
		var size:=xf.basis.get_scale()
		if not xf.basis.is_equal_approx(Basis.from_scale(size)):
			if origin==Vector3.ZERO: continue
			# Rail mounts also use signed and quarter-turn bases.
			var ext:=xf.basis.x.abs()+xf.basis.y.abs()+xf.basis.z.abs()
			if absf(ext.x*ext.y*ext.z-size.x*size.y*size.z)>0.0005: continue
			size=ext
		var c:=xf.origin+origin
		if clip.has_volume():
			var box:=AABB(c-size*0.5,size)
			if not clip.intersects(box): continue
			# The merged box of the 90-degree turn also contains an unrelated
			# tower. Keep the 23 m neighbourhood along the actual track.
			if not corridor.any(func(sample:AABB): return sample.grow(23).intersects(box)): continue
		f.store_csv_line(PackedStringArray([id,e[1].to_html(),c.x,c.y,c.z,size.x,size.y,size.z]))

# Sample the swept envelope in world coordinates, including the 39 m
# overrun at both stations. Only the designed rail seats above the shoes
# are allowed to enter the top of the clearance box.
func _clearance(route:Dictionary,city:FileAccess) -> void:
	var lots:={}
	for i in range(-39,ceili(route.length+43),4):
		var p:=Plan.point(route,i)
		var c:=Vector2(p.x,p.z)/Job.C.LOT
		var high:=10.65 if i<40 or i>route.length-40 else 12.6
		var box:=AABB(p-Vector3(4.1,2.4,4.1),Vector3(8.2,high+2.4,8.2))
		for k in [c.floor(),c.ceil(),Vector2(floor(c.x),ceil(c.y)),Vector2(ceil(c.x),floor(c.y))]:
			if (c-k).abs().x>0.72 or (c-k).abs().y>0.72: continue
			var key:=Vector2i(k)
			if not lots.has(key): lots[key]=[]
			lots[key].append(box)
	for k:Vector2i in lots:
		var m:=Job.Parts.new()
		var solids:=[]
		B.mass(m,solids,k,true)
		var parent:=Node3D.new()
		for t in P.deck_tiers(k): B.walk(m,solids,parent,k,t)
		parent.free()
		for vi in P.lot(k).get("vols",[]).size():
			for side in 4: B.face(m,k,vi+1,side,true)
		var bounds:AABB=lots[k][0]
		for b:AABB in lots[k]: bounds=bounds.merge(b)
		if city: _write(m,city,str(k),bounds.grow(23),lots[k])
		var unit:=AABB(-Vector3.ONE*0.5,Vector3.ONE)
		for group in [m.boxes,m.tubes,m.drums,solids]:
			for e in group:
				var box:AABB=Job.Parts.draw_transform(e)*unit if e[0] is Transform3D else e[1]*AABB(-e[0]*0.5,e[0])
				if not bounds.intersects(box): continue
				for sample:AABB in lots[k]:
					if sample.intersects(box):
						check(false,"Obstruction "+str(k)+" "+str(box)+" by "+str(sample))
						break
