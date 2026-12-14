extends SceneTree
## Run with --fixed-fps 60. Drive the project's real player, never warp between legs.
var scene: Node
var actor: CharacterBody3D
var q: Node3D
var failures := 0
var frames := 0
var states := {}
var quick := false
var retry := false
var slot := "user://test_prologue_v3_%d.save" % OS.get_process_id()

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	if not ok:
		failures += 1
		print("FAIL ",label," at ",pos()," state ",actor.parkour.state)
	else:
		print("PASS ",label)
	return ok

func pos() -> Vector3:
	return q.to_local(actor.global_position)

func wait_ticks(n: int) -> void:
	for i in n:
		await physics_frame
		frames += 1
		states[actor.parkour.state] = true

func face(d: Vector3) -> void:
	var world := q.global_basis * d
	var yaw := atan2(-world.x,-world.z)
	actor.rotation.y = yaw
	actor.parkour.set_yaw(yaw)

func drive(x: float, z: float, speed := 1.0) -> bool:
	var target := Vector3(x,0,z)
	for i in 1200:
		var d := target - pos()
		d.y = 0
		if d.length() < 0.24:
			return true
		if i > 0 and i % 260 == 0:
			print("STEP ",target," ",pos(), " state ",actor.parkour.state)
		face(d)
		Input.action_press("move_forward",speed)
		await wait_ticks(1)
	check(false,"walk to "+str(target))
	return false

func stop() -> void:
	for a in ["move_forward","sprint","jump","crouch","parkour_turn_180"]:
		Input.action_release(a)
	await wait_ticks(22)

func path(points: Array) -> bool:
	for p: Vector2 in points:
		if not await drive(p.x,p.y):
			return false
	await stop()
	return true

func interact(at: Vector3, what: String) -> bool:
	var d := at - q.to_local(actor.camera.global_position)
	face(d)
	actor.parkour.pitch_rad = atan2(d.y,Vector2(d.x,d.z).length())
	await wait_ticks(12)
	var prompt: String = actor.get_interaction_prompt()
	if not check(prompt.contains(what),what+" ray "+prompt):
		return false
	var e := InputEventAction.new()
	e.action = "interact"
	e.pressed = true
	actor._unhandled_input(e)
	await wait_ticks(2)
	return true

# Measure rendered faces, not physics hits. A ray can return the intended
# floor even when a second, differently shaded surface covers the same area.
func _check_floors() -> void:
	var inv := q.global_transform.affine_inverse()
	var tops: Array[AABB] = []
	for n: GeometryInstance3D in q.find_children("*","GeometryInstance3D",true,false):
		if not n.is_visible_in_tree(): continue
		var xf := inv * n.global_transform
		if n is MeshInstance3D and n.mesh is BoxMesh:
			tops.append(xf * n.mesh.get_aabb())
		elif n is MultiMeshInstance3D and n.multimesh != null and n.multimesh.mesh is BoxMesh:
			var mm: MultiMesh = n.multimesh
			for i in mm.instance_count:
				tops.append((xf * mm.get_instance_transform(i)) * mm.mesh.get_aabb())
	for sample in [Vector2(16.7,5),Vector2(10.2,5),Vector2(13,15)]:
		var count := 0
		for box in tops:
			if absf(box.end.y) < 0.001 and Rect2(box.position.x,box.position.z,box.size.x,box.size.z).has_point(sample):
				count += 1
		check(count==1,"one visible floor at %s (got %d)" % [sample,count])

func run() -> void:
	var args := OS.get_cmdline_user_args()
	quick = args.has("fast")
	retry = args.has("ledge")
	scene = load("res://world/prologue_v3/PrologueV3.tscn").instantiate()
	scene.mirrored = args.has("mirror")
	scene.site_index = 1 if scene.mirrored else 0
	scene.slot = slot
	scene.continue_shift = false
	root.add_child(scene)
	q = scene.q
	actor = scene.player
	_check_floors()
	var streamer := scene.get_node("WorldStreamer")
	for i in 2500:
		await physics_frame
		if scene.started:
			break
	await wait_ticks(10)
	if check(scene.started and actor.is_on_floor(),"cold streamed start"):
		if args.has("freeze_stream"):
			streamer.set_process(false)
		if args.has("galleries"):
			await galleries()
		else:
			await route()
	await stop()
	print("V3 frames=",frames," states=",states," failures=",failures)
	scene.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(slot)
	quit(1 if failures else 0)

