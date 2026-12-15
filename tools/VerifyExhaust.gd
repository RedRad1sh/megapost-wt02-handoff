extends SceneTree
## Verify emitted mouths, including ducts in non-origin chunks. No GPU readback.
const Job := preload("res://world/city/ChunkJob.gd")
const V := Job.B.Overcity
const Field := Job.Exhaust
var errors := 0
var counts := {"roof":0,"battery":0,"side":0,"ring":0}
var periods := {}
var bridge_outlets := 0

func check(ok:bool, message:String) -> void:
	if ok: return
	errors += 1
	if errors<=8: push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	check(Field.SHADER.get_shader_uniform_list().size()>=2,"Exhaust shader")
	for x in range(-12,13):
		for z in range(-12,13):
			var k := Vector2i(x,z)
			var near := generate(k,true)
			var far := generate(k,false)
			check(near.exhausts==far.exhausts,"Unmatched outlets "+str(k))
			if far.exhausts.is_empty(): continue
			var root_node := Node3D.new()
			var origin := Vector3(x,0,z)*Job.C.LOT
			Field.attach(root_node,origin,far.exhausts)
			var batch:MultiMeshInstance3D = root_node.get_node("Exhaust")
			var mm := batch.multimesh
			check(mm.instance_count==Field.PUFFS*far.exhausts.size(),"Missing puffs")
			check(batch.material_override==Field.material() and mm.use_custom_data,"Invalid batch")
			for e in far.exhausts:
				var axis:Vector3 = e.flow.normalized()
				check(Field.outlet_basis(e.flow).y.distance_to(e.flow)<0.001,"Inverted jet")
				var kind := "side" if axis.y==0 else ("ring" if axis.y<0 else ("battery" if e.flow.y>100 else "roof"))
				counts[kind] += 1
				if kind=="side" and absf(e.at.y-Job.P.tier_y(0))<65.0:
					bridge_outlets += 1
					if maxi(absi(k.x),absi(k.y))<=1:print("Bridge outlet ",e)
				periods[e.period] = true
				check(mm.custom_aabb.has_point(e.at-origin+e.flow),"Culling bounds")
				check(mm.custom_aabb.has_point(e.at-origin),"Missing source")
				for lod in [near,far]:
					check(mounted(e,axis,lod.drums if kind in ["ring","battery"] else lod.tubes),"Floating emitter "+str(e.at))
				if counts[kind]==1: print(kind," at ",e.at," direction ",axis)
			root_node.free()
	if Job.C.DISTRICT_EVENTS:
		for kind in counts: check(counts[kind]>0,"Missing outlet family "+kind)
		check(bridge_outlets>0,"No outlets near the starting tier")
		check(periods.size()>8,"Valves all use the same period")
	else:
		check(periods.is_empty(),"Disabled events emitted steam")
	print("Exhaust outlets=",counts," near tier zero=",bridge_outlets," periods=",periods.size()," errors=",errors)
	quit(1 if errors else 0)

func generate(k:Vector2i, near:bool) -> Job.Parts:
	var parts := Job.Parts.new()
	V.build(parts,k,near)
	if maxi(absi(k.x),absi(k.y))<=4:
		var lot := Job.P.lot(k)
		if not lot.is_empty() and Job.B.Facade.enabled(k):
			Job.B.Facade.structure(parts,k,near,lot)
	return parts

func mounted(e:Dictionary, axis:Vector3, mesh_entries:Array) -> bool:
	for entry:Array in mesh_entries:
		var xf:Transform3D = entry[0]
		var along := xf.basis.y
		if absf(along.normalized().dot(axis))<0.999: continue
		var cap := xf.origin+along*0.5*signf(along.dot(axis))
		if cap.distance_to(e.at)<0.001: return true
	return false
