extends SceneTree
## Повторные станции должны разделять меши; исходные атрибуты проверяются по baseline.

var failures: Array[String] = []
const FIXTURE := "res://tools/fixtures/station_profiles.json"

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func digest(mesh: Mesh) -> String:
	var arrays: Array = mesh.surface_get_arrays(0)
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR, Mesh.ARRAY_INDEX]:
		context.update(var_to_bytes(arrays[slot]))
	return context.finish().hex_encode()

func build(kit_script: GDScript, origin: Vector3, height: float = 26.0) -> Node3D:
	var kit = kit_script.new()
	if kit.has_method("set_origin"):
		kit.set_origin(origin)
	var local_origin := Vector3.ZERO if kit.has_method("set_origin") else origin
	var host := Node3D.new()
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			kit.pylon(local_origin + Vector3(sx * 11.5, 12, sz * 11.5), height)
	for dir: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		kit.portal(local_origin + dir * 10.55, dir)
	kit.commit(host)
	return host

func run() -> void:
	var kit_script = load("res://world/gen/StationStructureKit.gd")
	var a := build(kit_script, Vector3.ZERO)
	var observed: Array = []
	for child in a.get_children():
		observed.append({"digest": digest(child.mesh), "vertices": child.mesh.surface_get_array_len(0)})
	if "--record" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(FIXTURE.get_base_dir())
		var f := FileAccess.open(FIXTURE, FileAccess.WRITE)
		f.store_string(JSON.stringify(observed, "\t"))
		f.close()
		print("STATION CACHE BASELINE ", observed)
		a.free()
		quit(0)
		return
	var fixture: Array = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	for i in mini(observed.size(), fixture.size()):
		check(str(observed[i]["digest"]) == str(fixture[i]["digest"]) and int(observed[i]["vertices"]) == int(fixture[i]["vertices"]), "canonical surface %d differs: %s vs %s" % [i, observed[i], fixture[i]])
	check(observed.size() == fixture.size(), "canonical surface count differs")
	var b := build(kit_script, Vector3.ZERO)
	check(a.get_child_count() == b.get_child_count(), "surface count changed")
	for i in a.get_child_count():
		check(a.get_child(i).mesh == b.get_child(i).mesh, "identical station retessellated surface %d" % i)
	var translated := Vector3(192, 24, -96)
	var c := build(kit_script, translated)
	for i in a.get_child_count():
		var first := a.get_child(i) as MeshInstance3D
		var moved := c.get_child(i) as MeshInstance3D
		check(first.mesh == moved.mesh, "translated station retessellated surface %d" % i)
		check(moved.position.is_equal_approx(translated), "cached mesh not placed at requested origin")
		check(first.material_override == moved.material_override, "cached material changed")
	var distinct := build(kit_script, Vector3.ZERO, 30.0)
	check(a.get_child(0).mesh != distinct.get_child(0).mesh, "different height reused wrong geometry")
	check(a.get_child(0).mesh.get_aabb() != distinct.get_child(0).mesh.get_aabb(), "height did not affect geometry")
	var saved_mesh: Mesh = a.get_child(0).mesh
	a.free()
	b.free()
	c.free()
	distinct.free()
	var after_free := build(kit_script, Vector3.ZERO)
	check(after_free.get_child(0).mesh == saved_mesh, "unloading station discarded reusable mesh")
	after_free.free()
	# Проверка интеграции CellBuilder: переносится весь профиль, не только API набора.
	var builder = load("res://world/gen/CellBuilder.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	for lift in [false, true]:
		var pair: Array[Node3D] = []
		var shapes: Array = []
		for origin: Vector3 in [Vector3.ZERO, translated]:
			var host := Node3D.new()
			var batch = batch_script.new()
			builder._build_full_platform(host, batch, Vector3i.ZERO, origin, Vector3(8, 0, 8), lift, Vector3(-8, 0, -8), 24.0)
			pair.append(host)
			shapes.append(batch._shapes.duplicate(true))
		var profiles_a := pair[0].get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D)
		var profiles_b := pair[1].get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D)
		check(profiles_a.size() == 4 and profiles_b.size() == 4, "builder station lost profile surfaces")
		for i in mini(profiles_a.size(), profiles_b.size()):
			check(profiles_a[i].mesh == profiles_b[i].mesh, "CellBuilder did not share local station mesh")
			check(profiles_b[i].position.is_equal_approx(translated), "CellBuilder profile displaced")
		check(shapes[0].size() == shapes[1].size(), "translated station lost colliders")
		for i in mini(shapes[0].size(), shapes[1].size()):
			var original: Transform3D = shapes[0][i][0]
			var moved: Transform3D = shapes[1][i][0]
			check(moved.origin.is_equal_approx(original.origin + translated) and moved.basis.is_equal_approx(original.basis) and shapes[0][i][1] == shapes[1][i][1], "translated station collider changed")
		for host in pair:
			host.free()
	# Кэш не должен расти с числом посещённых раскладок; вытеснение не портит живые меши.
	if kit_script.get("_mesh_cache") != null:
		var original_digest := digest(saved_mesh)
		for variant in 36:
			var unique = kit_script.new()
			unique.portal(Vector3(variant, 0, 0), Vector3.BACK)
			var temp := Node3D.new()
			unique.commit(temp)
			temp.free()
		check((kit_script.get("_mesh_cache") as Dictionary).size() <= 32, "station cache grows without bound")
		check(digest(saved_mesh) == original_digest, "cache eviction mutated a live mesh")
		var rebuilt := build(kit_script, Vector3.ZERO)
		check(digest(rebuilt.get_child(0).mesh) == original_digest, "evicted station rebuild changed geometry")
		rebuilt.free()
	if failures.is_empty():
		print("STATION CACHE PASS")
		quit(0)
	else:
		print("STATION CACHE FAIL: ", "; ".join(failures))
		quit(1)
