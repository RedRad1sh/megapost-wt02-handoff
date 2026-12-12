extends SceneTree
## Сравнение геометрии и коллизий WorldBatch с эталоном до оптимизации.

const FIXTURE := "res://tools/fixtures/world_batch_geometry.json"
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func digest(value: Variant) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(value))
	return context.finish().hex_encode()

func compare_varied_boxes() -> void:
	# Независимое сравнение со старой реализацией на детерминированных поворотах,
	# отражениях, масштабах и отрицательных размерах, а не только на 6 примерах.
	var reference = load("res://tools/fixtures/world_batch_reference.gd")
	var current = load("res://core/WorldBatch.gd")
	var surfaces := [SurfaceTool.new(), SurfaceTool.new()]
	for st: SurfaceTool in surfaces:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var random := RandomNumberGenerator.new()
	random.seed = 783191
	for i in 300:
		var pos := Vector3(random.randf_range(-2400, 2400), random.randf_range(-500, 500), random.randf_range(-2400, 2400))
		var size := Vector3(random.randf_range(0.02, 14), random.randf_range(0.02, 14), random.randf_range(0.02, 14))
		if i % 9 == 0:
			size.y = -size.y
		var basis := Basis.from_euler(Vector3(random.randf_range(-PI, PI), random.randf_range(-PI, PI), random.randf_range(-PI, PI)))
		basis = basis.scaled(Vector3(-1.0 if i % 7 == 0 else 1.0, 0.7 if i % 4 == 0 else 1.0, 1.3 if i % 3 == 0 else 1.0))
		var xf := Transform3D(basis, pos)
		reference._append_box(surfaces[0], xf, size)
		current._append_box(surfaces[1], xf, size)
	var arrays: Array = []
	for st: SurfaceTool in surfaces:
		st.generate_tangents()
		arrays.append(st.commit().surface_get_arrays(0))
	for pair: Array in [["vertices", Mesh.ARRAY_VERTEX], ["normals", Mesh.ARRAY_NORMAL], ["tangents", Mesh.ARRAY_TANGENT], ["colors", Mesh.ARRAY_COLOR], ["uv", Mesh.ARRAY_TEX_UV], ["indices", Mesh.ARRAY_INDEX]]:
		if digest(arrays[0][pair[1]]) != digest(arrays[1][pair[1]]):
			errors.append("varied boxes mismatch: " + pair[0])