func galleries() -> void:
	# Two flights up and two down. Do not skip corners or warp to a landing.
	if not await path([Vector2(-13.0,6),Vector2(-13.0,2.92),Vector2(-12.1,2.92),Vector2(-1,2.92)]): return
	if not check(absf(pos().y-5.44)<0.18,"first gallery"): return
	if not await path([Vector2(8.99,2.92),Vector2(8.99,14.04)]): return
	if not check(absf(pos().y-9.82)<0.18,"above service booth"): return
	if not await path([Vector2(-1.0,14.04),Vector2(-1.0,16.84),Vector2(-11.46,16.84)]): return
	if not check(absf(pos().y-5.44)<0.18,"west landing"): return
	if not await path([Vector2(-11.46,20.37),Vector2(1.66,20.37),Vector2(1.66,18.36),Vector2(-0.4,18.36),Vector2(-0.4,6.1),Vector2(8.65,5)]): return
	check(absf(pos().y)<0.16 and actor.is_on_floor(),"return to counter")
	await interact(Vector3(10.7,1.2,5),"Взять")

func mezzanine() -> void:
	if not await path([Vector2(-6.3,56.6),Vector2(-6.3,72.04),Vector2(-12.2,72.04)]): return
	if not check(absf(pos().y+36)<0.16,"freight stair turn"): return
	if not await path([Vector2(-12.2,56.92),Vector2(17,56.92)]): return
	if not check(absf(pos().y+30.1)<0.16 and q.line.scanned,"observation gallery"): return
	if not await path([Vector2(-12.2,56.92),Vector2(-12.2,72.04),Vector2(-6.3,72.04),Vector2(-6.3,56.6)]): return
	if not await path([Vector2(-2.8,56.6),Vector2(-2.8,82)]): return
	if not check(absf(pos().y+44.39)<0.16,"lower service pit"): return
	if not await path([Vector2(-2.8,55),Vector2(8.7,55),Vector2(8.7,68.4),Vector2(20.3,68.4),Vector2(20.3,82)]): return
	if not check(absf(pos().y+43.55)<0.16,"east dock via upright bypass"): return
	if not await path([Vector2(20.3,68.4)]): return
	check(absf(pos().y+42)<0.16 and actor.is_holding_something,"return with parcel")

