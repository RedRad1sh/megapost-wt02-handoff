extends SceneTree
## Check persistence on disk with the real scenario order. No GameManager parcel.
const Plan := preload("res://world/prologue_v3/QuarterPlan.gd")
const Order := preload("res://world/prologue_v3/Order.gd")
const Visual := preload("res://world/prologue_v3/receiver/intake_visual.gd")
var failures := 0
var world := Node3D.new()
var actor: CharacterBody3D
var q: Node3D
var accepted := 0
var slot := "user://test_state_%d.save" % OS.get_process_id()

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ",label)

func hit(a: Vector3,b: Vector3) -> Node:
	var query := PhysicsRayQueryParameters3D.create(q.to_global(a),q.to_global(b))
	query.exclude = [actor.get_rid()]
	return world.get_world_3d().direct_space_state.intersect_ray(query).get("collider")

func bridge(a: Vector3,b: Vector3) -> bool:
	var body := hit(a,b)
	return body != null and q.get_node("FreightBridge").is_ancestor_of(body)

func sightlines() -> void:
	var low := Vector3(46.5,-40.32,68.5)
	var high := Vector3(27,1.68,66.48)
	var seat := Vector3(94,-41,110)
	var span := Vector3(46,-38,115.5)
	check(bridge(low,span) and not bridge(low,seat),"slit reveals only the near span")
	check(bridge(high,span) and bridge(high,seat),"second view of that span and its bearing")
	check(hit(Vector3(11.35,1.4,7.5),Vector3(16.5,1.4,7.5))==q.get_node("SharedWall/Spine"),"no door through service wall")
	var points := [Vector3(5,0,17),Vector3(5,0,26),Vector3(-10,0,26)]
	for x in [1,4,7,10]:
		for z in [1.5,5,10.5]:
			points.append(Vector3(x,0,z))
	for y in [0,-6,-21,-38.5,-42]:
		for x in [-11.7,-8.2]:
			points.append(Vector3(x,y,43))
	for x in [-14,-5,3.5,10,16,21]:
		for z in [54,63,68.5,73.5]:
			points.append(Vector3(x,-42,z))
	# Both sides of the new courts, including the upper stair landings and
	# the two lower levels that can be reached over the parapet.
	points.append_array([Vector3(-7.55,0,11.02),Vector3(-1,5.44,2.92),
		Vector3(8.99,9.82,14.04),Vector3(-11.46,5.44,20.37),Vector3(-0.4,0,16.84),
		Vector3(-6.3,-36,72.04),Vector3(-12.2,-30.1,56.92),Vector3(17,-30.1,56.92),
		Vector3(-2.8,-44.39,82),Vector3(20.3,-43.55,82)])
	var leaks := 0
	var count := 0
	for p in points:
		for h in [0.9,1.68,2.85]:
			for x in [5.5,20,45.65,64,85,94]:
				for y in [-38,-34.6]:
					var before: Vector3 = p+Vector3.UP*h
					var body := hit(before,Vector3(x,y,116.5))
					if not body or q.get_node("FreightBridge").is_ancestor_of(body): leaks+=1
					count+=1
	check(leaks==0,"occlusion, %d/%d leaks" % [leaks,count])

func new_order(resume: bool) -> Node:
	var o := Order.new()
	world.add_child(o)
	o.setup(actor,"test-site",slot,resume)
	o.accepted.connect(func(): accepted+=1)
	return o

func run() -> void:
	root.add_child(world)
	actor = load("res://player/PlayerCourier.tscn").instantiate()
	actor.set_script(load("res://world/prologue_v3/Courier884.gd"))
	world.add_child(actor)
	actor.set_physics_process(false)
	var normal := Plan.select_site()
	var alt := Plan.select_site(1,true)
	check(normal==Plan.select_site() and normal.id!=alt.id and alt.pose.basis.determinant()<0,"deterministic whole-site reservation and mirror")
	for site in [normal,alt]:
		q = load("res://world/prologue_v3/Shift.gd").new()
		world.add_child(q)
		q.build(site)
		await physics_frame
		await physics_frame
		sightlines()
		q.free()
	var order := new_order(false)
	check(order.take() and not order.take(),"one pickup")
	var data = actor.held_parcel_data
	actor.throw_or_drop_held_object()
	check(actor.held_parcel_data==data and not order.place_at_receiver(&"9"),"no free copy or wrong recipient")
	order.checkpoint = &"BeforeSeam"
	order.mark("watch")
	order.free()
	actor.release_at_tray()
	order = new_order(true)
	check(order.checkpoint==&"BeforeSeam" and actor.held_parcel_data==order.parcel and not order.mark("watch"),"checkpoint, owner and one-time event restored")
	check(order.place_at_receiver(&"6-B") and not order.place_at_receiver(&"6-B"),"explicit handoff only")
	for t in [2.0,5.0,9.0]:
		order.tick(t-order.elapsed)
		var pose := Visual.compute_pose(order.elapsed)
		order.free()
		order = new_order(true)
		check(order.elapsed==t and pose==Visual.compute_pose(order.elapsed) and order.checkpoint==&"Receiver" and
			not order.take() and not order.place_at_receiver(&"6-B") and not actor.is_holding_something and
			order.state==("intake" if t<8 else "done"), "reload %d s" % t)
	order.tick(40.0)
	check(accepted==1 and order.address()==Order.NEXT and not order.can_place(&"6-B"),"accepted once with no loaded receiver")
	world.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(slot)
	quit(1 if failures else 0)
