extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tools/VerifyRing.gd
const V := preload("res://world/city/OvercityV6.gd")
const Job := preload("res://world/city/ChunkJob.gd")
const Detail := preload("res://world/city/DetailCollision.gd")
const U := Vector3.UP
class Host extends Node3D:
	var district := preload("res://world/events/DistrictCycle.gd").new()
	var stream_ready := true
	var player:Node3D

var far_poses := {}
var errors := 0
var rays := 0

func check(ok:bool, msg:String) -> void:
	if ok: return
	errors += 1
	if errors <= 8: push_error(msg)

func ray(start:Vector3, end:Vector3) -> Dictionary:
	rays += 1
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start,end))

func floor_at(at:Vector3) -> void:
	var hit := ray(at+U*0.5,at-U*0.5)
	check(not hit.is_empty() and absf(hit.position.y-at.y)<0.01,"Missing deck at "+str(at))

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var q := V.plan(Vector2i.ZERO)
	if q.is_empty():
		push_error("Central ring missing, expected layout 4")
		quit(1)
		return
	var o:Vector3 = q.origin
	var r:float = q.radius
	var host := Host.new()
	root.add_child(host)
	host.add_to_group(&"world_streamer")
	for level in [Job.Kind.MASS_FAR,Job.Kind.MASS_NEAR]:
		var job := Job.new(level, Vector3i.ZERO)
		while not job.step(Time.get_ticks_usec()+10000): pass
		var chunk := job.finish()
		host.district.seconds = 31.0
		host.add_child(chunk)
		check(chunk.has_node("Exhaust")==V.C.DISTRICT_EVENTS,"Missing or disabled exhaust batch")
		if V.C.DISTRICT_EVENTS:
			await exercise(host,chunk,level==Job.Kind.MASS_NEAR)
		else:
			check(not chunk.has_node("RingHoistA") and not chunk.has_node("RingHoistB"),"Disabled hoists")
		var detail := Detail.new({"stats":{"built":1},"current":{job.key:{"level":level,"node":chunk}}})
		await physics_frame
		for i in int(q.count):
			var angle:float = q.yaw + TAU*i/q.count
			var axis := Vector3(cos(angle),0,sin(angle))
			var deck := o+axis*r*0.95+U*22.4
			if level==Job.Kind.MASS_FAR:
				check(ray(deck+U*3,deck-U*3).is_empty(),"Far station has physics")
				continue
			detail.step(deck,Time.get_ticks_usec()+1000000)
			await physics_frame
			# Probe between tread ties, then on the joint of adjacent chords.
			floor_at(deck+axis.cross(U)*5.0)
			floor_at(deck+axis.cross(U)*r*0.95*tan(PI/q.count))
		if level==Job.Kind.MASS_NEAR:
			for arm:Array in q.anchors:
				var axis := Vector3(arm[2].x,0,arm[2].y)
				var at := o+axis*(r+14.0)+U*22.15
				detail.step(at,Time.get_ticks_usec()+1000000)
				await physics_frame
				floor_at(at)
			detail.step(o-U*90,Time.get_ticks_usec()+1000000)
			await physics_frame
			check(ray(o+U*30,o-U*175).is_empty(),"Blocked throat")
			for sign_x:float in [-1,1]:
				var rail:Vector3 = Vector3(cos(q.yaw),0,sin(q.yaw)).cross(U)*sign_x*r*q.bore*0.72
				floor_at(o+rail-U*106.5)
		chunk.free()
		await physics_frame
	host.free()
	print("Ring poses=",far_poses.size()," rays=",rays," arms=",q.anchors.size()," errors=",errors)
	quit(1 if errors else 0)

func exercise(host:Host, chunk:Node3D, near:bool) -> void:
	var lifts:Array[Job.RingHoist] = []
	for child in chunk.get_children():
		if child is Job.RingHoist: lifts.append(child)
	check(lifts.size()==2,"Expected both suspended winches")
	var limits := {}
	for tick in range(0,181,3):
		host.district.seconds = 31.0+tick
		await physics_frame
		await physics_frame
		for lift in lifts:
			var at := lift.load_bay.position
			var key := str(lift.name)+"/"+str(tick)
			check(is_equal_approx(at.x,lift.carriage.position.x) and is_equal_approx(at.x,lift.ropes.position.x),"Detached carriage")
			check(is_equal_approx(lift.ropes.position.y-lift.ropes.scale.y,at.y+6.0),"Cable length")
			check((lift.load_bay is AnimatableBody3D)==near,"Wrong moving collision LOD")
			if near:
				check(far_poses.has(key) and at.distance_to(far_poses[key])<0.0001,"Position changed on reload")
				floor_at(lift.load_bay.global_position+U*6)
			else:
				far_poses[key] = at
			var bounds:AABB = limits.get(lift,AABB(at,Vector3.ZERO))
			limits[lift] = bounds.expand(at)
	for lift in lifts:
		var span:Vector3 = limits[lift].size
		check(span.x>1.97*lift.reach and span.y>23.7,"Stationary or truncated hoist")