func route() -> void:
	Input.action_press("grapple")
	actor._try_grapple()
	await wait_ticks(3)
	Input.action_release("grapple")
	check(not actor.has_grapple() and not actor.has_node("GrappleView") and not actor._grapple_active and not actor._grapple_armed and actor._grapple.preview.is_empty(),"late-game grapple unavailable")
	check("grapple" in scene.get_node("PauseMenu")._settings.hidden_actions,"no grapple in pause controls")
	if not await path([Vector2(8.65,5)]): return
	if not await interact(Vector3(10.7,1.2,5),"Взять"): return
	check(actor.is_holding_something and not scene.order.take(),"parcel ownership")
	if not await path([Vector2(5,10),Vector2(4.05,17),Vector2(4.05,26),Vector2(-10,26),Vector2(-10,43)]): return
	if not await interact(Vector3(-12.65,1.07,42.6),"подъёмник"): return
	await wait_ticks(465)
	if not check(absf(pos().y + 42) < 0.1 and actor.is_on_floor(),"loaded descent -42 m"): return
	check(q.line.clock==0,"first cassette still inside feed")
	if not await path([Vector2(-10,51),Vector2(-12,55)]): return
	check(q.line.clock>0 and not q.line.scanned,"first feed starts on entry")
	if OS.get_cmdline_user_args().has("mezzanine"):
		await mezzanine()
		return
	if not await path([Vector2(-12,68.5),Vector2(-3,68.5)]): return
	if not await sorting(): return
	if not await wall_run(): return
	if not await path([Vector2(72.9,70.7)]): return
	Input.action_press("crouch")
	if not await drive(77.5,70.7): return
	Input.action_release("crouch")
	if not await path([Vector2(84,70.7),Vector2(84,84),Vector2(81,84)]):return
	if not await climb_lip(): return
	if not await path([Vector2(74,84),Vector2(74,68.25),Vector2(91.5,68.25)]):return
	check(absf(pos().y + 30) < 0.1,"compensator +12 m")
	if not await path([Vector2(91.5,50),Vector2(113,50),Vector2(113,56.3)]):return
	check(absf(pos().y + 24) < 0.1,"pump +6 m")
	if not await kick_turn():return
	if not await path([Vector2(103,61.5),Vector2(74,61.5)]):return
	if OS.get_cmdline_user_args().has("roof"):
		await roofs(OS.get_cmdline_user_args().has("sill"))
	else:
		await cornice()
	if failures>0:return
	if not await path([Vector2(26.5,26.61),Vector2(26.5,6),Vector2(16.7,5)]):return
	if not await interact(Vector3(14.8,0.95,5),"Поставить"):return
	check(not actor.is_holding_something and scene.order.state == "intake","single transfer")
	if not await path([Vector2(40,5),Vector2(40,-7)]):return
	check(actor.is_on_floor() and absf(pos().y)<0.1,"walk through to live bridge")
	await wait_ticks(500)
	check(scene.order.state == "done","intake completed off camera")
	check(scene.order.events.has("exit"),"side exit triggered")
	check(scene.order.events.has("runner") and scene.order.events.has("watch"),"courier and pump encounters")

	if OS.get_cmdline_user_args().has("roof"):
		await outside()

func outside() -> void:
	if not check(scene.on_city_network, "hand off recovery on city deck"):return
	if not await path([Vector2(80,-7),Vector2(80,5.25),Vector2(81,5.25)]):return
	face(Vector3.RIGHT)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	if not await cross_x(89.45):return
	await jump()
	if not await cross_x(100.2):return
	await stop()
	if not check(actor.is_on_floor() and absf(pos().y)<0.1,"freight yard jump"):return
	if not await path([Vector2(107,5.25),Vector2(107,-7)]):return
	check(actor.is_on_floor() and absf(pos().y)<0.1,"east gate back to city")
	if OS.get_cmdline_user_args().has("feed"):
		await loft()

func loft() -> void:
	if not await path([Vector2(106.41,6),Vector2(106.41,23.24),Vector2(96.37,23.24),
			Vector2(96.37,6.62),Vector2(108,6.62)]):return
	if not check(actor.is_on_floor() and absf(pos().y-12.41)<0.12,"through centre shutter to canopy"):return
	face(Vector3.LEFT)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	if not await cross_x(94.83,true):return
	await jump()
	if not await cross_x(83.62,true):return
	await stop()
	check(actor.is_on_floor() and absf(pos().y-9.43)<0.12,"canopy to dispatch roof")

func cornice() -> void:
	if retry:
		# Deliberately leave at walking speed, diagonally to the lower sill.
		if not await path([Vector2(73.5,63.31)]):return
		face(Vector3.LEFT)
		Input.action_press("move_forward")
		if not await cross_x(65.05,true):return
		face(Vector3(-1,0,0.55))
		await jump()
		if not await cross_x(60.2,true):return
		face(Vector3.LEFT)
		if not await cross_x(58.7,true):return
		await stop()
		if not check(pos().z>64 and pos().y < -11.7 and actor.is_on_floor(),"short diagonal jump to relief walk"):return
		if not await path([Vector2(50.6,65.19)]):return
	else:
		Input.action_press("sprint")
		face(Vector3.LEFT)
		Input.action_press("move_forward")
		if not await cross_x(64.7,true): return
		await jump()
		if not await cross_x(52.62,true): return
		await stop()
		check(pos().y>-8 and actor.is_on_floor(),"upper gap landing")
	if not await path([Vector2(49.52,65.19),Vector2(38.13,65.19)]):return
	check(pos().z>64 and actor.is_on_floor(),"outer cornice around exhaust")
	if not await path([Vector2(35.61,61.5),Vector2(31.75,61.5),Vector2(27,62)]):return
	check(absf(pos().y) < 0.1,"truss +24 m")
	if not await path([Vector2(26.5,55),Vector2(26.5,42.84),Vector2(31.21,42.84),Vector2(31.21,34.81)]):return
	check(pos().y>1.45 and actor.is_on_floor(),"pneumatic trunk crown")
	if not await path([Vector2(31.21,26.61)]):return

