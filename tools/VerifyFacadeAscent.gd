extends "res://tools/VerifyCourierSpans.gd"
const A=Build.Ascent
const Job=preload("res://world/city/ChunkJob.gd")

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
	for i in 2200:
		await ticks(1)
		var at:=local_pos()
		high=maxf(high,at.y)
		if motor.state==S.LEDGE_HANG:grips[snappedf(motor.walls.ledge_lip.y,0.01)]=true
		if player.is_on_floor() and i>40:break
		if i>85 and motor.state==S.LEDGE_HANG and not motor.walls.transfer_active and i%180==0:print("at ",at," lip=",motor.walls.ledge_lip)
	release()
	print("climb ",site.entry," lane=",lane," height=",site.h," reached=",local_pos()," top=",high," holds=",grips.size()," state=",motor.state)
	check(grips.size()>3 and absf(local_pos().y-site.h)<0.1 and player.is_on_floor(),"Did not mount crown")
	if site.tall and player.is_on_floor() and local_pos().y>3:
		await reach(signf(lane)*5.4,2.54,false)
		await reach(signf(lane)*5.4,6.7,false)
		release()
		await ticks(8)
		check(player.is_on_floor() and absf(local_pos().y-site.h)<0.1,"Could not reach original gallery")

func run() -> void:
	root.add_child(world)
	player=load("res://player/PlayerCourier.tscn").instantiate()
	world.add_child(player)
	await ticks(6)
	var gm=root.get_node("GameManager")
	if gm.is_dialogue_open:gm.close_dialogue()
	motor=player.parkour
	for key in [Vector2i.ZERO,Vector2i(-1,2)]:
		await install_city(key)
		for site:Dictionary in A.routes(key):
			if site.t!=0:continue
			await ascent(site,-1.91)
			if site.tall:await ascent(site,1.91)
	release()
	world.queue_free()
	await ticks(3)
	print("Ascent errors=",errors)
	quit(1 if errors else 0)
