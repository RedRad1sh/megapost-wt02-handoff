extends SceneTree
## Godot --fixed-fps 60 -s tools/capture_prologue_v3.gd [-- mirror]
## Independent save and observer. The route test drives the actual player.
const VIEWS := [
	["01_entry",Vector3(3.64,1.67,2.78),Vector3(10.64,0.97,2.332)],
	["01_heater",Vector3(5.64,1.64,3.32),Vector3(5.93,0.585,0.64)],
	["01_cart",Vector3(6.41,1.64,8.85),Vector3(9.82,1.04,7.88)],
	["01_window",Vector3(8.85,1.49,4.53),Vector3(10.8,1.33,5.08)],
	["01_exit",Vector3(8.99,1.57,5.34),Vector3(5.18,1.60,11.86)],
	["02_street",Vector3(4.29,1.62,12.39),Vector3(4.62,1.47,20)],
	["03_lift",Vector3(-10,1.61,37.2),Vector3(-11.3,1.46,43.0)],
	["04_sorting",Vector3(-10.65,-40.36,68.12),Vector3(2.1,-40.22,68.23)],
	["05_slit",Vector3(46.52,-40.32,68.9),Vector3(46.8,-36.6,115)],
	["06_seam",Vector3(59.51,-40.34,68.71),Vector3(69.1,-41.6,70)],
	["07_pump",Vector3(103.2,-23.04,50.37),Vector3(105.5,-24.36,54.8)],
	["08_overlook",Vector3(27,1.64,64.69),Vector3(43,-18.8,115.5)],
	["09_return",Vector3(26.51,1.65,50.8),Vector3(26.23,1.56,32.3)],
	["10_intake",Vector3(15.97,1.56,4.78),Vector3(14.8,1.035,5.0)],
	["11_bridge",Vector3(40,1.6,4.1),Vector3(39.4,1.75,-9.0)]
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

func capture() -> bool:
	var q: Node3D = session.q
	for view in VIEWS:
		var id: String = view[0]
		if id=="01_exit":
			if not session.order.take():
				return false
		if id=="10_intake":
			if not session.order.place_at_receiver(&"6-B"):
				return false
			for i in 236: await physics_frame
		camera.look_at_from_position(q.to_global(view[1]),q.to_global(view[2]),Vector3.UP)
		camera.fov = 36 if id=="10_intake" else 54
		if id=="01_entry":
			camera.global_transform = session.player.camera.global_transform
			camera.fov = session.player.camera.fov
		for i in 3: await process_frame
		if not camera.is_current() or not camera.is_position_in_frustum(q.to_global(view[2])):
			push_error("Invalid camera pose "+id)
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
