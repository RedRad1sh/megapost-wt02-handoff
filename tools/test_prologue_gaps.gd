extends SceneTree
## Counterexamples to the old all-walk route. Independent attempts place the
## courier at a run-up. The continuous route lives in test_prologue_v3.gd.
const Plan := preload("res://world/prologue_v3/QuarterPlan.gd")
var world := Node3D.new()
var actor: CharacterBody3D
var q: Node3D
var failures := 0
var seen := {}

func _initialize() -> void:
	run.call_deferred()

func pos() -> Vector3:
	return q.to_local(actor.global_position)

func check(ok: bool, label: String) -> void:
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ",label,"  ",pos())

func ticks(count: int) -> void:
	for i in count:
		await physics_frame
		seen[actor.parkour.state] = true

func release() -> void:
	for key in ["move_forward","sprint","jump","parkour_turn_180"]:
		Input.action_release(key)

func start(point: Vector3, direction: Vector3, sprint := false) -> void:
	release()
	actor.position = q.to_global(point+Vector3.UP*0.04)
	actor._reset_after_warp()
	var d: Vector3 = q.global_basis*direction
	actor.rotation.y = atan2(-d.x,-d.z)
	actor.parkour.set_yaw(actor.rotation.y)
	await ticks(10)
	check(actor.is_on_floor() and actor.is_holding_something,"supported start with parcel")
	seen.clear()
	if sprint: Input.action_press("sprint")
	Input.action_press("move_forward")

# Use the real pump approach with a parcel. Only inputs vary between attempts.
func pump_kick(mode: String) -> void:
	await start(Vector3(110.2,-24,61.5),Vector3.RIGHT,true)
	for i in 45:
		if pos().x>=112.21: break
		await ticks(1)
	Input.action_press("jump")
	if mode=="approach":
		await ticks(9)
		Input.action_press("parkour_turn_180")
		await ticks(2)
		Input.action_release("parkour_turn_180")
		Input.action_release("jump")
	for i in 25:
		if actor.parkour.state==ParkourMotor.S.WALLCLIMB: break
		await ticks(1)
	check(actor.parkour.state==ParkourMotor.S.WALLCLIMB,"entered climb " + mode)
	if mode!="hold": Input.action_release("jump")
	await ticks(2)
	if mode=="jump_first":
		Input.action_press("jump")
		await ticks(2)
		Input.action_release("jump")
		await ticks(3)
	if mode=="apex": await ticks(29)
	if mode!="approach": Input.action_press("parkour_turn_180")
	if mode in ["together","apex"]: Input.action_press("jump")
	await ticks(2)
	Input.action_release("parkour_turn_180")
	Input.action_release("jump")
	if mode=="late":
		await ticks(30)
		Input.action_press("jump")
		await ticks(2)
		Input.action_release("jump")
	var launched := false
	for i in 42:
		if actor.parkour.state==ParkourMotor.S.AIR and actor.velocity.y>8.0:
			launched=true
			break
		await ticks(1)
	if mode=="turn_only":
		check(not launched and pos().x>113,"Q alone cannot kick")
		return
	check(launched and actor.parkour.fwd().dot(q.global_basis*Vector3.LEFT)>0.99,"outward kick " + mode)
	await ticks(55)
	release()
	await ticks(50)
	check(actor.is_on_floor() and absf(pos().y+19.85)<0.1 and pos().x<110.5 and actor.is_holding_something,"truss landing " + mode)

func attempts() -> void:
	# The former outside line ran past the low barrier at z=70.15.
	await start(Vector3(19,-42,70.15),Vector3.RIGHT)
	await ticks(145)
	check(pos().x<23 and actor.is_on_floor(),"cannot walk around sorting rim")
	await start(Vector3(25,-42,70.15),Vector3.RIGHT)
	await ticks(180)
	check(pos().x<32.3 and absf(pos().y+44.15)<0.1,"old ramp ends in pan")

	# Try centre and both sides, even granting full sprint at the start.
	for z in [67.65,68.6,69.7]:
		await start(Vector3(42,-42,z),Vector3.RIGHT,true)
		actor.parkour.sprint_timer = 8.0
		for frame in 250:
			if pos().x>=59.92:break
			await ticks(1)
		check(actor.is_on_floor() and pos().x>=59.92 and actor.parkour.hspeed()>7.1,"full sprint to lip")
		Input.action_press("jump")
		await ticks(4)
		Input.action_release("jump")
		await ticks(69)
		release()
		check(not seen.has(ParkourMotor.S.WALLRUN) and pos().y < -45.5,"straight jump misses cowl")
	await start(Vector3(68,-46.1,67),Vector3.RIGHT,true)
	Input.action_press("jump")
	await ticks(64)
	check(pos().y < -45.5 and not seen.has(ParkourMotor.S.LEDGE_HANG),"cannot climb balcony from drain")

	# No remaining console to walk up, no mantle from below the cantilever.
	await start(Vector3(110.2,-24,56.5),Vector3.BACK)
	await ticks(90)
	check(absf(pos().y+24)<0.1 and pos().z>60,"old pump ramp stays at lower level")
	await start(Vector3(114.3,-24,61.5),Vector3.LEFT,true)
	await ticks(29)
	Input.action_press("jump")
	await ticks(50)
	check(pos().y < -22 and not seen.has(ParkourMotor.S.LEDGE_HANG),"jump toward lip alone is short")
	await start(Vector3(110.2,-24,61.5),Vector3.RIGHT,true)
	await ticks(28)
	Input.action_press("jump")
	await ticks(80)
	check(seen.has(ParkourMotor.S.WALLCLIMB) and pos().x>113 and pos().y < -22,"climb without turn and kick drops back")
	for mode in ["together","hold","jump_first","approach","late","apex","turn_only"]:
		await pump_kick(mode)
	# No invisible deck left in the expansion joint. The two old straight
	# lines must terminate on solid faces, including on mirrored sites.
	await start(Vector3(68,-10.4,61.5),Vector3.LEFT)
	await ticks(148)
	check(pos().y < -15,"walking off bearing drops below both routes")
	await start(Vector3(51,-7.12,61.5),Vector3.LEFT)
	await ticks(126)
	check(pos().x>47.75 and actor.is_on_floor(),"must go around exhaust")
	await start(Vector3(26.5,0,46.6),Vector3.FORWARD)
	await ticks(191)
	check(pos().z>38.4 and actor.is_on_floor(),"old duct blocked by riser")
	release()

func run() -> void:
	root.add_child(world)
	actor = load("res://player/PlayerCourier.tscn").instantiate()
	actor.set_script(load("res://world/prologue_v3/Courier884.gd"))
	world.add_child(actor)
	var order := preload("res://world/prologue_v3/Order.gd").new()
	world.add_child(order)
	order.setup(actor,"gap_probe","",false)
	order.take()
	for mirror in [false,true]:
		q = load("res://world/prologue_v3/Quarter.gd").new()
		q.build(Plan.select_site(int(mirror),mirror))
		world.add_child(q)
		print("mirror=",mirror)
		await attempts()
		q.free()
	print("GAPS failures=",failures)
	world.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures else 0)
