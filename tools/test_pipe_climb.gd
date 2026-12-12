extends SceneTree
## Walk from the existing lower gallery to the existing upper shelf/gallery using
## only game input. Run with -- facade / tier / cross (two different Walk chunks).
const Plan:=preload("res://world/parkour/TierPipePlan.gd")
const J:=preload("res://world/city/ChunkJob.gd")
const C:=preload("res://world/city/CityConfig.gd")
var stage:=Node3D.new()
var player:CharacterBody3D
var pole:Node3D
var route:Dictionary
var axis:Vector3; var n:Vector3; var t:Vector3; var start:Vector3; var exit_waypoint:Vector3; var walk_away:Vector3
var errs:=PackedStringArray(); var tick_count:=0

func _initialize()->void: _run.call_deferred()
func ck(ok:bool,text:String)->bool:
	if not ok:
		errs.append(text); printerr("FAIL_PIPE_CLIMB ",text," pos=",player.position if player else Vector3.ZERO)
	return ok
func ticks(num:int)->void:
	for i in num:
		await physics_frame; tick_count+=1
func aim(dir:Vector3)->void:
	var a:=atan2(-dir.x,-dir.z); player.rotation.y=a; player.get("parkour").set_yaw(a)
func walk(to:Vector3,max_steps:=150)->bool:
	Input.action_press("move_forward")
	for i in max_steps:
		var gap:=to-player.global_position; gap.y=0.
		if gap.length()<.10: Input.action_release("move_forward"); return true
		aim(gap.normalized()); await ticks(1)
	Input.action_release("move_forward"); return false
func chunk(key:Vector3i)->Node3D:
	var j=J.new(J.Kind.WALK,key)
	while not j.step(Time.get_ticks_usec()+175000): pass
	var node:Node3D=j.finish(); stage.add_child(node); return node
func setup_map(mode:String)->bool:
	if mode=="facade":
		var c:=chunk(Vector3i.ZERO)
		for r:Dictionary in c.get_meta(&"parkour_routes",[]):
			if r.id==Vector3i.ZERO: route=r; break
		if not ck(not route.is_empty(),"no generated starter route"): return false
		pole=c.find_child("CourierPipe_0_0_0",true,false); n=route.normal; t=route.tangent
		axis=route.pipe_bottom-Vector3.UP*.055; start=axis+n*.86-t*2.1
		exit_waypoint=route.pipe_landing; walk_away=route.upper-t*1.24-n*.82
	else:
		var pair:=Plan.BRIDGE_RING if mode=="cross" else Plan.FIRST
		route=Plan.at(Vector2i(pair.x,pair.z),pair.y)
		if not ck(not route.is_empty(),"missing tier geometry"): return false
		var band:=floori(float(pair.y)/C.BAND_TIERS);var below:=floori(float(pair.y-1)/C.BAND_TIERS)
		var key:=Vector3i(floori(float(pair.x)/C.CHUNK_LOTS),band,floori(float(pair.z)/C.CHUNK_LOTS))
		if below!=band: chunk(Vector3i(key.x,below,key.z))
		var c:=chunk(key); pole=c.find_child("TierDownpipe_%d_%d_%d"%[pair.x,pair.y,pair.z],true,false)
		n=route.normal; t=route.along; axis=route.axis-Vector3.UP*46.; start=route.low_lip+t*2.18-n*1.72
		exit_waypoint=route.axis+t*2.18+n*.30; walk_away=route.high_lip+t*2.18-n*1.75
	return ck(pole!=null,"missing marked pipe")
