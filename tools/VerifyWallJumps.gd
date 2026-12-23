extends "res://tools/VerifyCourierFlow.gd"
## Real controller, real walls. No velocity or pose writes between takeoff and landing.
## godot --headless --fixed-fps 60 --path . -s tools/VerifyWallJumps.gd

const TURN := "parkour_turn_180"
var panels: Array[StaticBody3D] = []

func shaft(gap: float, top := 0.0) -> void:
	for panel in panels:
		panel.free()
	panels.clear()
	for sign_z:float in [-1.0,1.0]:
		if sign_z>0 and top>0:
			panels.append(box(Vector3(0,top/2,gap/2+2),Vector3(3,top,4)))
		else:
			panels.append(box(Vector3(0,12,sign_z*(gap/2+0.08)),Vector3(1,24,0.16)))

func launch(gap: float, top := 0.0, shared_body := false) -> bool:
	shaft(gap,top)
	# Match city chunks where both faces share one static body.
	if shared_body:
		panels[1].get_child(0).reparent(panels[0])
		panels.pop_back().free()
	# Let physics register the new shapes before resetting the player.
	await ticks(2)
	await start(Vector3(0,0,0.64-gap/2),0)
	Input.action_press("jump")
	for i in 26:
		if motor.state==S.WALLCLIMB: break
		await ticks(1)
	if motor.state!=S.WALLCLIMB:
		return false
	await ticks(3)
	await tap(TURN)
	for i in 20:
		if motor.state==S.AIR and player.velocity.z>4: return true
		await ticks(1)
	return false

func series(gap: float, hold: bool, late: bool, shared_body := false) -> void:
	if not await launch(gap,0.0,shared_body):
		check(false,"Failed initial takeoff, gap="+str(gap))
		return
	var key := TURN if hold else "jump"
	if not hold: release()
	var initial_y := player.position.y
	var direction := 1.0
	var count := 1
	var requested := false
	var waiting := 0
	var touched := false
	var initial_look := motor.fwd()
	for frame in 300:
		var clearance := gap/2-direction*player.position.z-motor.cap.radius
		if late and touched: waiting+=1
		if not requested and (waiting>=6 if late else clearance<0.44):
			Input.action_press(key)
			requested=true
		else: Input.action_release(key)
		await ticks(1)
		if player.is_on_wall() and player.get_wall_normal().z * direction < -0.9: touched=true
		if player.velocity.z*direction < -3.0 and player.velocity.y>2.0:
			check(requested and touched,"Rebounded before touching the opposite panel")
			check(motor.fwd().dot(initial_look)>0.99,"Forced camera turn during a chain")
			direction *= -1.0
			touched=false
			requested=false
			waiting=0
			count+=1
			if count==6: break
		if player.is_on_floor(): break
	release()
	var rise := player.position.y-initial_y
	print("gap=%.2f key=%s late=%s kicks=%d rise=%.2fm"%[gap,key,late,count,rise])
	check(count==6 and rise>2.0,"Wall jump series broke at "+str(count))

func climb_out() -> void:
	var top := 7.6
	check(await launch(2.4,top),"Missed first panel on exit route")
	release()
	for side:float in [1,-1]:
		for i in 40:
			if player.position.z*side > 0.47: break
			await ticks(1)
		await tap("jump")
		await ticks(6)
		check(player.velocity.z*side< -3,"No rebound on exit route")
	Input.action_press("move_forward")
	var caught := false
	for i in 160:
		if motor.state in [S.LEDGE_HANG,S.VAULT,S.LEDGE_PULLUP]: caught=true
		if player.is_on_floor(): break
		await ticks(1)
	release()
	print("Upper exit ",player.position," state=",motor.state)
	check(caught and player.is_on_floor() and absf(player.position.y-top)<0.06,"No exit onto upper landing")

func side_run() -> void:
	for panel in panels: panel.free()
	panels.clear()
	for side:float in [-1,1]:
		panels.append(box(Vector3(side*1.05,10,0),Vector3(0.2,20,64)))
	await start(Vector3(-0.32,0,10),48)
	Input.action_press("jump")
	await ticks(7)
	Input.action_release("jump")
	await ticks(2)
	check(motor.state==S.WALLRUN,"Missed side wall")
	await tap("jump")
	for side:float in [1,-1,1]:
		for i in 50:
			if player.position.x*side>0.31: break
			await ticks(1)
		await tap("jump")
		await ticks(6)
		check(player.velocity.x*side < -3 and player.velocity.z< -3,"Lost lateral kick or stride")
	print("Side run ",player.position," velocity=",player.velocity)
	release()

func no_free_jump() -> void:
	check(await launch(1.5),"Missed initial wall for hold test")
	await ticks(29)
	check(player.velocity.y<2 and motor.state==S.AIR,"Held input launched another jump")
	await ticks(64)
	check(player.is_on_floor() and not motor.wall_jumps.active,"Chain survived landing")
	for unload in [true,false]:
		check(await launch(2.3),"Missed initial wall for support test")
		release()
		for i in 34:
			if player.is_on_wall() and player.get_wall_normal().z< -0.9: break
			await ticks(1)
		check(player.is_on_wall(),"Did not reach opposite wall")
		if unload: panels.pop_back().free()
		else: await ticks(14)
		await tap("jump")
		await ticks(3)
		check(player.velocity.z>=0 and motor.state==S.AIR,"Unloaded or expired surface gave a jump")
	check(await launch(3.7),"Missed initial wall for expiry test")
	release()
	await ticks(2)
	await tap("jump")
	await ticks(35)
	check(player.velocity.z>=0 and player.velocity.y<0,"Stale press fired on contact")

func run() -> void:
	root.add_child(world)
	box(Vector3(0,-0.5,0),Vector3(80,1,80))
	player = load("res://player/PlayerCourier.tscn").instantiate()
	world.add_child(player)
	await ticks(6)
	var gm := root.get_node("GameManager")
	if gm.is_dialogue_open: gm.close_dialogue()
	motor = player.parkour
	await series(1.2,false,true)
	await series(1.5,false,false)
	await series(1.5,true,true)
	await series(2.4,true,false,true)
	await series(3.7,false,true)
	await side_run()
	await climb_out()
	await no_free_jump()
	release()
	world.queue_free()
	await ticks(3)
	print("Wall jump errors=",errors)
	quit(1 if errors else 0)
