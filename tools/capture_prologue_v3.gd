extends SceneTree
## Godot --fixed-fps 60 -s tools/capture_prologue_v3.gd [-- mirror]
## Independent save and observer. The route test drives the actual player.
const Line := preload("res://world/prologue_v3/FreightLine.gd")
const VIEWS := [
	["01_entry",Vector3(-7.55,1.66,11.02),Vector3(5.18,7.86,5.44)],
	["01_gallery",Vector3(-0.81,7.1,2.86),Vector3(5.26,9.12,12.2)],
	["01_heater",Vector3(5.64,1.64,3.32),Vector3(5.93,0.585,0.64)],
	["01_cart",Vector3(6.41,1.64,8.85),Vector3(9.82,1.04,7.88)],
	["01_window",Vector3(8.85,1.49,4.53),Vector3(10.8,1.33,5.08)],
	["01_exit",Vector3(8.54,1.66,5.32),Vector3(-4.2,5.52,12)],
	["02_street",Vector3(4.29,1.62,12.39),Vector3(4.62,1.47,20)],
	["03_lift",Vector3(-10,1.61,37.2),Vector3(-11.3,1.46,43.0)],
	["04_sorting",Vector3(-10,-40.32,55.45),Vector3(1.2,-31.6,70.1)],
	["04_scan",Vector3(-2.84,-40.32,62),Vector3(6.1,-37.91,63.04)],
	["04_carrier",Vector3(15.5,-40.32,72.88),Vector3(6.1,-39.15,81.72)],
	["04_dispatch",Vector3(10.61,-40.32,70.08),Vector3(3,-33.5,81.65)],
	["05_slit",Vector3(46.52,-40.32,68.9),Vector3(46.8,-36.6,115)],
	["06_seam",Vector3(59.51,-40.34,68.71),Vector3(69.1,-41.6,70)],
	["06_climb",Vector3(84,-37.12,73),Vector3(79.85,-33.5,83.5)],
	["06_grip",Vector3(82.43,-33.32,84.22),Vector3(74,-31.44,82.8)],
	["07_ring",Vector3(91.62,-27.9,64.11),Vector3(99.76,-21.6,55.55)],
	["07_pump",Vector3(107.9,-22.42,50.95),Vector3(106,-24.45,54.9)],
	["07_kick",Vector3(110.45,-22.32,56.12),Vector3(111.35,-20.3,61.73)],
	["08_main",Vector3(108.79,-18.17,61.25),Vector3(82,-10.51,63.22)],
	["08_gap",Vector3(67,-8.72,63.4),Vector3(58.28,-10.07,63.33)],
	["08_cornice",Vector3(48.37,-4.42,65.19),Vector3(39.11,-1.23,64.98)],
	["08_overlook",Vector3(27,1.68,66.45),Vector3(46,-38,115.5)],
	["08_yard",Vector3(67.9,-8.72,46.6),Vector3(72,-6,25)],
	["08_exchange",Vector3(78,-8.72,24.3),Vector3(52,-4.3,25.9)],
	["08_feed",Vector3(80.76,-3.65,17.41),Vector3(59,-3.7,12.41)],
	["08_crossing",Vector3(70.12,-3.65,10.22),Vector3(43,-4,15.8)],
	["08_window",Vector3(41.25,-3.65,10),Vector3(39,-1.1,26)],
	["09_return",Vector3(26.51,1.65,50.8),Vector3(26.23,1.56,32.3)],
	["09_bend",Vector3(26.46,1.66,44.74),Vector3(32.29,4.52,36.16)],
	["09_shaft",Vector3(31.24,3.24,34.74),Vector3(43.43,6.32,26.5)],
	["10_intake",Vector3(15.97,1.56,4.78),Vector3(14.8,1.035,5.0)],
	["11_bridge",Vector3(40,1.6,4.1),Vector3(39.4,1.75,-9.0)],
	["11_front",Vector3(48,1.66,-9),Vector3(89,5,9)],
	["11_concourse",Vector3(83,1.66,6),Vector3(106,2.2,12.43)],
	["11_shutter",Vector3(106.5,1.66,5.13),Vector3(106.4,3.8,23.5)],
	["11_outer",Vector3(96.4,7.84,23.19),Vector3(96.4,12.43,8.65)],
	["11_canopy",Vector3(99.5,14.07,6.45),Vector3(78.5,10,7.5)]
]
var session: Node
var camera := Camera3D.new()
var audit := false
var out := ""

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	audit = args.has("audit")
	if not audit and DisplayServer.get_name()=="headless":
		push_error("PNG output needs a display. Use -- audit to check poses without writing images.")
		camera.free()
		quit(2)
		return
	var tag := "v3_%s_%s" % [Time.get_unix_time_from_system(),OS.get_process_id()]
	out = "user://captures/"+tag
	if not audit and DirAccess.make_dir_recursive_absolute(out)!=OK:
		push_error("Cannot create "+out)
		camera.free()
		quit(1)
		return
	session = load("res://world/prologue_v3/PrologueV3.tscn").instantiate()
	session.slot = "user://capture_"+tag+".save"
	session.continue_shift = false
	session.mirrored = args.has("mirror")
	session.site_index = int(session.mirrored)
	root.add_child(session)
	session.add_child(camera)
	for i in 2500:
		await physics_frame
		if session.started: break
	var ok := false
	if session.started:
		session.staging.get_node("Shift884").hide()
		camera.far = session.player.camera.far
		camera.make_current()
		ok = await capture()
	else:
		push_error("Prologue stream did not start")
	var slot: String = session.slot
	session.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(slot)
	if ok and not audit:
		print("PNG ", ProjectSettings.globalize_path(out))
	quit(0 if ok else 1)