func climb(mode:String)->void:
	var ride=player.get("_downpipe"); var landing:Vector3=pole.upper_landing()
	var foot_y:=player.position.y; aim(-n); Input.action_press("interact"); await ticks(15)
	if not ck(ride.engaged and ride.ascending and absf(player.position.y-foot_y)<.07,"E at the foot must board and hold, not fall"):return
	var paused:=false; var reversed:=false; var reversed_at:float=0.; var saw_exit:=false
	var last:=player.position;var rad:=INF;var biggest:=0.;var vmax:=0.;var down:=0.; var moving:=0
	var max_frames:=int(ceil((landing.y-foot_y)*60./1.10))+270
	Input.action_press("move_forward")
	for i in max_frames:
		await ticks(1); var pos:=player.position;biggest=maxf(biggest,last.distance_to(pos));last=pos
		rad=minf(rad,Vector2(pos.x-axis.x,pos.z-axis.z).length());vmax=maxf(vmax,player.velocity.y);down=maxf(down,-player.velocity.y)
		if player.velocity.y>.05: moving+=1
		saw_exit=saw_exit or ride.exiting_top
		if not paused and pos.y>foot_y+1.0:
			Input.action_release("move_forward");await ticks(2);var at:=player.position;var phase:float=ride.climb_distance;await ticks(36)
			ck(ride.engaged and at.distance_to(player.position)<.003 and absf(ride.climb_distance-phase)<.003,"pause must hold body and hand phase")
			Input.action_press("move_forward");paused=true;last=player.position
		if paused and not reversed and reversed_at==0. and pos.y>foot_y+2.25:
			Input.action_release("move_forward");Input.action_press("move_back");reversed_at=pos.y
		elif reversed_at>0. and not reversed and pos.y<reversed_at-.51:
			ck(ride.engaged and not ride.ascending,"S did not reverse to descent")
			Input.action_release("move_back");Input.action_press("move_forward");reversed=true
		if not ride.engaged:break
	Input.action_release("move_forward");var landed:=player.position;await ticks(5)
	ck(paused and reversed and saw_exit and ride.finished_top and not ride.engaged,"did not climb/stop/reverse/step onto upper platform")
	ck(player.is_on_floor() and landed.distance_to(landing)<.14 and absf(landed.y-landing.y)<.085 and ride.held_lock,"feet not on real upper floor or reattached on held E")
	ck(vmax>1.35 and vmax<1.55 and down>1.5 and biggest<.14 and rad>.55,"motion limits or pipe cylinder violated")
	ck(not player.get("_recovering") and player.get("limp_time_left")==0.,"climb caused fall damage")
	Input.action_release("interact");await ticks(3)
	if ride.finished_top:
		ck(await walk(exit_waypoint),"cannot walk off the upper pocket")
		ck(await walk(walk_away),"cannot walk onto the original gallery")
		await ticks(10);ck(player.is_on_floor() and absf(player.position.y-landing.y)<.1,"no solid support after exit")
	print("MEGAPOST_PROBE CLIMB ",mode," rise=",landed.y-foot_y," max_up=",vmax," reverse=",down," minimum_radius=",rad," largest_tick=",biggest," pause=",paused," exit=",saw_exit," moving_frames=",moving," final=",player.position," errors=",errs)
func _run()->void:
	var args:=OS.get_cmdline_user_args();var mode:="facade" if args.is_empty() else args[0]
	root.add_child(stage);current_scene=stage
	if not setup_map(mode):quit(1);return
	player=(load("res://player/PlayerCourier.tscn")as PackedScene).instantiate();player.position=start+Vector3.UP*.06;stage.add_child(player)
	await ticks(8);root.get_node("GameManager").call("close_dialogue");await ticks(12)
	var path:bool=player.is_on_floor() and not player.call("is_riding_downpipe")
	if mode!="facade":path=path and await walk(axis+t*2.18+n*.73)
	path=path and await walk(axis+n*.74)
	if ck(path and not player.call("is_riding_downpipe"),"lower gallery approach (before E)"):await climb(mode)
	for a in ["move_forward","move_back","interact","jump"]:Input.action_release(a)
	stage.queue_free();await ticks(3);quit(0 if errs.is_empty() else 1)
