extends SceneTree
## Actual input and PlayerCourier scene, no mocked floor or state changes.
## godot --headless --fixed-fps 60 --path . -s tools/VerifyCourierFlow.gd
const S := ParkourMotor.S
var world := Node3D.new()
var player:CharacterBody3D
var motor:ParkourMotor
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func ticks(count:int) -> void:
	for i in count: await physics_frame

func check(ok:bool,message:String) -> void:
	if not ok:
		errors += 1
		push_error(message)

func box(center:Vector3,size:Vector3) -> StaticBody3D:
	var floor_body := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	hit.shape = shape
	floor_body.add_child(hit)
	world.add_child(floor_body)
	floor_body.position = center
	return floor_body

func release() -> void:
	for action in ["move_forward","move_back","move_right","jump","sprint","crouch","parkour_turn_180"]:
		Input.action_release(action)

func start(at:=Vector3.ZERO, frames:=72) -> void:
	release()
	player.global_position = at+Vector3.UP*0.03
	player.rotation.y = 0.0
	player._reset_after_warp()
	await ticks(6)
	check(player.is_on_floor(),"Test start unsupported")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await ticks(frames)

func tap(action:String) -> void:
	Input.action_press(action)
	await ticks(2)
	Input.action_release(action)

# Exercise the actual FPS mount with a known head animation even in the
# source-only checkout. Compare the rendered direction, not camera.rotation.
func test_head_pitch() -> void:
	var view = load("res://player/CourierAvatar.gd").new()
	view.courier = player
	view._holder = Node3D.new()
	player.add_child(view._holder)
	view._mesh_root = Node3D.new()
	view._holder.add_child(view._mesh_root)
	var rig := Skeleton3D.new()
	view._mesh_root.add_child(rig)
	view._skeleton = rig
	view._head_bone = rig.add_bone("Head")
	rig.set_bone_pose_position(0,Vector3.UP*1.62)
	var mount := Node3D.new()
	player.add_child(mount)
	var cam := Camera3D.new()
	mount.add_child(cam)
	view._camera = cam
	var error := 0.0
	for tick in 72:
		var pitch := 0.0 if tick<24 else (0.31 if tick<48 else -0.18)
		cam.rotation.x = pitch
		rig.set_bone_pose_rotation(0,Quaternion(Vector3.RIGHT,0.4 if tick<36 else -0.4))
		view._update_pov(1.0/60.0,motor)
		error = maxf(error,absf(asin(-cam.global_basis.z.y)-pitch))
	print("Animated head, max pitch error (deg)=",rad_to_deg(error))
	check(error<0.0001,"Animated head overrode mouse pitch")
	view._holder.free()
	mount.free()
	view.free()

