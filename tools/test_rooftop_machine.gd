extends SceneTree
## Проверяет фактический габарит агрегата, опору на верхнюю плиту и результат commit.
## Это проверка геометрии и коллизии, не визуальная приёмка.

var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var gen = load("res://world/gen/BuildingGen.gd")
	var catalog = load("res://world/gen/ModuleCatalog.gd")
	var lib = load("res://core/MegaMeshLib.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	var mats = load("res://world/WorldMaterials.gd")
	var cases := 0
	for kind: String in ["corpus", "tower"]:
		for seed_value: int in [1, 2, 3, 11, 29, 77]:
			for origin: Vector3 in [Vector3.ZERO, Vector3(24, 8, -96)]:
				var host := Node3D.new()
				host.position = origin
				root.add_child(host)
				var batch = batch_script.new()
				var ctx := {"node": host, "ports": [], "ladders": [], "elevators": [], "modules": [], "stage": 5, "seed": seed_value, "size": Vector3(24, 8, 24)}
				if kind == "corpus":
					gen._corpus(batch, ctx)
				else:
					gen._tower(batch, ctx)
				var machine_id := "mach_b"
				if kind == "corpus":
					var h: int = gen._Grid.hash3(Vector3i(seed_value, 1, 0), 71)
					machine_id = "mach_a" if h % 2 == 0 else "mach_b"
				var path: String = catalog.info(machine_id)["path"]
				var entry: Dictionary = lib.entry(path)
				var mesh: Mesh = entry["mesh"]
				var roofs: Array[AABB] = []
				var roof_y := -INF
				for item: Array in batch._boxes.get(mats.concrete_dark(), []):
					var xf: Transform3D = item[0]
					var size: Vector3 = item[1]
					if not is_equal_approx(size.y, 0.7) or size.x < 4.0 or size.z < 4.0:
						continue
					var bounds: AABB = xf * AABB(-size * 0.5, size)
					if bounds.end.y > roof_y + 0.001:
						roof_y = bounds.end.y
						roofs.clear()
					if absf(bounds.end.y - roof_y) < 0.001:
						roofs.append(bounds)
				var placed: Array[AABB] = []
				for key in batch._instances:
					var group: Dictionary = batch._instances[key]
					if str(group["path"]) != path:
						continue
					for xf: Transform3D in group["xforms"]:
						var bounds: AABB = xf * mesh.get_aabb()
						placed.append(bounds)
						var footprint := Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)
						var supported := false
						for roof: AABB in roofs:
							var roof_rect := Rect2(roof.position.x, roof.position.z, roof.size.x, roof.size.z)
							if roof_rect.grow(0.001).encloses(footprint) and absf(bounds.position.y - roof.end.y) < 0.01:
								supported = true
						if not supported:
							errors.append("%s seed=%d origin=%s unsupported mesh footprint=%s bottom=%.4f roof=%.4f" % [kind, seed_value, origin, footprint, bounds.position.y, roof_y])
				if placed.size() != 1 or roofs.is_empty():
					errors.append("%s seed=%d machines=%d roof_slabs=%d" % [kind, seed_value, placed.size(), roofs.size()])
				batch.commit(host)
				await physics_frame
				await physics_frame
				for bounds: AABB in placed:
					var target := AABB(bounds.position + origin, bounds.size)
					var rendered := false
					for child in host.get_children():
						if not child is MultiMeshInstance3D:
							continue
						var mm: MultiMesh = child.multimesh
						if mm.mesh != mesh:
							continue
						for index in mm.instance_count:
							var actual: AABB = (child.global_transform * mm.get_instance_transform(index)) * mesh.get_aabb()
							if kind == "corpus" and seed_value == 1 and origin == Vector3.ZERO:
								print("COMMITTED DIAGNOSTIC actual=", actual, " target=", target, " transform=", mm.get_instance_transform(index), " roofs=", roofs)
							if actual.position.is_equal_approx(target.position) and actual.size.is_equal_approx(target.size):
								rendered = true
					if not rendered:
						errors.append("%s seed=%d committed full mesh/transform missing" % [kind, seed_value])
					var collider := false
					for child in host.get_node("ChunkCollision").get_children():
						var shape: BoxShape3D = child.shape
						var actual: AABB = child.global_transform * AABB(-shape.size * 0.5, shape.size)
						if actual.position.is_equal_approx(target.position) and actual.size.is_equal_approx(target.size):
							collider = true
					if not collider:
						errors.append("%s seed=%d original machine collider missing" % [kind, seed_value])
				cases += 1
				host.queue_free()
				await process_frame
				await physics_frame
	if cases != 24:
		errors.append("incomplete coverage: %d" % cases)
	print("ROOFTOP MACHINE PASS: %d cases" % cases if errors.is_empty() else "ROOFTOP MACHINE FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
