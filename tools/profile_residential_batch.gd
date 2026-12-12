extends SceneTree
## Сравнение старого и текущего WorldBatch на реальной жилой ячейке, в одном процессе.

func _initialize() -> void:
	run.call_deferred()

func digest(value: Variant) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(value))
	return ctx.finish().hex_encode()

func snapshot(node: Node3D) -> Dictionary:
	var meshes: Array[String] = []
	var colliders: Array[String] = []
	for child in node.get_children():
		if child is MeshInstance3D and child.mesh != null:
			var parts: Array = []
			for surface in child.mesh.get_surface_count():
				var arrays: Array = child.mesh.surface_get_arrays(surface)
				for index in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
					parts.append(digest(arrays[index]))
			var mat: Material = child.material_override
			if mat is BaseMaterial3D:
				parts.append(digest([mat.albedo_color, mat.roughness, mat.metallic, mat.emission, mat.emission_energy_multiplier, mat.uv1_scale]))
			meshes.append(JSON.stringify(parts))
		elif child is StaticBody3D:
			for cs: CollisionShape3D in child.get_children():
				colliders.append(digest([cs.transform, cs.shape.size]))
	meshes.sort()
	colliders.sort()
	return {"meshes": meshes, "colliders": colliders}

func run() -> void:
	var source := FileAccess.get_file_as_string("res://core/WorldBatch.gd")
	var reference_source := FileAccess.get_file_as_string("res://tools/fixtures/world_batch_reference.gd")
	var anchor := "static func _append_box("
	var start := source.find(anchor)
	var reference_start := reference_source.find(anchor)
	if start < 0 or reference_start < 0 or not source.begins_with("class_name WorldBatch\n"):
		printerr("Missing unique batch source/reference anchor")
		quit(1)
		return
	var old := GDScript.new()
	old.source_code = source.substr(0, start).replace("class_name WorldBatch\n", "") + reference_source.substr(reference_start)
	if old.reload() != OK:
		printerr("Original batch reference failed to compile")
		quit(1)
		return
	var versions := [old, load("res://core/WorldBatch.gd")]
	var builder = load("res://world/gen/CellBuilder.gd")
	var commit_times: Array = [[], []]
	var generate_times: Array = [[], []]
	var first_stats: Array = [null, null]
	var first_snapshots: Array = [null, null]
	for repeat in 8:
		for order in 2:
			var version: int = (repeat + order) % 2
			var node := Node3D.new()
			root.add_child(node)
			var batch = versions[version].new()
			var ladders: Array = []
			var begin := Time.get_ticks_usec()
			builder._build_local(node, batch, Vector3i(1, 0, 1), ladders)
			var generated := Time.get_ticks_usec()
			var stats: Dictionary = batch.commit(node)
			var finished := Time.get_ticks_usec()
			if repeat == 2:
				first_stats[version] = stats
				first_snapshots[version] = snapshot(node)
			if repeat >= 2:
				generate_times[version].append((generated - begin) / 1000.0)
				commit_times[version].append((finished - generated) / 1000.0)
			print("REAL CELL AB repeat=%d version=%s generate_ms=%.3f commit_ms=%.3f boxes=%d shapes=%d" % [repeat, "reference" if version == 0 else "current", (generated - begin) / 1000.0, (finished - generated) / 1000.0, stats.boxes, stats.shapes])
			node.queue_free()
			await process_frame
			await physics_frame
	if first_stats[0] != first_stats[1] or first_snapshots[0] != first_snapshots[1]:
		printerr("REAL CELL AB FAIL: geometry, materials, colliders, or stats differ")
		quit(1)
		return
	for values: Array in commit_times:
		values.sort()
	for values: Array in generate_times:
		values.sort()
	print("REAL CELL AB MEDIAN reference_generate=%.3f current_generate=%.3f reference_commit=%.3f current_commit=%.3f samples=6" % [(generate_times[0][2] + generate_times[0][3]) * 0.5, (generate_times[1][2] + generate_times[1][3]) * 0.5, (commit_times[0][2] + commit_times[0][3]) * 0.5, (commit_times[1][2] + commit_times[1][3]) * 0.5])
	print("REAL CELL AB PASS meshes=%d colliders=%d" % [first_snapshots[0].meshes.size(), first_snapshots[0].colliders.size()])
	quit(0)