func run() -> void:
	compare_varied_boxes()
	var batch = load("res://core/WorldBatch.gd").new()
	var host := Node3D.new()
	root.add_child(host)
	var materials: Array[StandardMaterial3D] = [StandardMaterial3D.new(), StandardMaterial3D.new()]
	var entries := [
		[Vector3(1.25, 4.5, -5.75), Vector3(3.1, 1.2, 4.7), Basis.IDENTITY, true, 0],
		[Vector3(-32.4, -5.3, 81.2), Vector3(0.17, 6.4, 1.3), Basis(Vector3.UP, 0.47), true, 0],
		[Vector3(26.2, 7.3, -11.1), Vector3(2.0, 1.7, 3.6), Basis(Vector3.RIGHT, -0.62) * Basis(Vector3.UP, 0.79), false, 0],
		[Vector3(-3.0, 0.5, 1.0), Vector3(0.4, 0.8, 9.2), Basis(Vector3.FORWARD, 0.9), true, 1],
		[Vector3(14.0, -8.0, 2.0), Vector3(7.1, 0.2, 0.3), Basis(Vector3.UP, 1.5707963267948966), false, 1],
		[Vector3(24.0, 0.0, 24.0), Vector3(4.7, 3.3, 0.25), Basis(Vector3.UP, 0.24) * Basis(Vector3.FORWARD, -0.2), true, 1],
	]
	for item: Array in entries:
		batch.box(item[0], item[1], materials[item[4]], item[3], item[2])
	batch.collider(Vector3(4, 5, 6), Vector3(2, 3, 4), Basis(Vector3.UP, 0.3))
	var stats: Dictionary = batch.commit(host)
	var incremental = load("res://core/WorldBatch.gd").new()
	var synchronous = load("res://core/WorldBatch.gd").new()
	for repeat in 4:
		for item: Array in entries:
			var position: Vector3 = item[0] + Vector3.RIGHT * float(repeat) * 10.0
			incremental.box(position, item[1], materials[item[4]], item[3], item[2])
			synchronous.box(position, item[1], materials[item[4]], item[3], item[2])
	incremental.collider(Vector3(4, 5, 6), Vector3(2, 3, 4), Basis(Vector3.UP, 0.3))
	synchronous.collider(Vector3(4, 5, 6), Vector3(2, 3, 4), Basis(Vector3.UP, 0.3))
	var parity_host := Node3D.new()
	root.add_child(parity_host)
	var parity_stats: Dictionary = synchronous.commit(parity_host)
	var sliced := Node3D.new()
	root.add_child(sliced)
	var job = incremental.begin_commit(sliced)
	var complete := false
	var slices := 0
	for _i in 64:
		slices += 1
		if job.step(1):
			complete = true
			break
	if not complete or job.stats != parity_stats or slices < 3:
		errors.append("incremental commit did not suspend within a material or preserve batch counts")
	var expected_children := parity_host.get_children()
	var actual_children := sliced.get_children()
	if expected_children.size() != actual_children.size():
		errors.append("incremental commit changed generated child count")
	else:
		for i in expected_children.size():
			var expected: Node = expected_children[i]
			var got: Node = actual_children[i]
			if expected is MeshInstance3D and got is MeshInstance3D:
				if expected.material_override != got.material_override or digest(expected.mesh.surface_get_arrays(0)) != digest(got.mesh.surface_get_arrays(0)):
					errors.append("incremental commit changed mesh attributes or material")
			elif expected is StaticBody3D and got is StaticBody3D:
				if expected.get_child_count() != got.get_child_count():
					errors.append("incremental commit changed collision shape count")
				else:
					for j in expected.get_child_count():
						var want := expected.get_child(j) as CollisionShape3D
						var shape := got.get_child(j) as CollisionShape3D
						if want.transform != shape.transform or want.shape.size != shape.shape.size:
							errors.append("incremental commit changed collision geometry")
			else:
				errors.append("incremental commit changed child types")
	sliced.free()
	parity_host.free()
	var actual := {"stats": stats, "materials": [], "colliders": []}
	for material: StandardMaterial3D in materials:
		var matches: Array[MeshInstance3D] = []
		for child in host.get_children():
			if child is MeshInstance3D and child.material_override == material:
				matches.append(child)
		if matches.size() != 1:
			errors.append("material group mesh count %d" % matches.size())
			continue
		var mesh: Mesh = matches[0].mesh
		var arrays: Array = mesh.surface_get_arrays(0)
		var attributes := {}
		for pair: Array in [["vertices", Mesh.ARRAY_VERTEX], ["normals", Mesh.ARRAY_NORMAL], ["tangents", Mesh.ARRAY_TANGENT], ["colors", Mesh.ARRAY_COLOR], ["uv", Mesh.ARRAY_TEX_UV], ["indices", Mesh.ARRAY_INDEX]]:
			attributes[pair[0]] = {"count": 0 if arrays[pair[1]] == null else arrays[pair[1]].size(), "sha256": digest(arrays[pair[1]])}
		actual.materials.append(attributes)
	var body := host.get_node_or_null("ChunkCollision")
	if body == null:
		errors.append("missing collision body")
	else:
		for shape: CollisionShape3D in body.get_children():
			actual.colliders.append({"transform": digest(shape.transform), "size": digest(shape.shape.size)})
	var record := OS.get_cmdline_user_args().has("--record")
	if record:
		var file := FileAccess.open(FIXTURE, FileAccess.WRITE)
		file.store_string(JSON.stringify(actual, "\t", true) + "\n")
		file.close()
		print("WORLD BATCH BASELINE RECORDED: ", FIXTURE)
	else:
		if not FileAccess.file_exists(FIXTURE):
			errors.append("baseline fixture missing")
		else:
			var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
			# JSON численно нормализует int/float; вложенные словари сравниваем по содержимому.
			var normalized: Variant = JSON.parse_string(JSON.stringify(actual, "", true))
			for group in ["stats", "materials", "colliders"]:
				if expected == null or JSON.stringify(expected.get(group), "", true) != JSON.stringify(normalized.get(group), "", true):
					errors.append("baseline mismatch: " + group + " actual=" + JSON.stringify(actual[group]))
	host.free()
	if errors.is_empty():
		print("WORLD BATCH GEOMETRY PASS")
		quit(0)
	else:
		print("WORLD BATCH GEOMETRY FAIL: ", "; ".join(errors))
		quit(1)
