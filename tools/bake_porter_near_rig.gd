extends SceneTree
## Split only triangles that share the chassis bind. Rigid component goes on the
## identical BoneAttachment transform; a triangle with mixed weights stays skinned.
const DIR := "res://addons/megapost_carrier/"
func _initialize() -> void:
	_run.call_deferred()

func _remap(ids: PackedInt32Array, table: PackedInt32Array, used: PackedInt32Array) -> PackedInt32Array:
	var result := PackedInt32Array(); result.resize(ids.size())
	for j in ids.size():
		if table[ids[j]] < 0:
			table[ids[j]]=used.size(); used.append(ids[j])
		result[j]=table[ids[j]]
	return result

func _run() -> void:
	var root3 := (load("res://addons/megapost_carrier/Porter.glb") as PackedScene).instantiate()
	var h := root3.find_child("Hull_and_linkages",true,false) as MeshInstance3D
	var sk := h.get_node(h.skeleton) as Skeleton3D
	var joint := -1
	for i in h.skin.get_bind_count():
		if h.skin.get_bind_name(i)==&"Chassis" or (h.skin.get_bind_name(i)==&"" and h.skin.get_bind_bone(i)==sk.find_bone("Chassis")): joint=i
	if joint < 0 or not h.transform.is_equal_approx(Transform3D.IDENTITY):
		printerr("FAIL_RIG bind/mesh space ",joint,"/",h.transform); quit(1); return
	var raw := ImporterMesh.from_mesh(h.mesh)
	var meshes := [ArrayMesh.new(),ArrayMesh.new()]
	var totals := [0,0]; var vtotal := [0,0]; var full := 0
	for sf in raw.get_surface_count():
		var src := raw.get_surface_arrays(sf)
		var n: int = src[Mesh.ARRAY_VERTEX].size()
		var bone: PackedInt32Array = src[Mesh.ARRAY_BONES]; var weight: PackedFloat32Array = src[Mesh.ARRAY_WEIGHTS]
		var rigid := PackedByteArray(); rigid.resize(n)
		for i in n:
			for k in 4:
				if bone[i*4+k]==joint and weight[i*4+k]>0.99999: rigid[i]=1; break
		var splits := [[],[]]
		var levels := raw.get_surface_lod_count(sf)
		for lod in range(-1,levels):
			var idx: PackedInt32Array = src[Mesh.ARRAY_INDEX] if lod == -1 else raw.get_surface_lod_indices(sf,lod)
			var bins := [PackedInt32Array(),PackedInt32Array()]
			for j in range(0,idx.size(),3):
				var slot := 1 if rigid[idx[j]] and rigid[idx[j+1]] and rigid[idx[j+2]] else 0
				var arr: PackedInt32Array = bins[slot]; arr.append(idx[j]); arr.append(idx[j+1]); arr.append(idx[j+2])
			for slot in 2: splits[slot].append(bins[slot])
			if lod == -1: full += idx.size()/3
		for slot in 2:
			var map := PackedInt32Array(); map.resize(n); map.fill(-1)
			var used := PackedInt32Array(); var lods := {}
			var base := _remap(splits[slot][0],map,used)
			for i in levels:
				var a := _remap(splits[slot][i+1],map,used)
				if not a.is_empty() and a.size() < base.size(): lods[raw.get_surface_lod_size(sf,i)]=a
			var out := []; out.resize(Mesh.ARRAY_MAX); out[Mesh.ARRAY_INDEX]=base
			for channel in Mesh.ARRAY_INDEX:
				if slot == 1 and channel in [Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS]: continue
				if src[channel]==null or src[channel].size()==0: continue
				var stride: int=src[channel].size()/n
				var a: Variant=src[channel].slice(0,0); a.resize(used.size()*stride)
				for j in used.size():
					for k in stride: a[j*stride+k]=src[channel][used[j]*stride+k]
				out[channel]=a
			meshes[slot].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,out,[],lods)
			totals[slot]+=base.size()/3; vtotal[slot]+=used.size()
	var ok: bool = totals[0]+totals[1]==full
	for i in 2:
		var path: String=DIR + ["PorterNearRig.res","PorterNearChassis.res"][i]
		ok = (ResourceSaver.save(meshes[i],path,ResourceSaver.FLAG_COMPRESS)==OK) and ok
	print("MEGAPOST_PROBE CARGO_RIGID full=",full," triangles=",totals," vertices=",vtotal," bind=",joint," inv=",h.skin.get_bind_pose(joint)," ok=",ok)
	root3.free(); quit(0 if ok else 1)
