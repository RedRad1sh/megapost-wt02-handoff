extends SceneTree
## Offline: no simplifier, normal regeneration, or weight transfer. Compact the
## original importer's authored material/UV/skin arrays onto its own LOD indices.
const BASE := "res://addons/megapost_carrier/"

func _initialize() -> void:
	_work.call_deferred()

func _work() -> void:
	var rig := (load(BASE + "Porter.glb") as PackedScene).instantiate()
	var hull := rig.find_child("Hull_and_linkages",true,false) as MeshInstance3D
	var reader := ImporterMesh.from_mesh(hull.mesh)
	var ok := true
	for tier in 2:
		var mesh := ArrayMesh.new()
		var tris := 0
		var verts := 0
		mesh.resource_name = ["Porter middle distance", "Porter long distance"][tier]
		for s in reader.get_surface_count():
			var input := reader.get_surface_arrays(s)
			var n: int = input[Mesh.ARRAY_VERTEX].size()
			var levels := reader.get_surface_lod_count(s)
			var first := mini(([1,2][tier] if s == 0 else tier) as int,levels-1)
			var base: PackedInt32Array = input[Mesh.ARRAY_INDEX] if first < 0 else reader.get_surface_lod_indices(s,first)
			var used := PackedInt32Array()
			var table := PackedInt32Array(); table.resize(n); table.fill(-1)
			var selected := _remap(base,table,used)
			var lods := {}
			for i in range(first+1,levels):
				lods[reader.get_surface_lod_size(s,i)] = _remap(reader.get_surface_lod_indices(s,i),table,used)
			var output := []; output.resize(Mesh.ARRAY_MAX)
			output[Mesh.ARRAY_INDEX] = selected
			for channel in Mesh.ARRAY_INDEX:
				if input[channel] == null or input[channel].size() == 0: continue
				var stride: int = input[channel].size() / n
				if stride*n != input[channel].size() or stride < 1:
					printerr("FAIL_LOD unhandled vertex format ",channel); rig.free(); quit(1); return
				# Same packed type as the source; no accidental conversion of skin indices.
				var attr: Variant = input[channel].slice(0,0)
				attr.resize(used.size()*stride)
				for j in used.size():
					for k in stride:
						attr[j*stride+k] = input[channel][used[j]*stride+k]
				output[channel] = attr
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,output,[],lods)
			if mesh.get_surface_count() != s+1: ok=false; break
			tris += selected.size()/3; verts += used.size()
		# Materials come from the live GLB, not duplicated by ResourceSaver.
		var path := BASE + ["PorterMid.res","PorterFar.res"][tier] as String
		if ok: ok = ResourceSaver.save(mesh,path,ResourceSaver.FLAG_COMPRESS) == OK
		print("MEGAPOST_PROBE CARGO_LOD ",path," vertices=",verts," max_triangles=",tris," surfaces=",mesh.get_surface_count()," ok=",ok)
	rig.free()
	quit(0 if ok else 1)

func _remap(src: PackedInt32Array, table: PackedInt32Array, used: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array(); out.resize(src.size())
	for j in src.size():
		var old := src[j]
		if table[old] < 0:
			table[old] = used.size()
			used.append(old)
		out[j] = table[old]
	return out
