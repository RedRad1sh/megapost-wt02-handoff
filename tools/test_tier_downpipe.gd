extends SceneTree
const Plan:=preload("res://world/parkour/TierPipePlan.gd")
const J:=preload("res://world/city/ChunkJob.gd")
const C:=preload("res://world/city/CityConfig.gd")
var errs:=PackedStringArray()
func _initialize()->void:_main.call_deferred()
func ck(ok:bool,what:String)->bool:
	if not ok: errs.append(what); printerr("FAIL_TRANSFER ",what)
	return ok
func ticks(count:int)->void:
	for i in count: await physics_frame
func aim(p:CharacterBody3D,dir:Vector3)->void:
	var a:=atan2(-dir.x,-dir.z);p.rotation.y=a;p.get("parkour").set_yaw(a)
func walk(p:CharacterBody3D,to:Vector3,max_steps:=190)->bool:
	Input.action_press("move_forward")
	for i in max_steps:
		var gap:=to-p.global_position;gap.y=0.
		if gap.length()<.10:Input.action_release("move_forward");return true
		aim(p,gap.normalized());await ticks(1)
	Input.action_release("move_forward");return false
func _main()->void:
	var pair:=Plan.BRIDGE_RING if OS.get_cmdline_user_args().has("cross") else Plan.FIRST
	var site:=Plan.at(Vector2i(pair.x,pair.z),pair.y)
	if not ck(not site.is_empty(),"no transfer at test site"):quit(1);return
	var stage:=Node3D.new();root.add_child(stage);current_scene=stage
	var chunks:={};var upper_band:=floori(float(pair.y)/C.BAND_TIERS);var lower_band:=floori(float(pair.y-1)/C.BAND_TIERS)
	for band in [upper_band,lower_band]:
		if chunks.has(band):continue
		var job=J.new(J.Kind.WALK,Vector3i(floori(float(pair.x)/C.CHUNK_LOTS),band,floori(float(pair.z)/C.CHUNK_LOTS)))
		while not job.step(Time.get_ticks_usec()+200000):pass
		var holder:Node3D=job.finish();stage.add_child(holder);chunks[band]=holder
	var pole:Node3D=stage.find_child("TierDownpipe_%d_%d_%d"%[pair.x,pair.y,pair.z],true,false)
	if not ck(pole!=null,"upper Walk did not spawn pole"):quit(1);return
	var p:CharacterBody3D=(load("res://player/PlayerCourier.tscn")as PackedScene).instantiate()
	var high:Vector3=site.high_lip;var low:Vector3=site.low_lip;var axis:Vector3=site.axis;var n:Vector3=site.normal;var t:Vector3=site.along
	p.position=high+t*2.35-n*1.4+Vector3.UP*.06;stage.add_child(p);await ticks(8);root.get_node("GameManager").call("close_dialogue");await ticks(10)
	ck(p.is_on_floor(),"no original upper gallery floor")
	if not ck(await walk(p,axis+t*2.35+n*.54),"upper parapet/entry blocked"):quit(1);return
	if not ck(await walk(p,axis+t*.77+n*.48),"side boarding blocked"):quit(1);return
	if not ck(not p.call("is_riding_downpipe"),"auto-grip without E"):quit(1);return
	var at:=p.position;Input.action_press("interact");var seen:=false;var fast:=0.;var count:=0;var min_rad:=INF
	for i in 400:
		await ticks(1);count+=1
		if p.call("is_riding_downpipe"):
			seen=true;fast=maxf(fast,-p.velocity.y);min_rad=minf(min_rad,Vector2(p.position.x-axis.x,p.position.z-axis.z).length())
		if seen and p.is_on_floor() and p.position.y<low.y+.4:break
	Input.action_release("interact");await ticks(5)
	ck(seen and p.is_on_floor() and absf(p.position.y-low.y)<.07 and not p.call("is_riding_downpipe"),"did not land on lower platform")
	ck(fast>=9.8 and fast<=10.1 and min_rad>.54 and not p.get("_recovering") and p.get("limp_time_left")==0.,"contact/speed/landing")
	var bottom:=p.position
	# Step SIDEWAYS from the solid riser before heading in through the opening. The
	# straight line back onto the gallery goes through the actual pipe cylinder.
	var exit_waypoint:=Vector3(axis.x,low.y,axis.z)+t*2.18+n*.73
	ck(await walk(p,exit_waypoint),"lower return pocket blocked")
	ck(await walk(p,low+t*2.18-n*1.75),"exit onto existing lower gallery blocked")
	await ticks(18)
	ck(p.is_on_floor() and absf(p.position.y-low.y)<.1,"exit floor")
	print("MEGAPOST_PROBE TIER_TRAVERSED id=",pair," bands=",[upper_band,lower_band]," at=",at," landed=",bottom," exit=",p.position," drop=",at.y-bottom.y," peak=",fast," seconds=",count/60.," radius_min=",min_rad," failures=",errs)
	stage.queue_free();await ticks(3);quit(0 if errs.is_empty() else 1)
