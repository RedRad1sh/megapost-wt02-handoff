extends SceneTree
## Exercise the real cradle and PlayerCourier with an isolated WALK layer.
const Job:=preload("res://world/city/ChunkJob.gd")
const Rig:=Job.B.Cradle
const P:=Job.P
const C:=Job.C

class Stage extends Node3D:
	var district:=preload("res://world/events/DistrictCycle.gd").new()
	var stream_ready:=false
	var player:CharacterBody3D
	func _physics_process(dt:float) -> void:
		if stream_ready: district.seconds+=dt

var errors:=0
var host:Stage
var rig:Rig
var player:CharacterBody3D
var fx:FileAccess

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,msg:String) -> bool:
	if not ok:
		errors+=1
		push_error(msg)
	return ok

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():
		fx=FileAccess.open(args[0],FileAccess.WRITE)
		check(fx!=null,"Export failed")
	if C.DISTRICT_EVENTS:
		await _trip(Vector2i.ZERO,0,false,true)
		await _trip(Vector2i(-1,1),0,true,false)
		await _trip(Vector2i(3,-4),-7,false,false)
	if fx: fx.close()
	print("Cradle errors=",errors)
	quit(int(errors>0))

func _trip(k:Vector2i,t:int,down:bool,jump:bool) -> void:
	var li:=P.lift(k,t)
	if not check(not li.is_empty(),"No lift at "+str(k)): return
	var stream=load("res://world/WorldStreamer.gd").new()
	var low:Vector3i=stream._walk_key(k,t)
	var high:Vector3i=stream._walk_key(k,li.high)
	host=Stage.new()
	host.add_to_group("world_streamer")
	root.add_child(host)
	var chunk:Node3D
	for key:Vector3i in [low,high]:
		var job:=Job.new(Job.Kind.WALK,key)
		while not job.step(Time.get_ticks_usec()+20000): pass
		var part:=job.finish()
		if key==low:
			chunk=part
			rig=part.get_node("Lift_%d_%d_%d"%[k.x,t,k.y])
			host.district.seconds=rig.leg*2-rig.offset+(rig.leg if down else 0.0)+(Rig.HOLD-0.88 if jump else 0.0)
		host.add_child(part)
		if low==high: break
	check(rig.global_position.is_equal_approx(li.origin),"Chunk offset")
	if fx: _export(k)
	player=load("res://player/PlayerCourier.tscn").instantiate()
	host.player=player
	player.position=rig.to_global(Vector3(1.87 if jump else 0.0,(rig.travel if down else 0.0)+0.055,-4.3))
	host.add_child(player)
	# Check the actual streaming selection without invoking the city startup.
	stream.player=player
	stream.mass=stream.Layer.new(stream,"Mass",func(_k,_l): return null)
	stream.walk=stream.Layer.new(stream,"Walk",func(_k,_l): return null)
	stream._replan(true)
	check(stream.walk.wanted.has(low),"Car missing at departure")
	host.stream_ready=true
	for i in 14: await physics_frame
	check(player.is_on_floor(),"No departure floor")
	var ok:=await _walk(1,jump)
	var initial:=rig.car.position.y
	var peak:=0.0
	if ok and jump:
		check(initial>0.08,"Missed moving intercept")
	if ok:
		var target:=0.0 if down else rig.travel
		for tick in ceili((rig.leg+1)*60):
			await physics_frame
			var pos:=rig.to_local(player.global_position)
			peak=maxf(peak,absf(pos.y-rig.car.position.y))
			if peak>0.4 or absf(rig.car.position.y-target)<0.001: break
		ok=check(peak<0.4 and absf(rig.car.position.y-target)<0.005,"Lost passenger "+str(k)+" delta="+str(peak))
		check(absf(rig.lines.position.y+rig.lines.scale.y-rig.travel-Rig.HEAD)<0.001,"Detached cable")
		stream._replan(true)
		check(stream.walk.wanted.has(low) and stream.walk.wanted.has(high),"Shaft unload at arrival")
		if ok:
			for i in 8: await physics_frame
			ok=await _walk(-1,jump)
	print("Cradle ",k," travel=",rig.travel," down=",down," jump=",jump," boarded=",initial," max separation=",peak," at=",rig.to_local(player.global_position)," pass=",ok)
	host.stream_ready=false
	var y:=rig.car.position.y
	host.remove_child(chunk)
	host.add_child(chunk)
	for i in 2: await physics_frame
	check(absf(rig.car.position.y-y)<0.03,"Cradle reset on reload")
	stream.free()
	host.free()
	await physics_frame

func _walk(dir:int,jump:bool) -> bool:
	var heading:=rig.global_basis.z*dir
	var yaw:=atan2(-heading.x,-heading.z)
	player.rotation.y=yaw
	player.parkour.set_yaw(yaw)
	var target:=0.52 if dir>0 else -4.35
	var launched:=false
	for i in 180:
		var p:=rig.to_local(player.global_position)
		var left:float=(target-p.z)*dir
		if left<0.42:
			Input.action_release("move_forward")
			if player.is_on_floor(): break
		else:
			Input.action_press("move_forward",minf(1.0,left/1.1))
		if jump and not launched and (p.z-(-3.05 if dir>0 else -0.37))*dir>=0:
			launched=true
			Input.action_press("jump")
		else: Input.action_release("jump")
		await physics_frame
	Input.action_release("jump")
	Input.action_release("move_forward")
	for i in 5: await physics_frame
	var at:=rig.to_local(player.global_position)
	return check(player.is_on_floor() and absf(at.z-target)<0.81 and absf(at.y-rig.car.position.y)<0.25 and (not jump or launched),"Board/exit failed dir="+str(dir)+" position="+str(at)+" car="+str(rig.car.position))

func _export(k:Vector2i) -> void:
	# The dummy renderer returns identity transforms for MultiMesh readback.
	var frame:=Job.Parts.new()
	rig._header(frame)
	var sample:=Rig.new()
	var basket:=Job.Parts.new()
	sample._basket(basket,Job.Parts.new())
	for part in [frame,basket]:
		for entry in part.boxes:
			var xf:=rig.global_transform*Job.Parts.draw_transform(entry)
			var b:=xf.basis.orthonormalized()
			if not b.x.is_equal_approx(b.x.round()) or not b.y.is_equal_approx(b.y.round()) or not b.z.is_equal_approx(b.z.round()): continue
			var s:Vector3=(xf.basis*Vector3.ONE).abs()
			var c:=xf.origin
			fx.store_csv_line(PackedStringArray([str(k),entry[1].to_html(),c.x,c.y,c.z,s.x,s.y,s.z]))
	sample.car.free()
	sample.lines.free()
	sample.free()
