extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tools/VerifyFreightLine.gd -- res://freight.tmp res://stations.tmp
const Job:=preload("res://world/city/ChunkJob.gd")
const Train:=Job.Train
const B:=Job.B
const P:=Job.P
const Line:=B.Line
const Cycle:=Train.Cycle
class TestHost extends Node3D:
	var stream_ready:=false
	var player:CharacterBody3D
	var district:=Cycle.new()
	func _physics_process(delta:float) -> void:
		if stream_ready: district.seconds+=delta

var host:=TestHost.new()
var errors:=0
var q:Dictionary
var vehicle:Train

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,msg:String) -> bool:
	if not ok:
		if errors<7: push_error(msg)
		errors+=1
	return ok

func route(b:Dictionary) -> Dictionary:
	if b.is_empty(): return {}
	var flank:=B.Viaduct.plan(b)
	if flank.is_empty(): flank=B.Dispatch.plan(b,flank,{})
	return Line.plan(b,flank,{})

func _run() -> void:
	host.add_to_group("world_streamer")
	root.add_child(host)
	survey()
	if Job.C.DISTRICT_EVENTS:
		await cross(Vector2i.ZERO,P.PX,0)
		await cross(Vector2i(-1,2),P.PZ,5)
	host.free()
	for i in 45: await physics_frame
	print("Freight errors=",errors)
	quit(int(errors>0))

func envelope(r:Dictionary) -> AABB:
	return AABB(Vector3(8,-1.08,Line.AXLE-3.27),Vector3(r.length-16,9.73,6.54))

func survey() -> void:
	var count:=0
	var long:=0
	var output:FileAccess
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():
		output=FileAccess.open(args[0],FileAccess.WRITE)
		if not check(output!=null,"Cannot write geometry"): return
	for x in range(-4,5):
		for z in range(-4,5):
			var k:=Vector2i(x,z)
			for t in P.deck_tiers(k):
				for side in [P.PX,P.PZ]:
					var b:=P.bridge(k,side,t)
					var r:=route(b)
					if r.is_empty(): continue
					count+=1
					if b.long: long+=1
					check(r==route(b),"Unstable line")
					check(Line.plan(b,{},{"a":k,"t":t,"axis":b.axis}).is_empty(),"Took scenario bridge")
					check(Line.plan(b,{"side":side},{}).is_empty(),"Double booking")
					var m:=Job.Parts.new()
					var shapes:=[]
					Line.new(m,shapes,r,true).build()
					check(m.collide and m.solid_specs().is_empty(),"Detail collision leaked")
					var local:=Transform3D(Basis(r.x,Vector3.UP,r.z),r.origin).affine_inverse()
					var swept:=envelope(r)
					for spec in shapes:
						var box:AABB=local*spec[1]*AABB(-spec[0]*0.5,spec[0])
						check(not swept.intersects(box),"Beam in train path "+str(box))
					if not output: continue
					for e in m.boxes:
						var xf:=Job.Parts.draw_transform(e)
						var size:=xf.basis.get_scale()
						if not xf.basis.is_equal_approx(Basis.from_scale(size)): continue
						var c:=xf.origin
						output.store_csv_line(PackedStringArray([count,e[1].to_html(),c.x,c.y,c.z,size.x,size.y,size.z]))
	print("9x9 lines=",count," short=",count-long," long=",long)
	check((long>0 and count>long) if Job.C.DISTRICT_EVENTS else count==0,"Coverage")
	if not Job.C.DISTRICT_EVENTS: return
	if args.size()>1:
		output=FileAccess.open(args[1],FileAccess.WRITE)
		if not check(output!=null,"Cannot write assembled stations"): return
	else:
		output=null
	station(P.bridge(Vector2i.ZERO,P.PX,0),output)
	station(P.bridge(Vector2i(-1,2),P.PZ,5),output)

