extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tools/VerifyStreetProps.gd
const Job := preload("res://world/city/ChunkJob.gd")
const Parts := Job.Parts
const Meshes := Parts.StreetMeshes
const Notes := Parts.StreetNotes
var errors := 0
var sheets := 0
var seen := {}

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,what:String) -> void:
	if ok: return
	if errors<10: push_error(what)
	errors += 1

func _run() -> void:
	var ids := ["case","pipe","label","barrel","brazier","bag","tin","carton","scrap","note","wheel","reel"]
	for id in ids:
		_geometry(id)
	for pool in [Notes.FREIGHT,Notes.RECLAIM,Notes.RECORDS,Notes.REPAIR]:
		for i in pool.size():
			var text := Notes.pick(pool,i,100)
			check(text==pool[i] and not seen.has(text[1]),"Duplicate note "+str(text[0]))
			seen[text[1]] = true
	var uniforms := Meshes.SURFACE.get_shader_uniform_list().map(func(p): return p.name)
	for param in ["tex_metal","nrm_metal","mean_lin","ink"]:
		check(param in uniforms,"Missing street shader parameter "+param)
	var player = load("res://player/PlayerCourier.tscn").instantiate()
	player.get_node("Head/Camera3D/HandSocket/HeldParcelSlot").set_script(null)
	root.add_child(player)
	player.set_physics_process(false)
	var a := await _chunk(Vector3i.ZERO,player)
	await _chunk(Vector3i(-1,0,0),player)
	var b := await _chunk(Vector3i.ZERO,player)
	check(a==b,"Notes changed after WALK reload")
	if Job.C.V10_DETAIL_PERCENT==100: check(not a.is_empty(),"No starting notes")
	if Job.C.V10_DETAIL_PERCENT==0: check(sheets==0,"Notes left after dressing disabled")
	player.free()
	print("Street meshes=",ids.size()," unique texts=",seen.size()," readable sheets incl. reload=",sheets," errors=",errors)
	quit(1 if errors else 0)

func _geometry(id:String) -> void:
	var mesh := Meshes.mesh(id)
	check(mesh==Meshes.mesh(id) and mesh.get_surface_count()==1,"Unbatched mesh "+id)
	var arr := mesh.surface_get_arrays(0)
	var pos:PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx:PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	check(idx.size()>0 and idx.size()%3==0,"Bad indices "+id)
	for n in normals: check(n.is_finite() and n.is_normalized(),"Bad normal "+id)
	for i in range(0,idx.size(),3):
		var a:=idx[i]
		var b:=idx[i+1]
		var c:=idx[i+2]
		var n:=(pos[c]-pos[a]).cross(pos[b]-pos[a])
		check(n.dot(normals[a]+normals[b]+normals[c])>0.0,"Degenerate or inverted triangle "+id+" "+str(i))
	print(id," vertices=",pos.size()," triangles=",idx.size()/3)

func _chunk(key:Vector3i,player) -> Dictionary:
	var job := Job.new(Job.Kind.WALK,key)
	while not job.step(Time.get_ticks_usec()+5000): pass
	var expected := {}
	for item in job._parts.street_notes:
		expected[item[0].origin] = item[1]
	var chunk := job.finish()
	root.add_child(chunk)
	await physics_frame
	await physics_frame
	var found := {}
	var rendered := 0
	for child in chunk.get_children():
		if child is MultiMeshInstance3D and child.multimesh.mesh==Meshes.mesh("note"):
			rendered += child.multimesh.instance_count
			var box:AABB = child.multimesh.custom_aabb
			check(box.size.length()<29.0 and child.visibility_range_end>box.size.length()*0.5+5,"Note culling cell too wide")
		if not child.has_method("interact_with_courier") or not child is StaticBody3D: continue
		var point:Vector3 = child.global_position
		var support := point-Vector3.UP*0.005
		var text := [child.custom_title,child.custom_text]
		found[support] = text
		check(expected.get(support)==text,"Wrong letter after origin shift "+str(support))
		player.position = point+child.global_basis.z*1.41-Vector3.UP*0.82
		player.camera.look_at(point)
		player.interact_ray.force_raycast_update()
		check(player.interact_ray.get_collider()==child,"Blocked note "+str(point))
		check(player.get_interaction_prompt().contains(text[0]),"Missing read prompt "+str(point))
	sheets += rendered
	check(rendered==found.size(),"Different number of paper meshes and ray targets")
	check(found.size()==expected.size(),"Missing street notes "+str(key))
	chunk.free()
	await physics_frame
	return found
