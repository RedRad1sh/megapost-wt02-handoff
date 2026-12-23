extends "res://tools/VerifyCourierSpans.gd"
const A=Build.Ascent
const Job=preload("res://world/city/ChunkJob.gd")

func release() -> void:
	super.release()
	Input.action_release("move_left")

func install_city(k:Vector2i) -> void:
	if terrain:terrain.free()
	terrain=Node3D.new()
	world.add_child(terrain)
	var w:=Build.C.CHUNK_LOTS
	var chunk:=Vector3i(floori(float(k.x)/w),0,floori(float(k.y)/w))
	for kind in [Job.Kind.MASS_NEAR,Job.Kind.WALK]:
		var job:=Job.new(kind,chunk)
		while not job.step(Time.get_ticks_usec()+100000):pass
		terrain.add_child(job.finish())
	await ticks(5)

func ascent(site:Dictionary,lane:float) -> void:
	q={"origin":site.base,"x":site.a,"z":site.n,"rise":site.h}
	await reset_route(lane,0,A.FRONT+1.9)
	face(-site.n)
	Input.action_press("move_forward")
	Input.action_press("jump")
	await ticks(3)
	Input.action_release("jump")
	var high:=0.0
	var grips:={}
	var advanced:=0
	for i in 2800:
		await ticks(1)
		var at:=local_pos()
		if at.y>high:
			advanced=i
			high=at.y
		if i-advanced>150:break
		if motor.state==S.LEDGE_HANG:grips[snappedf(motor.walls.ledge_lip.y,0.01)]=true
		if player.is_on_floor() and i>40:break

	release()
	print("climb ",site.entry," lane=",lane," height=",site.h," reached=",local_pos()," top=",high," holds=",grips.size()," state=",motor.state)
	check(grips.size()>3 and absf(local_pos().y-site.h)<0.1 and player.is_on_floor(),"Did not mount crown")
	if site.tall and player.is_on_floor() and local_pos().y>3:
		await reach(signf(lane)*5.4,2.54,false)
		await reach(signf(lane)*5.4,6.7,false)
		release()
		await ticks(8)
		check(player.is_on_floor() and absf(local_pos().y-site.h)<0.1,"Could not reach original gallery")

func branch(site:Dictionary) -> void:
	q={"origin":site.base,"x":site.a,"z":site.n,"rise":site.h}
	var bay:=A.new()
	bay.site=site
	var rows:=ceili((site.h-2.42)/1.37)
	var goal:=bay.level(mini(5,rows-2),rows)
	await reset_route(site.dir*3.32,0,A.FRONT+1.9)
	face(-site.n)
	Input.action_press("move_forward")
	Input.action_press("jump")
	await ticks(3)
	Input.action_release("jump")
	for i in 390:
		if motor.state==S.LEDGE_HANG and motor.walls.ledge_lip.y-site.base.y>goal-0.1:break
		await ticks(1)
	release()
	await ticks(2)
	var side:= "move_right" if motor.right().dot(site.a)*site.dir>0 else "move_left"
	Input.action_press(side)
	await tap("jump")
	check(motor.state==S.LEDGE_LEAP,"Missed branch takeoff "+str(local_pos()))
	release()
	await ticks(59)
	check(motor.state==S.LEDGE_HANG and absf(local_pos().x)>5.55,"Missed side catch "+str(local_pos()))
	Input.action_press("move_forward")
	for i in 85:
		if player.is_on_floor():break
		await ticks(1)
	release()
	print("BRANCH ",local_pos()," roof=",goal+0.16)
	check(player.is_on_floor() and absf(local_pos().y-goal-0.16)<0.10,"Missed service roof")

func around(site:Dictionary) -> void:
	q={"origin":site.base,"x":site.a,"z":site.n,"rise":site.h}
	await reset_route(3.45,0,A.FRONT+1.9)
	face(-site.n)
	Input.action_press("move_forward")
	Input.action_press("jump")
	for i in 70:
		await ticks(1)
		if motor.state==S.LEDGE_HANG:break
	release()
	await ticks(35)
	check(motor.state==S.LEDGE_HANG,"Held jump missed")
	if motor.state!=S.LEDGE_HANG:return
	var right:bool=motor.right().dot(site.a)>0
	Input.action_press("move_right" if right else "move_left")
	for i in 125:
		await ticks(1)
		if motor.walls.ledge_normal.dot(site.a)>0.97:break
	release()
	check(motor.walls.ledge_normal.dot(site.a)>0.97 and motor.fwd().dot(site.a)<-0.95,"Corner "+str(local_pos()))
	var h:=local_pos().y
	Input.action_press("move_forward")
	await ticks(55)
	release()
	await ticks(30)
	check(local_pos().y>h+1 and motor.state==S.LEDGE_HANG,"Side climb "+str(local_pos()))
	Input.action_press("move_left" if right else "move_right")
	for i in 120:
		await ticks(1)
		if motor.walls.ledge_normal.dot(site.n)>0.97:break
	release()
	print("RETURN ",local_pos()," facing=",motor.fwd())
	check(motor.walls.ledge_normal.dot(site.n)>0.97 and motor.state==S.LEDGE_HANG,"Return")

func canopy() -> void:
	q={"origin":Vector3.ZERO,"x":Vector3.RIGHT,"z":Vector3.BACK,"rise":3.1}
	box(Vector3(0,-0.25,0),Vector3(9,0.5,10))
	box(Vector3(0,3.0,-1.5),Vector3(4,0.2,3))
	await reset_route(0,0,1.9)
	face(Vector3.FORWARD)
	Input.action_press("move_forward")
	await tap("jump")
	var caught:=false
	for i in 165:
		await ticks(1)
		if motor.state==S.LEDGE_HANG:caught=true
		if player.is_on_floor() and i>25:break
	release()
	print("CANOPY ",local_pos()," grip=",caught)
	check(caught and local_pos().y>3.0,"Thin unmarked canopy")

func run() -> void:
	root.add_child(world)
	player=load("res://player/PlayerCourier.tscn").instantiate()
	world.add_child(player)
	await ticks(6)
	var gm=root.get_node("GameManager")
	if gm.is_dialogue_open:gm.close_dialogue()
	motor=player.parkour
	await canopy()
	var keys:=[Vector2i.ZERO,Vector2i(-1,2)]
	var total:=0
	var tall:=0
	var towers:={}
	var wings:=0
	for x in range(-2,3):
		for z in range(-2,3):
			var k:=Vector2i(x,z)
			for site:Dictionary in A.routes(k):
				if site.t!=0:continue
				towers[k]=true
				total+=1
				if site.wing>0:wings+=1
				if site.tall:
					tall+=1
					if "all" in OS.get_cmdline_user_args() and k not in keys:keys.append(k)
	print("Central towers=",towers.size()," climbs=",total," tall=",tall," wings=",wings)
	for key:Vector2i in keys:
		await install_city(key)
		for site:Dictionary in A.routes(key):
			if site.t!=0:continue
			if site.tall:
				var chunks:=[]
				for child in terrain.get_children():chunks.append({"node":child})
				var guide:=preload("res://world/parkour/RouteWayfinding.gd").nearest(site.entry,chunks,true)
				check(guide.get("kind")==&"climb_bays" and guide.tall and absf(guide.rise-site.h)<0.1,"Wrong ascent guide")
				await around(site)
			if site.wing>0:await branch(site)
			await ascent(site,-1.91)
			if site.tall:await ascent(site,1.91)
	release()
	world.queue_free()
	await ticks(3)
	print("Ascent errors=",errors)
	quit(1 if errors else 0)