# Look for clashes across MASS and WALK, including the gallery at the
# opposite end. Keep this export separate from the isolated rail pieces.
func station(bridge:Dictionary,output:FileAccess) -> void:
	var r:=route(bridge)
	if not check(not r.is_empty(),"Missing station"): return
	var swept:=Transform3D(Basis(r.x,Vector3.UP,r.z),r.origin)*envelope(r)
	var nearby:=swept.grow(18)
	var count:=0
	for key:Vector2i in [bridge.a,bridge.b]:
		var parts:=Job.Parts.new()
		B.mass(parts,[],key,true)
		for vi in P.lot(key).get("vols",[]).size():
			for side in 4: B.face(parts,key,vi+1,side,true)
		var parent:=Node3D.new()
		B.walk(parts,[],parent,key,bridge.t)
		parent.free()
		for e in parts.boxes:
			var xf:=Job.Parts.draw_transform(e)
			var size:=xf.basis.get_scale()
			if not xf.basis.is_equal_approx(Basis.from_scale(size)): continue
			var c:=xf.origin
			var box:=AABB(c-size*0.5,size)
			if not nearby.intersects(box): continue
			check(not swept.intersects(box),"City in train path "+str(box))
			count+=1
			if output:
				output.store_csv_line(PackedStringArray([str(key),e[1].to_html(),c.x,c.y,c.z,size.x,size.y,size.z]))
	print("Station ",bridge.a," tier=",bridge.t," nearby boxes=",count)
	check(count>0,"Empty station")

func cross(k:Vector2i,side:Vector2i,tier:int) -> void:
	q=route(P.bridge(k,side,tier))
	if not check(not q.is_empty(),"Missing test line"): return
	var period:=Train.period(q)
	var prev:=Train.schedule(q,0)
	for tick in range(1,roundi(60*period)+1):
		var state:=Train.schedule(q,fposmod(tick/60.0,period))
		check(absf(state.x-prev.x)<0.36 and absf(state.y-prev.y)<0.20,"Timetable discontinuity")
		prev=state
	var key:=Vector3i(floori(float(k.x)/Job.C.CHUNK_LOTS),floori(float(tier)/Job.C.BAND_TIERS),floori(float(k.y)/Job.C.CHUNK_LOTS))
	host.district.seconds=Cycle.PERIOD-Train.phase(q,0)
	var job:=Job.new(Job.Kind.WALK,key)
	while not job.step(Time.get_ticks_usec()+10000): pass
	var chunk:=job.finish()
	host.add_child(chunk)
	vehicle=null
	for n in chunk.get_children():
		if n is Train and n.q.origin==q.origin: vehicle=n
	if not check(is_instance_valid(vehicle),"Missing consist"):
		chunk.free()
		return
	check(vehicle.deck.global_basis.determinant()>0.99,"Mirrored body")
	var cars:=0
	for node in vehicle.deck.get_children():
		if node.has_node("Suspension"): cars+=1
	check(cars==q.cars,"Missing cars")
	host.player=load("res://player/PlayerCourier.tscn").instantiate()
	host.player.position=q.origin+q.x*q.stops[0]-q.z*2.35+Vector3.UP*0.08
	host.add_child(host.player)
	host.stream_ready=true
	for i in 15: await physics_frame
	print("Board at ",host.player.position," toward ",q.z," cars=",cars)
	for idx in 2:
		if not check(vehicle.signals[idx].visible,"Dark loading posts"): break
		if not await _jump(1): break
		var sound:=false
		var bell:=false
		var end:float=q.stops[1-idx]
		var slip:=0.0
		for tick in 1990:
			await physics_frame
			var pos:=_local()
			slip=maxf(slip,absf(pos.x-vehicle.deck.position.dot(q.x)))
			sound=sound or vehicle.motors[0].playing
			bell=bell or vehicle.bell.playing
			if pos.y< -1 or vehicle.signals[1-idx].visible: break
		check(sound and bell,"Silent departure")
		check(slip<0.6 and absf(_local().x-end)<0.6,"Lost rider "+str(_local())+" slip="+str(slip))
		for i in 12: await physics_frame
		if not await _jump(-1): break
		print("Ride ",idx," exit=",_local()," peak drift=",slip," bell=",bell," drive=",sound)
	host.stream_ready=false
	host.player.free()
	host.district.seconds+=14.0
	host.remove_child(chunk)
	host.add_child(chunk)
	for i in 3: await physics_frame
	var expected:=Train.schedule(q,Train.phase(q,host.district.seconds))
	check(absf(vehicle.deck.position.dot(q.x)-expected.x)<0.01 and absf(expected.y)>0.0,"Rail reset after reload")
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
