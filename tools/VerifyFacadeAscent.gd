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

func begin(site:Dictionary,offset:=0.0) -> void:
	q={"origin":site.base,"x":site.a,"z":site.n,"rise":site.h}
	await reset_route(site.runs[0].x+offset,0,A.FRONT+1.9)
	face(-site.n)
	Input.action_press("move_forward")
	await tap("jump")

func strafe(dx:float) -> String:
	return "move_right" if motor.right().dot(q.x)*dx>0 else "move_left"

func across(x:float) -> bool:
	var side:=strafe(x-local_pos().x)
	Input.action_press(side)
	for frame in 530:
		if motor.state!=S.LEDGE_HANG:break
		if not motor.walls.shimmy_active and absf(local_pos().x-x)<0.32:
			release()
			return true
		await ticks(1)
	release()
	check(false,"Stuck travelling to "+str(x)+" at "+str(local_pos()))
	return false

func leap(dx:float) -> bool:
	Input.action_press(strafe(dx))
	await tap("jump")
	var airborne:bool=motor.state==S.LEDGE_LEAP
	release()
	await ticks(59)
	var ok:bool=airborne and motor.state==S.LEDGE_HANG
	check(ok,"Missed leap "+str(local_pos()))
	return ok

func climb_to(y:float) -> bool:
	Input.action_press("move_forward")
	for i in 485:
		await ticks(1)
		if motor.state==S.LEDGE_HANG and absf(motor.walls.ledge_lip.y-q.origin.y-y)<0.06:
			release()
			return true
	release()
	check(false,"Missed lip "+str(y)+" at "+str(local_pos()))
	return false

func ascent(site:Dictionary,offset:float) -> void:
	await begin(site,offset)
	var distance:=0.0
	var leaps:=0
	for run:Dictionary in site.runs:
		if not await climb_to(run.edges.back().x):return
		if run.to==run.x:break
		distance+=absf(run.x-run.to)
		if run.gap:
			if not await across(signf(run.x)*1.76):return
			if not await leap(run.to-run.x):return
			leaps+=1
		if not await across(run.to):return
	Input.action_press("move_forward")
	for frame in 160:
		await ticks(1)
		if player.is_on_floor():break
	release()
	print("climb ",site.entry," height=",site.h," lateral=",distance," gaps=",leaps," reached=",local_pos())
	check(distance>2.8 and absf(local_pos().y-site.h)<0.1 and player.is_on_floor(),"Did not mount crown")
	if site.tall and player.is_on_floor() and local_pos().y>3:
		check(leaps>0,"Missing split lintel")
		var side:=signf(local_pos().x)
		await reach(side*5.4,2.54,false)
		await reach(side*5.4,6.7,false)
		release()
		await ticks(8)
		check(player.is_on_floor() and absf(local_pos().y-site.h)<0.1,"Could not reach original gallery")

func branch(site:Dictionary) -> void:
	var goal:float=site.runs[0].edges.back().x
	await begin(site)
	if not await climb_to(goal):return
	if not await across(site.dir*3.32):return
	if not await leap(site.dir):return
	check(absf(local_pos().x)>5.55,"Missed service block")
	Input.action_press("move_forward")
	for i in 85:
		if player.is_on_floor():break
		await ticks(1)
	release()
	print("BRANCH ",local_pos()," roof=",goal+0.16)
	check(player.is_on_floor() and absf(local_pos().y-goal-0.16)<0.10,"Missed service roof")

func around(site:Dictionary) -> void:
	q={"origin":site.base,"x":site.a,"z":site.n,"rise":site.h}
	var direction:Vector3=-site.dir*site.a
	await reset_route(-site.dir*3.42,0,A.FRONT+1.9)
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
	var right:bool=motor.right().dot(direction)>0
	Input.action_press("move_right" if right else "move_left")
	for i in 125:
		await ticks(1)
		if motor.walls.ledge_normal.dot(direction)>0.97:break
	release()
	check(motor.walls.ledge_normal.dot(direction)>0.97 and motor.fwd().dot(direction)<-0.95,"Corner "+str(local_pos()))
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

func service_column(k:Vector2i) -> void:
	var g:=Build.FacadeGrips.at(k,0,Build.P.deck(k,0))
	if g.is_empty():return
	q={"origin":g.base,"x":g.along,"z":g.normal,"rise":3.90+0.06*g.variant}
	await reset_route(0,0,2.78)
	face(-g.normal)
	Input.action_press("move_forward")
	await tap("jump")
	for i in 290:
		await ticks(1)
		if i>30 and player.is_on_floor():break
	release()
	print("Service ",k," ",local_pos())
	check(player.is_on_floor() and absf(local_pos().y-q.rise)<0.10,"Missed service column")

# The climbable shapes must belong to the architecture and must not
# disappear from its far mesh. No extra hitboxes or painted rungs.
func check_envelope(key:Vector2i,site:Dictionary) -> void:
	var bodies:=[]
	var outline:={}
	for close in [false,true]:
		var mesh:=Build.Parts.new()
		var t:=A.Front.new(mesh,site.base,site.a,site.n,Build.P.lot(key).tint,close)
		t.bodies=bodies
		t.structural=true
		A.Shell.build(t,site.elevation,site.wing if site.apron==0 else 0.0,site.dir)
		for box:Array in mesh.boxes:
			var xf:=Build.Parts.draw_transform(box)
			outline[xf]=int(outline.get(xf,0))+1
			check(box[2].r!=Build.Parts.ROUTE_PAINT,"Training paint on plant")
		if not close:check(bodies.is_empty(),"Far mesh created climb solids")
	var found:=0
	for spec:Array in bodies:
		if spec[3]<=0:continue
		var xf:Transform3D=spec[1]
		xf.basis=Basis.from_scale(spec[0])
		check(outline.get(xf,0)==2,"Grip without matching near and far concrete "+str(key))
		found+=1
	var expected:=1 # crown
	if site.wing>0 and site.apron==0:expected+=1
	for run:Dictionary in site.runs:
		expected+=run.edges.size()+(1 if run.gap else 0)
	check(found==expected,"Unexpected solid count for "+str(key))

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
	var halls:=0
	for x in range(-2,3):
		for z in range(-2,3):
			var k:=Vector2i(x,z)
			for site:Dictionary in A.routes(k):
				if site.t!=0:continue
				check_envelope(k,site)
				towers[k]=true
				total+=1
				if site.apron>0:halls+=1
				elif site.wing>0:wings+=1
				if site.tall:tall+=1
				if "all" in OS.get_cmdline_user_args() and k not in keys:keys.append(k)
	print("Central towers=",towers.size()," climbs=",total," tall=",tall," wings=",wings," halls=",halls)
	check(tall>0 and halls>0 and wings>0,"Missing route family")
	for key:Vector2i in keys:
		await install_city(key)
		await service_column(key)
		for site:Dictionary in A.routes(key):
			if site.t!=0:continue
			if site.tall:
				var chunks:=[]
				for child in terrain.get_children():chunks.append({"node":child})
				var guide:=preload("res://world/parkour/RouteWayfinding.gd").nearest(site.entry,chunks,true)
				check(guide.get("kind")==&"climb_bays" and guide.tall and absf(guide.rise-site.h)<0.1,"Wrong ascent guide")
				await around(site)
			if site.wing>0 and site.apron==0:await branch(site)
			await ascent(site,0.0)
			if site.tall:await ascent(site,site.dir*0.39)
	release()
	world.queue_free()
	await ticks(3)
	print("Ascent errors=",errors)
	quit(1 if errors else 0)