func roofs(sill: bool) -> void:
	if not await path([Vector2(67.92,61.5),Vector2(67.92,43.21)]):return
	var high := OS.get_cmdline_user_args().has("feed")
	if high:
		var feed := q.get_node("TransformerYard/Feed") as StaticBody3D
		var x := feed.position.x
		if not await path([Vector2(83.97,43.21),Vector2(83.97,30.94),Vector2(x,30.94),
				Vector2(x,16.9),Vector2(70,16.9),Vector2(70,9.37)]):return
		if not check(scene.order.checkpoint==&"Feed" and absf(pos().y+5.33)<0.1,"high takeoff over yard"):return
	elif sill:
		if not await path([Vector2(83.97,43.21),Vector2(83.97,25.88)]):return
	else:
		if not await path([Vector2(72.14,31.85)]):return
	face(Vector3.LEFT)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	if not await cross_x(64.55,true):return
	await jump()
	if not await cross_x(56.82,true):return
	await stop()
	if not check(actor.is_on_floor() and pos().x<59.8,"courier crosses roof canyon"):return
	if high and not check(absf(pos().y+5.33)<0.1,"land on upper transfer slab"):return
	if sill:
		if not await path([Vector2(57.16,22.94)]):return
		face(Vector3.LEFT)
		Input.action_press("move_forward")
		Input.action_press("sprint")
		if not await cross_x(54.32,true):return
		await jump()
		await wait_ticks(10)
		await stop()
		if not check(actor.parkour.state==ParkourMotor.S.LEDGE_HANG,"grip on loading window"):return
		await jump()
		await wait_ticks(85)
		if not check(actor.is_on_floor() and absf(pos().y+5.33)<0.1,"sill to lower gallery"):return
		if not await path([Vector2(44.87,22.94),Vector2(44.87,18.42)]):return
	else:
		if not await path([Vector2(56.5,9.37),Vector2(41.45,9.37)]):return
		face(Vector3.BACK)
		Input.action_press("sprint")
		Input.action_press("move_forward")
		for i in 100:
			if pos().z>12.11:break
			await wait_ticks(1)
		await jump()
		for i in 140:
			if pos().z>18.11:break
			await wait_ticks(1)
		await stop()
		if not check(actor.is_on_floor() and absf(pos().y+5.33)<0.1,"jump through north window"):return
	if not await path([Vector2(38.1,18.42),Vector2(38.1,38.09)]):return
	if not check(absf(pos().y-2.82)<0.18,"cross atrium on existing stair flight"):return
	if not await path([Vector2(34.15,38.09),Vector2(34.15,26.61)]):return
	check(actor.is_on_floor() and actor.is_holding_something and absf(pos().y)<0.1,"roof to mail trunk")

func cross_x(x: float, left := false) -> bool:
	for i in 360:
		if (pos().x <= x if left else pos().x >= x): return true
		await wait_ticks(1)
	return check(false,"cross x="+str(x))

func jump() -> void:
	Input.action_press("jump")
	await wait_ticks(4)
	Input.action_release("jump")

