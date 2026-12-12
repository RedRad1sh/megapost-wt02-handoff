extends SceneTree

const BUILDER_PATH := "res://world/gen/ResidentialInterior.gd"
var errors: Array[String] = []
var assembly_count: int = 0
var largest_parts: int = 0
var incremental_count: int = 0
var max_begin_usec: int = 0
var max_step_usec: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# Deliberately dynamic: the initial missing implementation must fail, not parse-error.
	if not FileAccess.file_exists(BUILDER_PATH):
		print("RESIDENTIAL FURNITURE FAIL: missing builder")
		quit(1)
		return
	var builder: Script = load(BUILDER_PATH) as Script
	if builder == null or not builder.can_instantiate():
		print("RESIDENTIAL FURNITURE FAIL: builder cannot load")
		quit(1)
		return
	await _test_incremental(builder)
	var layouts: Array = [[-1.275, 1.275], [-0.72, 1.83], [-1.83, 0.72], [-2.0, 2.0], [-0.72, 8.38], [-5.4, 3.7]]
	var variant_geometry: Dictionary = {}
	for layout in layouts:
		for seed in range(6):
			var room: Dictionary = {"left": layout[0], "right": layout[1], "back": -3.87, "front": -0.22, "height": 3.1 if seed % 2 == 0 else 3.25, "seed": seed}
			var before: String = JSON.stringify(room)
			var items: Array = builder.call("plan", room)
			_check(not items.is_empty(), "empty plan")
			_check(_plain(items), "plan contains non-serializable resources or engine types")
			_check(JSON.stringify(items) == JSON.stringify(builder.call("plan", room)), "plan is not deterministic")
			_check(before == JSON.stringify(room), "plan mutated room")
			var kinds: Array[String] = []
			var built: Node3D = Node3D.new()
			root.add_child(built)
			var signature: Array = []
			for item: Dictionary in items:
				kinds.append(str(item.get("kind", "")))
				if item.kind in ["kitchenette", "desk"] and absf(sin(float(item.yaw))) > 0.5:
					var front: Vector3 = Basis(Vector3.UP, float(item.yaw)) * Vector3.BACK
					var center_x: float = (float(room.left) + float(room.right)) * 0.5
					_check(front.x * (center_x - float(item.position[0])) > 0, "worktop front faces wall")
				_check(item.has("bounds"), "descriptor missing bounds")
				var count: int = built.get_child_count()
				builder.call("build_item", built, item, room)
				_check(built.get_child_count() == count + 1, "build_item must add exactly one assembly")
				if built.get_child_count() != count + 1:
					continue
				var assembly: Node3D = built.get_child(count) as Node3D
				var parts: int = int(assembly.get_meta("primitive_count", 0))
				largest_parts = maxi(largest_parts, parts)
				_check((parts > 3 or not assembly.find_children("CC0_*", "Node3D", true, false).is_empty()) and parts < 100, "assembly primitive budget: " + str(item.kind))
				var bounds: Array = item.bounds
				var declared := AABB(Vector3(bounds[0], bounds[1], bounds[2]), Vector3(bounds[3], bounds[4], bounds[5]))
				_check(_inside(declared, room), "descriptor outside room: " + str(item.kind))
				_check(not _corridor(declared), "descriptor blocks doorway: " + str(item.kind))
				var materials: Dictionary = {}
				_scan(assembly, Transform3D.IDENTITY, declared, room, signature, materials)
				_check(not materials.is_empty(), "assembly has no meshes")
				assembly_count += 1
			_check("bed" in kinds and "kitchenette" in kinds and "light" in kinds, "missing required furniture")
			_check(kinds.size() >= 6, "missing lived-in objects")
			_check_passage(built, items, room)
			# Compare actual geometry, not just palette/descriptor hashes.
			var fingerprint: int = hash(signature)
			if layout == layouts[0] and seed < 3:
				variant_geometry[seed] = fingerprint
			var rebuilt := Node3D.new()
			root.add_child(rebuilt)
			for item: Dictionary in items:
				builder.call("build_item", rebuilt, item, room)
			var second: Array = []
			_geometry_signature(rebuilt, Transform3D.IDENTITY, second)
			_check(fingerprint == hash(second), "geometry rebuild differs")
			built.free()
			rebuilt.free()
	_check(variant_geometry.size() == 3 and variant_geometry[0] != variant_geometry[1] and variant_geometry[1] != variant_geometry[2] and variant_geometry[0] != variant_geometry[2], "variants only change palette")
	# Allow queued rendering/physics resource release before engine teardown.
	await process_frame
	if errors.is_empty():
		print("RESIDENTIAL FURNITURE PASS: 36 rooms; %d assemblies; max %d primitives; bounds, corridor, materials, variants, rebuilds" % [assembly_count, largest_parts])
		print("INCREMENTAL PASS: %d jobs; exact sync snapshots, bounded node/material steps, completion, cancellation, texture manifest; headless max begin %dus, step %dus" % [incremental_count, max_begin_usec, max_step_usec])
	else:
		print("RESIDENTIAL FURNITURE FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

func _test_incremental(builder: Script) -> void:
	_check(builder.has_method("begin_item"), "missing incremental begin_item API")
	_check(builder.has_method("texture_paths"), "missing texture_paths API")
	if not builder.has_method("begin_item") or not builder.has_method("texture_paths"):
		return
	var paths: PackedStringArray = builder.call("texture_paths")
	var expected_paths := PackedStringArray()
	for role: String in ["steel_structural", "steel_dark", "steel_rust", "pipe_gunmetal", "painted_dirty", "painted_panel", "wall_board"]:
		for filename: String in ["albedo.jpg", "normal.jpg", "rough.jpg"]:
			var path: String = "res://assets/materials/" + role + "/" + filename
			if ResourceLoader.exists(path):
				expected_paths.append(path)
	_check(paths == expected_paths, "texture manifest differs from existing role textures")
	for seed in 3:
		for path: String in builder.model_paths({"left": -2.0, "right": 2.0, "seed": seed}):
			if not paths.has(path):
				paths.append(path)
	var preloaded: Array[Resource] = []
	for path: String in paths:
		_check(ResourceLoader.load_threaded_request(path) == OK, "texture preload request failed")
	for path: String in paths:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await process_frame
		_check(ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED, "texture preload failed")
		preloaded.append(ResourceLoader.load_threaded_get(path))
	for seed in 3:
		var room := {"left": -2.0, "right": 2.0, "height": 3.1, "seed": seed}
		for item: Dictionary in builder.call("plan", room):
			var incremental := Node3D.new()
			var synchronous := Node3D.new()
			root.add_child(incremental)
			root.add_child(synchronous)
			var begin_started: int = Time.get_ticks_usec()
			var job: RefCounted = builder.call("begin_item", incremental, item, room)
			max_begin_usec = maxi(max_begin_usec, Time.get_ticks_usec() - begin_started)
			_check(job != null and job.has_method("step"), "begin_item must return a step job")
			_check(incremental.get_child_count() == 1, "begin_item must add exactly one assembly")
			var assembly: Node = incremental.get_child(0)
			_check(assembly.get_child_count() == 0, "begin_item eagerly built nodes")
			_check(not incremental.has_meta("_residential_palette"), "begin_item eagerly created materials")
			var step_started: int = Time.get_ticks_usec()
			var done: bool = job.call("step")
			max_step_usec = maxi(max_step_usec, Time.get_ticks_usec() - step_started)
			if item.kind == "bed":
				_check(not done, "first default step finished bed")
			var steps: int = 1
			var growth_steps: int = 1 if assembly.get_child_count() > 0 else 0
			while not done and steps < 2000:
				var old_nodes: int = assembly.get_child_count()
				var old_materials: int = (incremental.get_meta("_residential_palette", {}) as Dictionary).size()
				step_started = Time.get_ticks_usec()
				done = job.call("step", 1 if steps % 2 == 0 else 2000)
				max_step_usec = maxi(max_step_usec, Time.get_ticks_usec() - step_started)
				var added: int = assembly.get_child_count() - old_nodes
				_check(added <= 1, "step added multiple surfaces or bodies")
				_check((incremental.get_meta("_residential_palette", {}) as Dictionary).size() - old_materials <= 1, "step created multiple materials")
				if added > 0:
					growth_steps += 1
				steps += 1
			incremental_count += 1
			_check(done, "incremental job did not complete: " + str(item.kind))
			_check(growth_steps >= (1 if item.kind == "reference_model" else 2), "nodes not built across steps: " + str(item.kind))
			builder.call("build_item", synchronous, item, room)
			var actual: Array = []
			var expected: Array = []
			_snapshot(incremental.get_child(0), actual)
			_snapshot(synchronous.get_child(0), expected)
			_check(actual == expected, "incremental geometry/materials/colliders differ: " + str(item.kind))
			_check(bool(job.call("step")), "completed job is not idempotent")
			var repeated: Array = []
			_snapshot(assembly, repeated)
			_check(actual == repeated, "completed step changed geometry")
			incremental.free()
			synchronous.free()
			_check(bool(job.call("step")), "freed owner job did not terminate")
			job = null
		var bed: Dictionary = builder.call("plan", room)[0]
		for stop_after in [0, 1, 12, 40]:
			var owner := Node3D.new()
			root.add_child(owner)
			var cancelled: RefCounted = builder.call("begin_item", owner, bed, room)
			for i in stop_after:
				cancelled.call("step", 1)
			owner.free()
			_check(bool(cancelled.call("step")), "cancelled job did not terminate")
			var reference: WeakRef = weakref(cancelled)
			cancelled = null
			_check(reference.get_ref() == null, "cancelled job retained itself")

func _snapshot(node: Node, result: Array) -> void:
	result.append([node.get_class(), "" if node is CollisionShape3D else str(node.name), (node as Node3D).transform, node.get_meta("primitive_count", 0)])
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for surface in mi.mesh.get_surface_count():
			result.append(mi.mesh.surface_get_arrays(surface))
		for surface in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(surface) as StandardMaterial3D
			result.append([mat.resource_name, mat.albedo_color, mat.uv1_scale, mat.metallic, mat.normal_enabled, mat.emission_enabled])
			for texture: Texture2D in [mat.albedo_texture, mat.normal_texture, mat.roughness_texture]:
				result.append(texture.get_image().get_data() if texture != null else null)
	if node is CollisionShape3D:
		result.append((node.shape as BoxShape3D).size)
	if node is OmniLight3D:
		result.append([node.light_color, node.light_energy, node.omni_range, node.shadow_enabled])
	for child: Node in node.get_children():
		_snapshot(child, result)

func _check(ok: bool, message: String) -> void:
	if not ok and not errors.has(message):
		errors.append(message)

func _plain(value: Variant) -> bool:
	if value is Dictionary:
		for key: Variant in value:
			if not key is String or not _plain(value[key]):
				return false
		return true
	if value is Array:
		for entry: Variant in value:
			if not _plain(entry):
				return false
		return true
	return typeof(value) in [TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING]

func _inside(a: AABB, room: Dictionary) -> bool:
	return a.position.x >= float(room.left) - 0.001 and a.end.x <= float(room.right) + 0.001 and a.position.y >= -0.001 and a.end.y <= float(room.height) + 0.001 and a.position.z >= -3.871 and a.end.z <= -0.219

func _corridor(a: AABB) -> bool:
	return a.position.x < 0.6 - 0.001 and a.end.x > -0.6 + 0.001 and a.position.z < 0.0 and a.end.z > -1.65 + 0.001

func _scan(node: Node, xf: Transform3D, declared: AABB, room: Dictionary, signature: Array, materials: Dictionary, paper: bool = false) -> void:
	if node is Node3D:
		xf = xf * (node as Node3D).transform
	paper = paper or str(node.name).begins_with("ResidentialNote")
	_check(node.get_script() == null or (paper and node.get_script().resource_path == "res://world/interactables/RareNoteAndNPC.gd"), "furniture has unexpected active script")
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		for surface in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(surface) as StandardMaterial3D
			_check(mat != null and (paper or mat.albedo_texture != null), "untextured furniture material")
			_check(paper or mi.material_override == null or not materials.has(mat), "material not combined within procedural assembly")
			materials[mat] = true
			var arrays: Array = mi.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			_check(paper or (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() == vertices.size(), "missing texture coordinates")
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			for vertex: Vector3 in vertices:
				var point: Vector3 = xf * vertex
				signature.append(point)
				_check(declared.grow(0.002).has_point(point), "mesh exceeds descriptor: " + str(node.get_parent().name))
				_check(_inside(AABB(point, Vector3.ZERO), room), "mesh outside room")
			var count: int = vertices.size() if indices.is_empty() else indices.size()
			for i in range(0, count, 3):
				var a := AABB(xf * vertices[i if indices.is_empty() else indices[i]], Vector3.ZERO)
				for j in range(1, 3):
					a = a.expand(xf * vertices[i + j if indices.is_empty() else indices[i + j]])
				_check(not _corridor(a), "mesh intrudes doorway")
	if node is CollisionShape3D:
		var cs: CollisionShape3D = node as CollisionShape3D
		_check(cs.shape is BoxShape3D, "unexpected complex collider")
		if cs.shape is BoxShape3D:
			var size: Vector3 = (cs.shape as BoxShape3D).size
			var a: AABB = xf * AABB(-size * 0.5, size)
			_check(_inside(a, room) and declared.grow(0.002).encloses(a), "collider outside bounds")
			_check(not _corridor(a), "collider blocks doorway")
	for child in node.get_children():
		_scan(child, xf, declared, room, signature, materials, paper)

# Flood the production courier's 0.84 m diameter through furniture colliders.
func _check_passage(built: Node3D, items: Array, room: Dictionary) -> void:
	var obstacles: Array[AABB] = []
	for cs: CollisionShape3D in built.find_children("*", "CollisionShape3D", true, false):
		var shape: BoxShape3D = cs.shape as BoxShape3D
		var box: AABB = cs.global_transform * AABB(-shape.size * 0.5, shape.size)
		if box.position.y < 1.8 and box.end.y > 0.05:
			obstacles.append(box)
	var reached: Dictionary = {}
	var queue: Array[Vector2i] = [Vector2i(0, -7)]
	reached[queue[0]] = true
	var index: int = 0
	while index < queue.size():
		var cell: Vector2i = queue[index]
		index += 1
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if reached.has(next):
				continue
			var p := Vector2(next.x * 0.1, next.y * 0.1)
			if p.x < float(room.left) + 0.42 or p.x > float(room.right) - 0.42 or p.y < -3.45 or p.y > -0.64:
				continue
			var clear: bool = true
			for obstacle: AABB in obstacles:
				if p.x > obstacle.position.x - 0.42 and p.x < obstacle.end.x + 0.42 and p.y > obstacle.position.z - 0.42 and p.y < obstacle.end.z + 0.42:
					clear = false
					break
			if clear:
				reached[next] = true
				queue.append(next)
	for item: Dictionary in items:
		if item.kind not in ["bed", "kitchenette", "desk"]:
			continue
		var accessible: bool = false
		var b: Array = item.bounds
		for cell: Vector2i in reached:
			var x: float = cell.x * 0.1
			var z: float = cell.y * 0.1
			var dx: float = maxf(maxf(float(b[0]) - x, x - float(b[0]) - float(b[3])), 0.0)
			var dz: float = maxf(maxf(float(b[2]) - z, z - float(b[2]) - float(b[5])), 0.0)
			if Vector2(dx, dz).length() < 0.65:
				accessible = true
		_check(accessible, "standing passage cannot reach %s room=%s" % [item.kind, room])

func _geometry_signature(node: Node, xf: Transform3D, result: Array) -> void:
	if node is Node3D:
		xf = xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mesh: Mesh = (node as MeshInstance3D).mesh
		for surface in mesh.get_surface_count():
			var vertices: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for vertex: Vector3 in vertices:
				result.append(xf * vertex)
	for child in node.get_children():
		_geometry_signature(child, xf, result)
