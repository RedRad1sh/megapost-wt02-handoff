extends "res://tools/VerifyCourierFlow.gd"
## godot --headless --fixed-fps 60 --path . -s tools/VerifyCourierSpans.gd
const Links=preload("res://world/city/CourierLinks.gd")
const Span=Links.Span
const Parts=preload("res://world/city/CityParts.gd")
const Build=preload("res://world/city/CityBuild.gd")
const Plan=preload("res://world/prologue_v3/QuarterPlan.gd")
var q:Dictionary
var terrain:Node3D
var states:Dictionary

func local_pos() -> Vector3:
	var off:Vector3=player.global_position-q.origin
	return Vector3(off.dot(q.x),off.y,off.dot(q.z))

func face(dir:Vector3) -> void:
	var yaw:=atan2(-dir.x,-dir.z)
	player.rotation.y=yaw
	motor.set_yaw(yaw)

func reach(x:float,z:float,sprint:=true) -> bool:
	for frame in 1050:
		var p:=local_pos()
		var d:=Vector2(x-p.x,z-p.z)
		if d.length()<0.23: return true
		if p.y<minf(0,q.rise)-10:break
		if motor.state!=S.WALLRUN: face(q.x*d.x+q.z*d.y)
		if sprint: Input.action_press("sprint")
		else: Input.action_release("sprint")
		Input.action_press("move_forward")
		await ticks(1)
		states[motor.state]=true
	check(false,"Missed "+str(Vector2(x,z))+" at "+str(local_pos())+" state="+str(motor.state))
	release()
	return false

func reset_route(x:float,y:float,z:float) -> void:
	release()
	player.global_position=q.origin+q.x*x+Vector3.UP*(y+0.04)+q.z*z
	player._reset_after_warp()
	await ticks(8)
	states={}
	check(player.is_on_floor(),"No approach floor at "+str(local_pos()))

func bypass(reverse:bool) -> void:
	var m:float=q.mid
	var z:float=-10.5-float((int(q.roll)>>5)%4)
	var end:float=q.length
	var inset:=2.0 if q.has("flank") else -2.0
	var sx:=end-inset if reverse else inset
	var dx:float=-1 if reverse else 1
	await reset_route(sx,q.rise if reverse else 0.0,0)
	for pt in [Vector2(m-11*dx,0),Vector2(m-11*dx,z),Vector2(m+11*dx,z),Vector2(m+11*dx,0),Vector2(end-sx,0)]:
		if not await reach(pt.x,pt.y):return
	release()
	await ticks(16)
	check(player.is_on_floor() and absf(local_pos().y-(0.0 if reverse else q.rise))<0.1,"Bad bypass landing")
	print("WALK reverse=",reverse," cut=",q.cut," end=",local_pos())

func direct() -> void:
	var m:float=q.mid
	await reset_route(1 if q.has("flank") else -2,0,0)
	if not await reach(m-q.gap/2-0.88,0):return
	Input.action_press("jump")
	if not await reach(m+12,0):return
	Input.action_release("jump")
	if q.cut==Span.Cut.WALL:check(states.has(S.WALLRUN),"Missed wallrun")
	if not await reach(q.length+2,0):return
	release()
	await ticks(12)
	check(player.is_on_floor() and absf(local_pos().y-q.rise)<0.12,"Unconnected exit "+str(local_pos()))
	print("DIRECT ",q.dest," end=",local_pos()," states=",states.keys())

func shaft() -> void:
	var m:float=q.mid
	if q.has("flank"):
		await reset_route(m-10,q.low,0)
	else:
		await reset_route(-2,0,0)
		if not await reach(m-10,0):return
	if not await reach(m,0,false):return
	if not await reach(m,4.8,false):return
	release()
	await ticks(14)
	face(q.x)
	Input.action_press("move_forward")
	Input.action_press("jump")
	for i in 30:
		if motor.state==S.WALLCLIMB:break
		await ticks(1)
	check(motor.state==S.WALLCLIMB,"First web "+str(local_pos()))
	await ticks(3)
	await tap("parkour_turn_180")
	for i in 22:
		if motor.state==S.AIR and player.velocity.dot(q.x)<-4:break
		await ticks(1)
	release()
	for side in [-1,1]:
		for i in 40:
			if (local_pos().x-m)*side > 0.47: break
			await ticks(1)
		await tap("jump")
		await ticks(6)
		check(player.velocity.dot(q.x)*side < -3,"No rebound on web "+str(side))
	face(q.x)
	Input.action_press("move_forward")
	for i in 160:
		if player.is_on_floor(): break
		await ticks(1)
	release()
	print("CLIMB ",local_pos()," high=",q.high," state=",motor.state)
	check(player.is_on_floor() and absf(local_pos().y-q.high)<0.10,"Missed shaft lip")
	if not q.has("flank"):
		if not await reach(m+5,0,false):return
		if not await reach(q.length+2,0):return
		release()
		await ticks(12)
		check(player.is_on_floor() and absf(local_pos().y-q.rise)<0.12,"Shaft exit gate")

func install(site:Dictionary) -> void:
	if terrain: terrain.free()
	terrain=Node3D.new()
	var solids:=[]
	var parts:=Parts.new()
	q=site.courier_route
	Build.walk(parts,solids,terrain,site.a,site.t,site)
	if not q.has("flank"):
		Build.walk(parts,solids,terrain,Vector2i(q.dest.x,q.dest.z),q.dest.y,site)
	terrain.add_child(Build.solids_body(solids,Vector3.ZERO))
	world.add_child(terrain)
	await ticks(3)

func run() -> void:
	root.add_child(world)
	player=load("res://player/PlayerCourier.tscn").instantiate()
	world.add_child(player)
	await ticks(6)
	var gm=root.get_node("GameManager")
	if gm.is_dialogue_open:gm.close_dialogue()
	motor=player.parkour
	await install(Plan.select_site(0,false))
	await direct()
	await bypass(false)
	await bypass(true)
	await install(Plan.select_site(1,true))
	await shaft()
	await bypass(false)
	await bypass(true)
	release()
	world.queue_free()
	await ticks(3)
	print("Span errors=",errors)
	quit(1 if errors else 0)
