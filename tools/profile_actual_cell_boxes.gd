extends SceneTree
## Парный замер построения мешей на точных данных жилой ячейки, без повторной генерации мира.

func _initialize() -> void:
	run.call_deferred()

func digest(value: Variant) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(value))
	return ctx.finish().hex_encode()

func run() -> void:
	var versions := [load("res://tools/fixtures/world_batch_reference.gd"), load("res://core/WorldBatch.gd")]
	var batch = versions[1].new()
	var builder = load("res://world/gen/CellBuilder.gd")
	var node := Node3D.new()
	root.add_child(node)
	var ladders: Array = []
	builder._build_local(node, batch, Vector3i(1, 0, 1), ladders)
	var groups: Dictionary = batch._boxes
	var count := 0
	for mat in groups:
		count += (groups[mat] as Array).size()
	if count == 0:
		printerr("Actual-cell box set is empty")
		node.queue_free()
		await process_frame
		quit(1)
		return
	var samples: Array = [[], []]
	var totals: Array = [[], []]
	var snapshots: Array = [[], []]
	for repeat in 16:
		for order in 2:
			var version: int = (repeat + order) % 2
			var append_usec := 0
			var total_usec := 0
			for mat in groups:
				var surface := SurfaceTool.new()
				surface.begin(Mesh.PRIMITIVE_TRIANGLES)
				var begin := Time.get_ticks_usec()
				for item: Array in groups[mat]:
					versions[version]._append_box(surface, item[0], item[1])
				var appended := Time.get_ticks_usec()
				surface.generate_tangents()
				var mesh := surface.commit()
				var end := Time.get_ticks_usec()
				append_usec += appended - begin
				total_usec += end - begin
				if repeat == 2:
					var parts: Array[String] = []
					var arrays: Array = mesh.surface_get_arrays(0)
					for index in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
						parts.append(digest(arrays[index]))
					snapshots[version].append(parts)
			if repeat >= 2:
				samples[version].append(append_usec / 1000.0)
				totals[version].append(total_usec / 1000.0)
			print("ACTUAL BOX AB repeat=%d version=%s append_ms=%.3f total_ms=%.3f" % [repeat, "reference" if version == 0 else "current", append_usec / 1000.0, total_usec / 1000.0])
			await process_frame
	if snapshots[0] != snapshots[1]:
		printerr("ACTUAL BOX AB FAIL: mesh attributes differ")
		quit(1)
		return
	for values: Array in samples:
		values.sort()
	for values: Array in totals:
		values.sort()
	print("ACTUAL BOX AB MEDIAN reference_append=%.3f current_append=%.3f reference_total=%.3f current_total=%.3f samples=14 boxes=%d materials=%d" % [(samples[0][6] + samples[0][7]) * 0.5, (samples[1][6] + samples[1][7]) * 0.5, (totals[0][6] + totals[0][7]) * 0.5, (totals[1][6] + totals[1][7]) * 0.5, count, groups.size()])
	node.queue_free()
	await process_frame
	await physics_frame
	print("ACTUAL BOX AB PASS")
	quit(0)
