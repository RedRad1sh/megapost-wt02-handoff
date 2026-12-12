extends SceneTree
## Run with --fixed-fps 60. Drive the project's real player, never warp between legs.
var scene: Node
var actor: CharacterBody3D
var q: Node3D
var failures := 0
var frames := 0
var states := {}
var quick := false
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
	for a in ["move_forward","sprint","jump","crouch"]:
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

func run() -> void:
	var args := OS.get_cmdline_user_args()
	quick = args.has("fast")
	scene = load("res://world/prologue_v3/PrologueV3.tscn").instantiate()
	scene.mirrored = args.has("mirror")
	scene.site_index = 1 if scene.mirrored else 0
	scene.slot = slot
	scene.continue_shift = false
	root.add_child(scene)
	q = scene.q
	actor = scene.player
	var streamer := scene.get_node("WorldStreamer")
	for i in 2500:
		await physics_frame
		if scene.started:
			break
	await wait_ticks(10)
	if check(scene.started and actor.is_on_floor(),"cold streamed start"):
		if args.has("freeze_stream"):
			streamer.set_process(false)
		await route()
	await stop()
	print("V3 frames=",frames," states=",states," failures=",failures)
	scene.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(slot)
	quit(1 if failures else 0)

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
	if not await path([Vector2(-10,51),Vector2(-12,55),Vector2(-12,68.5),Vector2(-3,68.5)]): return
	if quick:
		if not await fast_cowl(): return
	else:
		Input.action_press("crouch")
		if not await drive(7.6,68.5): return
		Input.action_release("crouch")
		if not await path([Vector2(15,68.5),Vector2(20,70.15),Vector2(31,70.15),Vector2(41,70.15),Vector2(46.5,68.5)]): return
	check(not actor.crouching and actor.is_on_floor(),"tunnel / cowl / first sight")
	if quick:
		if not await fast_seam():return
	elif OS.get_cmdline_user_args().has("ledge"):
		if not await ledge_seam(): return
	else:
		if not await path([Vector2(60.5,68.5),Vector2(60.5,77.5),Vector2(74.5,77.5),Vector2(74.5,72.13)]):return
	if not await path([Vector2(77.4,72.02),Vector2(79,70.7),Vector2(84,70.7),Vector2(84,84),Vector2(74,84),Vector2(74,68.25),Vector2(91.5,68.25)]):return
	check(absf(pos().y + 30) < 0.1,"compensator +12 m")
	if not await path([Vector2(91.5,50),Vector2(113,50),Vector2(113,56.3)]):return
	check(absf(pos().y + 24) < 0.1,"pump +6 m")
	if quick:
		if not await fast_wall(): return
	elif not await path([Vector2(109.94,56.3),Vector2(109.94,62.1)]):return
	if not await path([Vector2(103,61.5),Vector2(74,61.5)]):return
	if quick:
		Input.action_press("sprint")
		face(Vector3.LEFT)
		Input.action_press("move_forward")
		if not await cross_x(64.7,true): return
		await jump()
		if not await cross_x(54,true): return
		await stop()
		check(pos().y>-8 and actor.is_on_floor(),"upper gap landing")
	else:
		if not await path([Vector2(68,61.5),Vector2(65,59.8),Vector2(61.5,59.8)]):return
	if not await path([Vector2(31.75,61.5),Vector2(27,62)]):return
	check(absf(pos().y) < 0.1,"truss +24 m")
	if not await path([Vector2(26.5,55),Vector2(26.5,6),Vector2(16.7,5)]):return
	if not await interact(Vector3(14.8,0.95,5),"Поставить"):return
	check(not actor.is_holding_something and scene.order.state == "intake","single transfer")
	if not await path([Vector2(40,5),Vector2(40,-7)]):return
	check(actor.is_on_floor() and absf(pos().y)<0.1,"walk through to live bridge")
	await wait_ticks(500)
	check(scene.order.state == "done","intake completed off camera")
	check(scene.order.events.has("runner") and scene.order.events.has("watch"),"courier and pump encounters")

func cross_x(x: float, left := false) -> bool:
	for i in 360:
		if (pos().x <= x if left else pos().x >= x): return true
		await wait_ticks(1)
	return check(false,"cross x="+str(x))

func jump() -> void:
	Input.action_press("jump")
	await wait_ticks(4)
	Input.action_release("jump")

func fast_cowl() -> bool:
	if not await path([Vector2(-7,68.5)]): return false
	face(Vector3.RIGHT)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	if not await cross_x(-1.8):return false
	Input.action_press("crouch")
	if not await cross_x(6.8):return false
	Input.action_release("crouch")
	if not await cross_x(21.8):return false
	await jump()
	if not await cross_x(27.2):return false
	await jump()
	if not await cross_x(33.1):return false
	Input.action_press("crouch")
	if not await cross_x(37):return false
	Input.action_release("crouch")
	if not await cross_x(46):return false
	await stop()
	return check(states.has(ParkourMotor.S.SLIDE) and states.has(ParkourMotor.S.VAULT),"slide / vault / jump")

func fast_seam() -> bool:
	if not await path([Vector2(53,66.75)]):return false
	face(Vector3.RIGHT)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	if not await cross_x(60.7):return false
	await jump()
	if not await cross_x(65.8):return false
	if not check(actor.parkour.state == ParkourMotor.S.WALLRUN,"wall run at compensation joint"):return false
	face(Vector3(1,0,0.65))
	await jump()
	await wait_ticks(37)
	face(Vector3.RIGHT)
	await wait_ticks(18)
	await stop()
	return check(pos().x > 68 and absf(pos().y+42)<0.1,"wall kick and cowl landing")

# Enter via the lower collector, catch the cowl with the parcel, turn and
# kick back to the balcony. Reach the main route again without a warp.
func ledge_seam() -> bool:
	if not await path([Vector2(60.5,68.5),Vector2(60.5,77.5),Vector2(64,77.5),
			Vector2(64,68.34),Vector2(69,68.34)]): return false
	if not check(actor.is_on_floor() and absf(pos().y+44)<0.1,"collector under cowl"): return false
	face(Vector3.BACK)
	Input.action_press("jump")
	await wait_ticks(46)
	Input.action_release("jump")
	await wait_ticks(26)
	if not check(actor.parkour.state == ParkourMotor.S.LEDGE_HANG,"cowl ledge catch"): return false
	face(Vector3.FORWARD)
	await jump()
	await wait_ticks(65)
	if not check(actor.is_on_floor() and absf(pos().y+43.25)<0.1 and pos().z<67.6,"kick back to balcony"): return false
	face(Vector3.BACK)
	Input.action_press("move_forward")
	Input.action_press("jump")
	await wait_ticks(35)
	Input.action_release("jump")
	await wait_ticks(22)
	await stop()
	return check(actor.is_on_floor() and absf(pos().y+42)<0.1 and actor.is_holding_something,"rejoin cowl with parcel")

# Above the pump, turn on the climb and kick back onto the first truss landing.
func fast_wall() -> bool:
	if not await path([Vector2(111.65,56.5),Vector2(111.65,61.65)]):return false
	face(Vector3.RIGHT)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	if not await cross_x(112.21):return false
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
	await jump()
	await wait_ticks(12)
	await stop()
	await wait_ticks(50)
	return check(actor.is_on_floor() and absf(pos().y+21.8)<0.1 and pos().x<110.5 and actor.is_holding_something,"180 turn and kick to truss with parcel")
