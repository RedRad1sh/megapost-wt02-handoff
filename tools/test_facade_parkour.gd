extends SceneTree
## Drive the actual PlayerCourier by game actions. No repositioning between obstacles.
## Run with -- course early pipe (or late) to test the Sector 884 layout.
const Routes := preload("res://world/parkour/FacadeRoutes.gd")
const Parts := preload("res://world/city/CityParts.gd")
const Builder := preload("res://world/city/CityBuild.gd")
var world := Node3D.new()
var player: CharacterBody3D
var m: Variant
var o := Vector3(0,494,0)
var t := Vector3.RIGHT
var n := Vector3.BACK
var v := 0
var trace := []
var step_name := "start"
var last_state := -2
var failures := PackedStringArray()
var route := {}
var probe_real := false
func _initialize() -> void: _run.call_deferred()
func _xyz() -> Vector3:
	var a := player.global_position-o
	return Vector3(a.dot(t),a.y,a.dot(n))
func _at(x:float,y:float,z:float) -> Vector3: return o+t*x+Vector3.UP*y+n*z
func _face(dir:Vector3) -> void:
	var yaw := atan2(-dir.x,-dir.z); player.rotation.y=yaw; m.set_yaw(yaw)
func _release() -> void:
	for a in ["move_forward","move_back","move_left","move_right","sprint","jump","interact"]: Input.action_release(a)
func _ticks(count:int) -> void:
	for j in count:
		await physics_frame
		if m!=null and int(m.state)!=last_state:
			last_state=m.state
			var row: Array=[step_name,last_state,_xyz().snapped(Vector3.ONE*.01)]
			trace.append(row)
func _need(ok:bool,tag:String) -> bool:
	if not ok:
		failures.append(tag); print("FAIL_PARKOUR_LINE ",tag," local=",_xyz()," trace=",trace)
	return ok
func _run() -> void:
	var args:=OS.get_cmdline_user_args(); v=2 if args.has("v2") else (1 if args.has("v1") else 0)
	probe_real=args.has("live")
	var p:=Parts.new(); var solids:=[]
	root.add_child(world); current_scene=world
	if args.has("course"):
		var layout:=preload("res://world/parkour/course/CourseGeometry.gd").new()
		layout.build(world)
		p=layout.batch
		route=layout.facade
	elif not probe_real:
		if v==2: t=Vector3.FORWARD; n=Vector3.LEFT
		var site:={"base":o,"normal":n,"tangent":t,"variant":v,"id":Vector3i.ZERO}
		# Include the real downpipe trigger even when testing a single bay.
		route=Routes.install(p,solids,world,site)
		solids.append([Vector3(60,1,60),Transform3D(Basis.IDENTITY,o-Vector3.UP*.5)])
		world.add_child(Builder.solids_body(solids,Vector3.ZERO))
	else:
		var J=load("res://world/city/ChunkJob.gd"); var ws:=Node3D.new(); world.add_child(ws)
		for kind:int in [1,2]:
			var job=J.new(kind,Vector3i.ZERO)
			while not job.step(Time.get_ticks_usec()+180000): pass
			var holder:Node3D=job.finish(); ws.add_child(holder)
			if kind==1:
				var dc=load("res://world/city/ChunkLayer.gd").new(ws,"TempMass",Callable()); dc.current[Vector3i.ZERO]={"level":1,"node":holder}
				var col=load("res://world/city/DetailCollision.gd").new(dc)
				for pass_i in 3: col.step(Vector3(25,495,2),Time.get_ticks_usec()+1500000)
			if kind==2:
				for d: Dictionary in holder.get_meta("parkour_routes",[]):
					if d.id==Vector3i.ZERO: route=d
		if route.is_empty(): print("FAIL_PARKOUR_LINE no route in real Walk_0_0_0"); quit(1); return
		o=route.base; n=route.normal; t=route.tangent; v=int(route.variant)
	player=(load("res://player/PlayerCourier.tscn") as PackedScene).instantiate()
	player.position=_at(-8.6,.06,4.45); world.add_child(player); m=player.get("parkour"); _face(-n)
	if not probe_real:
		for batch:Array in [p.boxes,p.tubes]:
			for shape:Array in batch:
				_need(shape[2].r!=Parts.ROUTE_PAINT,"unexpected route paint")
		_need(world.find_children("*","Label3D",true,false).is_empty(),"floating route sign")
	await _ticks(8); root.get_node("GameManager").call("close_dialogue"); await _ticks(10)
	print("MEGAPOST_PROBE START_POSE state=",m.state," floor=",player.is_on_floor()," physics=",player.is_physics_processing()," modal=",root.get_node("GameManager").call("is_modal_open")," yaw=",m.yaw_rad," fwd=",m.fwd())
	await _chain()
	if failures.is_empty() and OS.get_cmdline_user_args().has("pipe"):
		await _pipe_exit()
	_release()
	print("MEGAPOST_PROBE LINE ",args," variant=",v," base=",o," marked=",route," trace=",trace," failures=",failures.size())
	world.queue_free(); await process_frame; await process_frame; quit(0 if failures.is_empty() else 1)