# Only advance the capture session. Never move the cargo by hand or
# change the player's save. Bound the wait in case an animation is absent.
func seek_line(id: String) -> bool:
	var line: Line = session.q.line
	for step in 3000:
		match id:
			"04_scan":
				if line.stripe.visible and line.elapsed>=4.22: return true
			"04_carrier":
				if line.stage==Line.Stage.CROSSING and line.elapsed>=0.65: return true
			"04_dispatch":
				if line.stage==Line.Stage.DISPATCH and line.elapsed>=2.8: return true
			_: return true
		line.advance(1.0/60)
	push_error("Missing freight pose "+id)
	return false

func capture() -> bool:
	var q: Node3D = session.q
	for view in VIEWS:
		var id: String = view[0]
		if not seek_line(id): return false
		if id=="01_exit":
			if not session.order.take():
				return false
		if id=="10_intake":
			if not session.order.place_at_receiver(&"6-B"):
				return false
			for i in 236: await physics_frame
		camera.look_at_from_position(q.to_global(view[1]),q.to_global(view[2]),Vector3.UP)
		camera.fov = 36 if id=="10_intake" else 54
		if id.begins_with("11_") or id in ["08_yard","08_exchange","08_feed","08_crossing","08_window","01_exit","01_gallery","04_sorting","04_dispatch","06_climb","07_ring","07_kick","08_gap","08_main","09_bend","09_shaft"]:
			camera.fov = 68
		if id=="01_entry":
			camera.global_transform = session.player.camera.global_transform
			camera.fov = session.player.camera.fov
		for i in 3: await process_frame
		if not camera.is_current() or not camera.is_position_in_frustum(q.to_global(view[2])):
			push_error("Invalid camera pose "+id)
			return false
		if id=="07_pump":
			# The first sight of 781 is occluded. Capture the second sight,
			# once the observer clears the column on the far side of the well.
			var query := PhysicsRayQueryParameters3D.create(camera.global_position,q.to_global(view[2]))
			var blocker: Node = q.get_world_3d().direct_space_state.intersect_ray(query).get("collider")
			if blocker and blocker!=session.q.warden and not session.q.warden.is_ancestor_of(blocker):
				push_error("Warden hidden by "+str(blocker.get_path()))
				return false
		if audit:
			print("POSE ",id," ",camera.global_position)
			continue
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		if not frame or frame.is_empty() or frame.save_png(out.path_join(id+".png"))!=OK:
			push_error("Frame capture failed "+id)
			return false
	return true
