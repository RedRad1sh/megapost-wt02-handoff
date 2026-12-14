extends SceneTree
## Opening desk regression. Exercise the player's ray and interaction dispatch
## in both quarter frames. The route test separately runs without warps.
var failures := 0
var scene: Node
var q: Node3D
var actor: CharacterBody3D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ",what)
	if not ok:
		failures += 1

func aim(target: Vector3) -> void:
	var d: Vector3 = q.to_global(target) - actor.camera.global_position
	var yaw := atan2(-d.x,-d.z)
	actor.rotation.y = yaw
	actor.parkour.set_yaw(yaw)
	actor.parkour.pitch_rad = atan2(d.y,Vector2(d.x,d.z).length())
	for tick in 12:
		await physics_frame

func trace(a: Vector3, b: Vector3) -> Node:
	var ray := PhysicsRayQueryParameters3D.create(q.to_global(a),q.to_global(b))
	ray.exclude = [actor.get_rid()]
	return q.get_world_3d().direct_space_state.intersect_ray(ray).get("collider")

func inspect(mirror: bool) -> void:
	print("12-C mirror=",mirror)
	scene = load("res://world/prologue_v3/PrologueV3.tscn").instantiate()
	scene.slot = "user://window_%d_%d.save" % [OS.get_process_id(),int(mirror)]
	scene.continue_shift = false
	scene.site_index = int(mirror)
	scene.mirrored = mirror
	root.add_child(scene)
	for i in 2500:
		await physics_frame
		if scene.started:
			break
	check(scene.started,"stream ready")
	scene.get_node("WorldStreamer").set_process(false)
	q = scene.q
	actor = scene.player
	for i in 12:
		await physics_frame
	var eye: Camera3D = actor.camera
	var mittens := Vector3(6,0.93,0.55)
	var parcel := Vector3(10.7,1.19,5)
	print("opening eye ",q.to_local(eye.global_position)," facing ",q.global_basis.inverse()*(-eye.global_basis.z))
	for point in [mittens,parcel]:
		check(eye.is_position_in_frustum(q.to_global(point)),"opening framing "+str(point))
	check(trace(q.to_local(eye.global_position),mittens)==null,"no obstruction to mittens")
	check(trace(q.to_local(eye.global_position),parcel)==scene.parcel_hit.get_parent(),"direct view to parcel")
	for z in [3.4,6.6]:
		var pane := trace(Vector3(10,1.62,z),Vector3(11.7,1.62,z))
		check(pane != null and pane.get_parent()==q.get_node("NightWindow"),"solid side pane z=%.1f"%z)
	check(trace(Vector3(10,1.65,5),Vector3(11.55,1.65,5))==null,"clerk visible across opening")
	check(trace(Vector3(10,2.4,5),Vector3(11.55,2.4,5))!=null,"transom blocks vault")
	var ticket: Label3D = scene.parcel_display.find_children("*","Label3D",false,false)[0]
	check(ticket.text=="6-Б" and ticket.global_basis.determinant()>0,"readable address in both frames")
	var mechanic := trace(Vector3(11.5,1.3,8.25),Vector3(10,1.3,8.25))
	check(mechanic==q.get_node("NightWindow/Mechanic"),"mechanic blocks approach from rear")
	for z in [3.95,6.05]:
		actor.global_position = q.to_global(Vector3(9.54,0.04,z))
		actor._reset_after_warp()
		for i in 12:
			await physics_frame
		await aim(parcel)
		check(actor.get_interaction_prompt().contains("6-Б"),"side approach z=%.2f"%z)
	actor.global_position = q.to_global(Vector3(8.65,0.04,5))
	actor._reset_after_warp()
	for i in 12:
		await physics_frame
	for at in [Vector3(10.31,0.65,5),Vector3(10.65,1.04,3.8),Vector3(11.1,1.64,6.6)]:
		await aim(at)
		actor._try_interact()
		check(not actor.get_interaction_prompt().contains("Взять") and scene.order.state=="counter","no pickup from "+str(at))
	await aim(Vector3(10.7,1.19,5))
	check(actor.get_interaction_prompt().contains("6-Б"),"player ray resolves exact parcel")
	actor._try_interact()
	actor._try_interact()
	for i in 3:
		await physics_frame
	check(scene.order.state=="ready" and actor.is_holding_something,"single transfer")
	check(not scene.parcel_display.visible and scene.parcel_hit.disabled and actor.get_interaction_prompt().is_empty(),"no stale visual or prompt")
	check(trace(Vector3(10.7,2,5),Vector3(10.7,0,5))==q.get_node("Dispatch/Counter"),"desk remains solid")
	var save: String = scene.slot
	scene.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(save)

func run() -> void:
	await inspect(false)
	await inspect(true)
	print("WINDOW failures=",failures)
	quit(int(failures>0))
