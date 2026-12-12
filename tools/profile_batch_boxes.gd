extends SceneTree
## Парный замер на одинаковых коробках; порядок версий меняется каждый прогон.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var versions := [load("res://tools/fixtures/world_batch_reference.gd"), load("res://core/WorldBatch.gd")]
	var transforms: Array[Transform3D] = []
	var sizes: Array[Vector3] = []
	for i in 300:
		var pos := Vector3(float(i % 19) * 3.7, float(i % 7) * 2.4, float(i % 13) * -4.3)
		var size := Vector3(0.35 + float(i % 5), 0.5 + float(i % 7), 0.7 + float(i % 11))
		var basis := Basis(Vector3.UP, 0.17 * float(i % 4)) * Basis(Vector3.RIGHT, 0.21 * float(i % 3))
		transforms.append(Transform3D(basis, pos))
		sizes.append(size)
	var times: Array = [[], []]
	var totals: Array = [[], []]
	for repeat in 16:
		for order in 2:
			var version: int = (repeat + order) % 2
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			var start := Time.get_ticks_usec()
			for i in transforms.size():
				versions[version]._append_box(surface, transforms[i], sizes[i])
			var appended := Time.get_ticks_usec()
			surface.generate_tangents()
			var mesh := surface.commit()
			var finish := Time.get_ticks_usec()
			if mesh.surface_get_array_len(0) != 10800:
				printerr("Unexpected vertex count")
				quit(1)
				return
			if repeat > 1:
				times[version].append((appended - start) / 1000.0)
				totals[version].append((finish - start) / 1000.0)
			print("BATCH AB repeat=%d version=%s append_ms=%.3f total_ms=%.3f" % [repeat, "reference" if version == 0 else "current", (appended - start) / 1000.0, (finish - start) / 1000.0])
	for values: Array in times:
		values.sort()
	for values: Array in totals:
		values.sort()
	print("BATCH AB MEDIAN reference_append=%.3f current_append=%.3f reference_total=%.3f current_total=%.3f samples=14" % [(times[0][6] + times[0][7]) * 0.5, (times[1][6] + times[1][7]) * 0.5, (totals[0][6] + totals[0][7]) * 0.5, (totals[1][6] + totals[1][7]) * 0.5])
	quit(0)
