extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tools/VerifyFreightFault.gd
const Job:=preload("res://world/city/ChunkJob.gd")
const S:=Job.B.Street
const Hoist:=Job.FaultHoist
const Cycle:=preload("res://world/events/DistrictCycle.gd")
class Host extends Node3D:
	var district:=Cycle.new()
	var stream_ready:=false
	var player:=Node3D.new()

var errors:=0
func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,msg:String) -> bool:
	if not ok:
		errors+=1
		if errors<5: push_error(msg)
	return ok

func _run() -> void:
	var count:=0
	var total:=0
	for x in range(-2,3):
		for z in range(-2,3):
			var k:=Vector2i(x,z)
			for t in Job.P.deck_tiers(k):
				var pad:=Job.P.platform(k,t)
				var occupied:=not Job.B.Freight.from_platform(k,t,pad).is_empty() or not Job.B.Wardens.from_platform(k,t,pad).is_empty()
				for site:Dictionary in S.platform(k,t,pad,occupied):
					if site.kind!=S.K.LOADING: continue
					total+=1
					if not site.has("fault"): continue
					count+=1
					var batch:=Job.Parts.new()
					var hulls:=[]
					S.emit(batch,hulls,[site])
					check(not occupied and batch.failed_hoists.size()==1,"Reserved or duplicate hoist")
					var area:=AABB(Vector3(-0.85,0.68,-0.46),Vector3(1.7,site.fault-0.7,0.92))
					var local:=Transform3D(Basis(Vector3.UP.cross(site.front),Vector3.UP,site.front),site.origin).affine_inverse()
					for h in hulls:
						var box:AABB=local*h[1]*AABB(h[0]*-0.5,h[0])
						check(not area.intersects(box),"Stale collision in empty bay")
	print("Failed pickups ",count," / ",total)
	if not Job.C.DISTRICT_EVENTS or Job.C.V10_DETAIL_PERCENT==0: check(count==0,"Disabled hoist present")
	elif Job.C.V10_DETAIL_PERCENT==100: await _fixture()
	print("Hoist errors=",errors)
	quit(int(errors>0))

func _fixture() -> void:
	var host:=Host.new()
	host.add_to_group("world_streamer")
	root.add_child(host)
	host.add_child(host.player)
	var job:=Job.new(Job.Kind.WALK,Vector3i(0,1,0))
	while not job.step(Time.get_ticks_usec()+10000): pass
	var chunk:=job.finish()
	host.add_child(chunk)
	var crane:Hoist
	for node in chunk.get_children():
		if node is Hoist and absf(node.global_position.y-678.0)<0.01: crane=node
	if not check(crane!=null,"Missing service pad"): host.free(); return
	host.player.position=crane.to_global(Vector3(0,0,7))
	host.stream_ready=true
	crane.set_physics_process(false)
	var flashes:=0
	var lit:=false
	for i in 60*23:
		host.district.seconds=23.0-crane.offset+i/60.0
		crane._physics_process(1.0/60)
		if crane.status.visible and not lit: flashes+=1
		lit=crane.status.visible
		check(crane.head.position.y>=0.68,"Pickup below rollers")
		check(absf(crane.lines.position.y+crane.lines.scale.y-crane.height+0.49)<0.001,"Loose suspension")
		if i==190:
			check(crane.head.position.y<0.71 and crane.audio.playing,"No contact or audio")
			var before:=crane.head.position
			host.remove_child(chunk)
			host.add_child(chunk)
			check(crane.head.position.distance_to(before)<0.001,"Desynchronised hoist")
	check(flashes==2,"Expected two failed pulls")
	host.district.seconds=49.2-crane.offset
	crane._physics_process(1.0/60)
	check(crane.head.position.y<0.71,"Did not retry")
	host.player.position=crane.to_global(Vector3(0,0,4.7))
	for i in 25:
		host.district.seconds+=1.0/60
		crane._physics_process(1.0/60)
	check(crane.head.position.y>=3.7 and not crane.audio.playing,"Did not withdraw above player")
	print("Hoist at ",crane.global_position," signals=",flashes," clearance=",crane.head.position.y)
	for view in [crane.head,crane.lines,crane.get_node("TwinWinch")]:
		var a:Array=view.mesh.surface_get_arrays(0)
		var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
		var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		for i in range(0,idx.size(),3):
			var l:=idx[i]
			var m:=idx[i+1]
			var r:=idx[i+2]
			check((v[r]-v[l]).cross(v[m]-v[l]).dot(n[l]+n[r]+n[m])>0.0,"Inverted face "+view.name)
	host.free()
	await physics_frame
