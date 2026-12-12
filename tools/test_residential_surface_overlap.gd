extends SceneTree
## Проверяет грань фундамента, пол без z-fighting и исходные коллизии при четырёх поворотах.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var cluster_script = load("res://world/gen/ResidentialCluster.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	var mats = load("res://world/WorldMaterials.gd")
	var errors: Array[String] = []
	var cases := 0
	for origin: Vector3 in [Vector3.ZERO, Vector3(24, 8, -96)]:
		for turns in 4:
			var host := Node3D.new()
			root.add_child(host)
			var batch = batch_script.new()
			var cluster = cluster_script.new()
			cluster.build(host, batch, origin, {"turns": turns})
			var basis := Basis(Vector3.UP, float(turns) * PI * 0.5)
			for x: float in [-4.5, -3.0, 0.0, 3.0, 7.0]:
				for z: float in [-7.4, -6.2, -4.8, -4.1]:
					_check_floor_point(batch, origin, basis, x, z, turns, errors)
			var foundation_found := false
			for item: Array in batch._boxes.get(mats.concrete_dark(), []):
				var xf: Transform3D = item[0]
				var size: Vector3 = item[1]
				if xf.origin.is_equal_approx(origin + basis * Vector3(1.25, -0.25, -5.6)) and size.is_equal_approx(Vector3(13.25, 0.5, 4.8)) and xf.basis.is_equal_approx(basis):
					foundation_found = true
			if not foundation_found:
				errors.append("turns=%d visible foundation or its original dimensions missing" % turns)
			var collision_found := false
			var floor_collision_found := false
			for item: Array in batch._shapes:
				var xf: Transform3D = item[0]
				var size: Vector3 = item[1]
				if xf.origin.is_equal_approx(origin + basis * Vector3(1.25, -0.25, -5.6)) and size.is_equal_approx(Vector3(13.25, 0.5, 4.8)) and xf.basis.is_equal_approx(basis):
					collision_found = true
				if xf.origin.is_equal_approx(origin + basis * Vector3(1.3, -0.13, -5.6)) and size.is_equal_approx(Vector3(13.2, 0.26, 4.7)) and xf.basis.is_equal_approx(basis):
					floor_collision_found = true
			if not collision_found:
				errors.append("turns=%d foundation collider changed" % turns)
			if not floor_collision_found:
				errors.append("turns=%d apartment floor collider changed" % turns)
			cases += 1
			host.queue_free()
			await process_frame
			await physics_frame
	if cases != 8:
		errors.append("incomplete coverage")
	print("RESIDENTIAL FLOOR OVERLAP PASS: %d cases" % cases if errors.is_empty() else "RESIDENTIAL FLOOR OVERLAP FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

func _check_floor_point(batch, origin: Vector3, basis: Basis, x: float, z: float, turns: int, errors: Array[String]) -> void:
	var inv := basis.inverse()
	var top_count := 0
	var top_height := -INF
	for mat: Material in batch._boxes:
		for item: Array in batch._boxes[mat]:
			var xf: Transform3D = item[0]
			var size: Vector3 = item[1]
			if size.x * size.z < 60.0 or not (inv * xf.basis).is_equal_approx(Basis.IDENTITY):
				continue
			var local: Vector3 = inv * (xf.origin - origin)
			var top := local.y + size.y * 0.5
			if top > 0.011 or top < -0.001 or absf(local.x - x) >= size.x * 0.5 - 0.001 or absf(local.z - z) >= size.z * 0.5 - 0.001:
				continue
			if top > top_height + 0.001:
				top_height = top
				top_count = 1
			elif absf(top - top_height) < 0.001:
				top_count += 1
	if top_count != 1 or absf(top_height - 0.01) > 0.001:
		errors.append("turns=%d floor (%s,%s) has %d top faces at y=%s" % [turns, x, z, top_count, top_height])