func run() -> void:
	root.add_child(world)
	box(Vector3(0,-0.5,20),Vector3(150,1,100))
	box(Vector3(40,1.66,-8),Vector3(6,0.68,5))
	player = load("res://player/PlayerCourier.tscn").instantiate()
	world.add_child(player)
	await ticks(6)
	var gm := root.get_node("GameManager")
	if gm.is_dialogue_open: gm.close_dialogue()
	motor = player.parkour
	await start(Vector3.ZERO,15)
	var quarter := motor.hspeed()
	await ticks(45)
	var second := motor.hspeed()
	test_head_pitch()
	Input.action_press("move_right")
	await ticks(36)
	var diagonal := motor.hspeed()
	release()
	var pos := player.position
	await ticks(24)
	var braking := player.position.distance_to(pos)
	print("Sprint 250ms=%.2f 1s=%.2f diagonal=%.2f stop=%.2fm"%[quarter,second,diagonal,braking])
	check(quarter>4.7 and second>6.4 and diagonal>6.5 and diagonal<7.21,"Sprint ramp or diagonal speed")
	check(braking<1.05 and motor.hspeed()<0.01,"Ground stop")

	await start()
	await tap("jump")
	var apex := 0.0
	for i in 70:
		apex = maxf(apex,player.position.y)
		if player.is_on_floor(): break
		await physics_frame
	var speed := motor.hspeed()
	await ticks(6)
	print("Jump apex=%.2f landing=%.2f 100ms later=%.2f"%[apex,speed,motor.hspeed()])
	check(apex>1.16 and apex<1.32 and speed>6.5 and motor.hspeed()>6.5,"Running landing lost momentum")

	await start()
	await tap("jump")
	Input.action_press("move_right")
	await ticks(14)
	print("Air lateral=%.2f"%player.velocity.x)
	check(player.velocity.x>0.95 and motor.hspeed()<9.5,"Air correction")
	Input.action_release("move_right")
	await ticks(26)
	await tap("jump")
	await ticks(12)
	check(player.velocity.y>3 and motor.state==S.AIR,"Early press lost at landing")
	await ticks(59)
	check(player.is_on_floor(),"Buffered jump repeated")

	for delay in [3,10]:
		await start(Vector3(0,0,-27),0)
		for i in 80:
			if motor.state==S.AIR: break
			await physics_frame
		check(not player.is_on_floor(),"Did not walk off lip")
		await ticks(delay)
		await tap("jump")
		check((player.velocity.y>4)==(delay==3),"Edge grace at "+str(delay))

	await start()
	Input.action_press("crouch")
	await ticks(14)
	var slide := motor.hspeed()
	Input.action_release("crouch")
	await ticks(2)
	print("Slide before release=%.2f exit=%.2f"%[slide,motor.hspeed()])
	check(motor.state==S.GROUND and motor.hspeed()>slide*0.85,"Slide exit lock or speed loss")
	await start()
	Input.action_press("crouch")
	await ticks(8)
	await tap("jump")
	check(motor.state==S.AIR and player.velocity.y>5 and not player.crouching,"Jump out of slide")
	await ticks(3)
	await tap("jump")
	check(player.velocity.y<5.6,"Double jump")

	await start()
	await tap("jump")
	await ticks(42)
	Input.action_press("crouch")
	for i in 16:
		if player.is_on_floor(): break
		await physics_frame
	print("Running jump to slide state=",motor.state," feet=",player.position.y," speed=",motor.hspeed())
	check(motor.state==S.SLIDE and absf(player.position.y)<0.05 and motor.hspeed()>6.5,"Running jump to slide")
	Input.action_press("move_right")
	await ticks(15)
	print("Slide horizontal=",player.velocity.x," eye=",motor.eye_height)
	check(player.velocity.x>0.95 and motor.eye_height<1.2,"Slide steering or eye height")
	Input.action_release("move_right")
	await tap("jump")
	check(motor.state==S.AIR and player.velocity.y>5.0,"Jump-slide-jump chain")
	await ticks(60)
	check(motor.state==S.GROUND and player.crouching,"Held crouch must not trigger another slide")

	await start()
	await tap("jump")
	await ticks(10)
	Input.action_press("crouch")
	await ticks(45)
	check(motor.state==S.GROUND and player.crouching,"An early leg tuck became a slide")

	await start(Vector3(40,0,0),48)
	Input.action_press("crouch")
	for i in 80:
		if player.position.z < -6.5: break
		await physics_frame
	await tap("jump")
	await ticks(12)
	check(motor.state==S.SLIDE and player.position.y<0.05 and motor.cap_height<1.32,"Jump under low duct")
	for i in 80:
		if player.position.z < -10.62: break
		await physics_frame
	await tap("jump")
	await ticks(9)
	check(motor.state==S.AIR and player.velocity.y>2.0,"Tap near duct exit lost")
	# No second impulse without a wall. An ordinary air turn still works.
	await start()
	await tap("jump")
	await ticks(7)
	Input.action_press("jump")
	await tap("parkour_turn_180")
	Input.action_release("jump")
	await ticks(18)
	check(motor.state==S.AIR and player.velocity.y<0 and motor.fwd().z>0.99,"Midair kick without a wall")

	# Losing the supporting face while turning must cancel the queued kick.
	var panel := box(Vector3(30,5,-10),Vector3(6,10,4))
	await start(Vector3(30,0,0),48)
	Input.action_press("jump")
	for i in 36:
		if motor.state==S.WALLCLIMB: break
		await physics_frame
	await tap("parkour_turn_180")
	check(motor.walls.kick_queued,"Wall chord was not queued")
	panel.queue_free()
	await ticks(12)
	check(motor.state==S.AIR and not motor.walls.kick_queued and player.velocity.z<1.0,"Kick survived missing support")

	# A chord must finish looking away from the side wall even after takeoff.
	for side:float in [-1.0,1.0]:
		var lane := 16.0*side
		box(Vector3(lane+1.2*side,4,-8),Vector3(1,8,20))
		await start(Vector3(lane,0,0),48)
		Input.action_press("jump")
		await ticks(7)
		check(motor.state==S.WALLRUN,"Missed side wall")
		await tap("parkour_turn_180")
		Input.action_release("jump")
		await ticks(10)
		check(motor.state==S.AIR and player.velocity.x*side < -4.0 and motor.fwd().x*side < -0.98,"Side kick facing the wall")

	# Early jump during Q at a hanging ledge must leave the wall, not mantle.
	box(Vector3(-28,1.66,-10),Vector3(8,3.32,4))
	await start(Vector3(-28,0,0),48)
	await tap("jump")
	for i in 55:
		if motor.state==S.LEDGE_HANG: break
		await physics_frame
	Input.action_release("move_forward")
	await ticks(18)
	check(motor.state==S.LEDGE_HANG,"Did not catch test ledge")
	Input.action_press("parkour_turn_180")
	await tap("jump")
	Input.action_release("parkour_turn_180")
	await ticks(19)
	print("Ledge turn state=",motor.state," velocity=",player.velocity)
	check(motor.state==S.AIR and player.velocity.z>4 and player.velocity.y>2,"Q+jump became a pull-up")
	release()
	world.queue_free()
	await ticks(3)
	print("Courier flow errors=",errors)
	quit(1 if errors else 0)