func _chain() -> void:
	step_name="entry"; Input.action_press("move_forward"); Input.action_press("sprint")
	for i in 70:
		if _xyz().z<3.55: break
		await _ticks(1)
	Input.action_press("jump"); await _ticks(2); Input.action_release("move_forward")
	for i in 65:
		if m.state==m.S.LEDGE_HANG: break
		await _ticks(1)
	if not _need(m.state==m.S.LEDGE_HANG,"first intake lip not grabbed"): return
	Input.action_release("jump"); Input.action_press("move_forward"); step_name="pull1"
	var pull_ticks:=ceili((m.tuning.ledge_catch_duration + m.tuning.ledge_pullup_duration + .50)*Engine.physics_ticks_per_second)
	for i in pull_ticks:
		await _ticks(1)
		if _xyz().y>2.6 and _xyz().z<.88 and m.state==m.S.GROUND: break
	if not _need(_xyz().y>2.60 and m.state==m.S.GROUND,"failed pull toward ledge"): return
	_face(t); step_name="run_up"
	for i in 130:
		if _xyz().x > -4.45: break
		await _ticks(1)
	Input.action_press("jump"); step_name="wallrun"
	for i in 45:
		await _ticks(1)
		if m.state==m.S.WALLRUN: break
	if not _need(m.state==m.S.WALLRUN,"intake wall not runnable"): return
	Input.action_release("jump")
	var kick_at := -2.7 if OS.get_cmdline_user_args().has("early") else -.75
	for i in 75:
		if _xyz().x >= kick_at or m.state!=m.S.WALLRUN: break
		await _ticks(1)
	if not _need(m.state==m.S.WALLRUN,"intake wall did not span gap"): return
	step_name="kick"; var takeoff:=_xyz()
	Input.action_press("jump"); await _ticks(3); Input.action_release("jump")
	if not _need(m.state==m.S.AIR and player.velocity.dot(n)>1.0,"wall kick not airborne"): return
	for i in 150:
		await _ticks(1)
		if player.is_on_floor() and m.state==m.S.GROUND: break
	var landed:=_xyz(); print("MEGAPOST_PROBE WALL_ARC ",takeoff," -> ",landed)
	if not _need(landed.y>3.65 and landed.x>.62 and landed.z>1.5,"did not land on receiving balcony"): return
	if landed.y>6.0:
		# A fast takeoff can grab the upper lip directly, skipping the intermediate landing.
		var caught:=false
		for row in trace:
			if row[0]=="kick" and int(row[1])==m.S.LEDGE_HANG: caught=true
		_need(caught and landed.x>7.15,"upper lip fast line unverified")
		return
	step_name="upper"; _face(t)
	for i in 45:
		if _xyz().x>=5.63: break
		await _ticks(1)
	Input.action_press("jump"); await _ticks(2); Input.action_release("move_forward")
	for i in 55:
		if m.state==m.S.LEDGE_HANG: break
		await _ticks(1)
	if not _need(m.state==m.S.LEDGE_HANG,"upper lip not grabbed"): return
	Input.action_release("jump"); Input.action_press("move_forward")
	for i in pull_ticks:
		await _ticks(1)
		if _xyz().y>6.0 and m.state==m.S.GROUND: break
	_need(_xyz().y>6.0 and m.state==m.S.GROUND,"upper landing not solid")

func _walk_to(x:float,z:float) -> bool:
	_release(); step_name="board"; Input.action_press("move_forward")
	for i in 100:
		var here:=_xyz(); var gap:=Vector2(x-here.x,z-here.z)
		if gap.length()<0.11:
			Input.action_release("move_forward"); return true
		if here.y<5.9: break
		_face((t*gap.x+n*gap.y).normalized()); await _ticks(1)
	Input.action_release("move_forward"); return false

func _pipe_exit() -> void:
	var px:float=((route.pipe_bottom as Vector3)-o).dot(t)
	if not _need(await _walk_to(px-1.05,2.72),"upper deck approach"): return
	if not _need(await _walk_to(px-.71,4.38),"side step at downpipe"): return
	step_name="ride"; var top:=_xyz(); var peak:=0.; var saw:=false; var frames:=0
	Input.action_press("interact")
	for i in 135:
		await _ticks(1); frames+=1; peak=maxf(peak,-player.velocity.y)
		if player.has_method("is_riding_downpipe"): saw=saw or bool(player.call("is_riding_downpipe"))
		if _xyz().y<.30 and player.is_on_floor(): break
	Input.action_release("interact"); await _ticks(8)
	print("MEGAPOST_PROBE FACADE_RIDE top=",top," bottom=",_xyz()," frames=",frames," peak=",peak," attached=",saw)
	if _need(saw and player.is_on_floor() and absf(_xyz().y)<.30 and peak>6.0 and peak<12.5,"controlled descent, not free fall"):
		_need(not player.is_riding_downpipe() and player.limp_time_left <= 0.0 and not player._recovering,"clean dismount")
