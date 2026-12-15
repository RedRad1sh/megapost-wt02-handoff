extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tools/VerifyHumanTraces.gd
const Job:=preload("res://world/city/ChunkJob.gd")
const Trace:=Job.Trace
const Cycle:=preload("res://world/events/DistrictCycle.gd")

class Stage extends Node3D:
	var stream_ready:=false
	var player:=Node3D.new()
	var district:=Cycle.new()
	func _physics_process(dt:float) -> void:
		if stream_ready: district.seconds+=dt

var host:=Stage.new()
var sources:={}
var errors:=0

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,message:String) -> bool:
	if not ok:
		errors+=1
		push_error(message)
	return ok

func _frames(n:int) -> void:
	for i in n: await physics_frame

func _install(key:Vector3i,kind:=Job.Kind.WALK) -> Node3D:
	var job:=Job.new(kind,key)
	while not job.step(Time.get_ticks_usec()+10000): pass
	var chunk:=job.finish()
	host.add_child(chunk)
	for child in chunk.get_children():
		if child is Trace:
			sources[child.kind]=child
			print("Trace ",child.kind," at ",child.global_position," phase=",child.phase)
	return chunk

func _run() -> void:
	host.add_to_group("world_streamer")
	root.add_child(host)
	host.add_child(host.player)
	for k:Vector3i in [Vector3i.ZERO,Vector3i(-1,0,0)]:
		_install(k)
		_install(k,Job.Kind.MASS_NEAR)
	_install(Vector3i(0,-1,0))
	if not Job.C.DISTRICT_EVENTS or Job.C.V10_DETAIL_PERCENT==0:
		check(sources.is_empty(),"Disabled traces still present")
	elif Job.C.V10_DETAIL_PERCENT==100 and check(sources.size()==3,"Missing trace"):
		await _lantern()
		await _tape()
		await _coals()
	host.free()
	print("Human traces errors=",errors)
	quit(int(errors>0))

func _lantern() -> void:
	var node:Trace=sources[&"lantern"]
	var actor:=node.worker
	check(actor.get_child_count()>=2,"Missing signal worker")
	host.player.position=Vector3(-212,494,-12)
	await _frames(3)
	var at:=host.player.position
	var query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP,at-Vector3.UP,1)
	check(not host.get_world_3d().direct_space_state.intersect_ray(query).is_empty(),"Missing opposite walkway")
	var wall:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=Vector3(1,5,16)
	wall.add_child(shape)
	wall.position=(node.global_position+at)*0.5
	host.add_child(wall)
	host.stream_ready=true
	await _frames(32)
	check(actor.since<0,"Signalled through an obstruction")
	wall.free()
	var previous:=false
	var spans:=[]
	for i in 285:
		await physics_frame
		if actor.flare.visible:
			if not previous: spans.append(0)
			spans[-1]+=1
		previous=actor.flare.visible
	print("Flash lengths in ticks ",spans)
	check(spans.size()==3 and spans[0]>=12 and spans[2]>2*spans[0],"Missing two short and one long flash")
	check(host.district.next_lantern>100 and not actor.flare.visible,"Missing quiet interval")
	var chunk:=node.get_parent()
	chunk.free()
	_install(Vector3i.ZERO)
	await _frames(68)
	check(sources[&"lantern"].worker.since<0,"Signal repeated on reload")

func _tape() -> void:
	var node:Trace=sources[&"tape"]
	host.player.position=node.global_position+node.global_basis.z*2-Vector3.UP*0.88
	host.district.seconds=118.0-node.phase
	await _frames(145)
	if not check(node.audio.stream!=null and node.audio.playing,"Missing melody"): return
	var clip:=node.audio.stream as AudioStreamWAV
	check(absf(clip.get_length()-14.88)<0.01 and not clip.stereo,"Recording length or format")
	var peak:=0
	var samples:=clip.data
	for i in range(0,samples.size(),2):
		peak=maxi(peak,absi(samples.decode_s16(i)))
	check(peak>8000 and peak<32767,"Empty or clipped recording")
	var old_pos:=node.global_position
	node.get_parent().free()
	_install(Vector3i(-1,0,0))
	await _frames(5)
	node=sources[&"tape"]
	check(node.global_position==old_pos and node.audio.stream==clip and node.audio.playing,"Recording lost across reload")
	check(node.audio.get_playback_position()>1.0,"Recording restarted from zero")
	host.district.seconds+=18
	await _frames(12)
	check(not node.audio.playing,"Player continues into the silent part of the loop")
	print("Tape peak=",peak," seconds=",clip.get_length())

func _coals() -> void:
	var node:Trace=sources[&"coals"]
	check(node.global_position.y<Job.C.TIER0_Y,"Fire on upper deck")
	host.player.position=node.global_position+node.global_basis.z*2
	await _frames(60)
	check(node.light.is_visible_in_tree() and node.audio.playing,"Fire inactive")
	var e:=node.light.light_energy
	await _frames(9)
	check(not is_equal_approx(e,node.light.light_energy),"Fire light static")
	host.player.position=Vector3.ZERO
	await _frames(30)
	check(not node.light.is_visible_in_tree() and not node.audio.playing,"Distant fire still active")