func sorting() -> bool:
	if not await path([Vector2(-7,68.5)]): return false
	face(Vector3.RIGHT)
	if quick: Input.action_press("sprint")
	Input.action_press("move_forward")
	if not await cross_x(-1.8):return false
	Input.action_press("crouch")
	if not await cross_x(6.8):return false
	Input.action_release("crouch")
	if not await cross_x(21.8):return false
	await jump()
	if not await cross_x(27.2):return false
	if not check(states.has(ParkourMotor.S.VAULT),"vault over sorting rim"):return false
	if retry:
		# Walk off the lip, land in the maintenance pan and climb out.
		await wait_ticks(100)
		if not check(actor.is_on_floor() and absf(pos().y+44.15)<0.1,"short jump tray"):return false
	await jump()
	if not await cross_x(34.4):return false
	Input.action_press("crouch")
	if not await cross_x(38.1):return false
	Input.action_release("crouch")
	if not await cross_x(46):return false
	await stop()
	if quick and not check(states.has(ParkourMotor.S.SLIDE),"slide"):return false
	return check(not actor.crouching and actor.is_on_floor(),"jump / cowl / first sight")

func wall_run() -> bool:
	if retry:
		if not await path([Vector2(57,68.5),Vector2(64,68.5)]):return false
		if not check(actor.is_on_floor() and absf(pos().y+46.1)<0.1,"miss to lower drain"):return false
		if not await path([Vector2(64,82.2),Vector2(58,82.2),Vector2(58,68.5)]):return false
		if not check(absf(pos().y+42)<0.1 and actor.is_holding_something,"return to run-up"):return false
	if not await path([Vector2(50,66.76)]):return false
	face(Vector3.RIGHT)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	if not await cross_x(59.1):return false
	var side := "правой" if scene.mirrored else "левой"
	check(scene.staging.hint.text.contains(side) and scene.order.checkpoint==&"BeforeSeam","wall-side hint and run-up saved")
	await jump()
	if not await cross_x(65.35):return false
	if not check(actor.parkour.state==ParkourMotor.S.WALLRUN,"wall run above drain"):return false
	check(scene.staging.hint.text.contains("влево" if scene.mirrored else "вправо"),"wall exit cue")
	face(Vector3(1,0,0.54))
	await jump()
	await wait_ticks(31)
	face(Vector3.RIGHT)
	await wait_ticks(18)
	await stop()
	return check(pos().x>69.5 and absf(pos().y+40.8)<0.1 and actor.is_on_floor(),"wall kick onto offset cowl")

func climb_lip() -> bool:
	face(Vector3.LEFT)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	if not await cross_x(77.4,true):return false
	await jump()
	await wait_ticks(10)
	await stop()
	if not check(actor.parkour.state==ParkourMotor.S.LEDGE_HANG,"grip on service rib"):return false
	await jump()
	await wait_ticks(85)
	return check(states.has(ParkourMotor.S.LEDGE_PULLUP) and actor.is_on_floor() and absf(pos().y+31.75)<0.1,"pull up with parcel")

# Above the pump, turn on the climb and kick back onto the first truss landing.
func kick_turn() -> bool:
	if not await path([Vector2(110.2,56.5),Vector2(110.2,61.65)]):return false
	face(Vector3.RIGHT)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	if not await cross_x(112.21):return false
	check(scene.order.checkpoint==&"BeforeWall" and scene.staging.hint.text==scene.staging.moves.face,"turn controls shown before launch")
	Input.action_press("jump")
	for i in 22:
		await wait_ticks(1)
		if actor.parkour.state == ParkourMotor.S.WALLCLIMB:break
	Input.action_release("jump")
	if not check(actor.parkour.state == ParkourMotor.S.WALLCLIMB,"pump wall climb"):return false
	await wait_ticks(2)
	Input.action_press("parkour_turn_180")
	await wait_ticks(2)
	Input.action_release("parkour_turn_180")
	await wait_ticks(14)
	if not check(actor.parkour.walls.turn_180_active and scene.staging.hint.text==scene.staging.moves.push,"turn active, ready to kick"):return false
	await jump()
	await wait_ticks(53)
	await stop()
	await wait_ticks(50)
	return check(actor.is_on_floor() and absf(pos().y+19.85)<0.1 and pos().x<110.5 and actor.is_holding_something,"180 turn and kick to truss with parcel")
