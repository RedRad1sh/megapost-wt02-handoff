extends SceneTree
## godot --headless --fixed-fps 60 -s tools/BenchCityStreaming.gd
## High preset at the city spawn, without hysteresis or protected destinations.
## Off-tree CPU samples include construction and finish(). Counts cover only
## instanced boxes and cylinders, before frustum culling. Not a frame rate.
const Job := preload("res://world/city/ChunkJob.gd")
const C := Job.C
const SLICE_US := 2000

var focus: Vector3
var totals := Vector2i.ZERO

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var streamer: Node3D = load("res://world/WorldStreamer.gd").new()
	focus = streamer.spawn_point()
	streamer.free()
	Job.Parts.material()
	print("City seed=", C.SEED, " focus=", focus, " slice_us=", SLICE_US)
	for kind in [Job.Kind.MASS_NEAR, Job.Kind.WALK, Job.Kind.MASS_FAR]:
		_sample(kind)
	print("City triangles raw=", totals.x, " in_range=", totals.y)
	quit()

func _sample(kind: int) -> void:
	var times: Array[int] = []
	var chunks := 0
	var solids := 0
	var triangles := Vector2i.ZERO
	var width := C.LOT * C.CHUNK_LOTS
	var pos := Vector2(focus.x, focus.z)
	var center := Vector2i(((pos + Vector2.ONE * (C.LOT * 0.5)) / width).floor())
	var reach := ceili(C.MASS_FAR_ENTER / width) + 1
	var band := floori(float(Job.P.tier_of(focus.y)) / C.BAND_TIERS)
	var span := C.WALK_BANDS if kind == Job.Kind.WALK else 0
	for x in range(center.x - reach, center.x + reach + 1):
		for z in range(center.y - reach, center.y + reach + 1):
			var corner := Vector2(x, z) * width - Vector2.ONE * (C.LOT * 0.5)
			var d := pos.distance_to(pos.clamp(corner, corner + Vector2.ONE * width))
			if kind == Job.Kind.MASS_FAR and (d < C.MASS_NEAR_ENTER or d >= C.MASS_FAR_ENTER): continue
			if kind == Job.Kind.MASS_NEAR and d >= C.MASS_NEAR_ENTER: continue
			if kind == Job.Kind.WALK and d >= C.WALK_ENTER: continue
			for offset in range(-span, span + 1):
				var y := band + offset if kind == Job.Kind.WALK else 0
				var start := Time.get_ticks_usec()
				var job := Job.new(kind, Vector3i(x, y, z))
				while not job.step(start + SLICE_US):
					times.append(Time.get_ticks_usec() - start)
					start = Time.get_ticks_usec()
				var chunk := job.finish()
				times.append(Time.get_ticks_usec() - start)
				chunks += 1
				solids += job._solids.size()
				triangles += _count(chunk, Transform3D.IDENTITY)
				chunk.free()
	times.sort()
	totals += triangles
	print(Job.Kind.keys()[kind], " chunks=", chunks, " solids=", solids,
		" raw=", triangles.x, " in_range=", triangles.y, " total_ms=", times.reduce(_sum, 0) / 1000.0,
		" p95_ms=", times[ceili(times.size() * 0.95) - 1] / 1000.0, " max_ms=", times.back() / 1000.0)

func _sum(a: int, b: int) -> int:
	return a + b

func _count(node: Node, parent_xf: Transform3D) -> Vector2i:
	var xf := parent_xf
	if node is Node3D:
		xf = node.transform if node.top_level else parent_xf * node.transform
	var result := Vector2i.ZERO
	if node is MultiMeshInstance3D and node.multimesh != null:
		var mm: MultiMesh = node.multimesh
		var mesh := mm.mesh
		var faces := 0
		if mesh is BoxMesh:
			faces = 12 * mm.instance_count
		elif mesh is CylinderMesh:
			var caps := int(mesh.cap_top) + int(mesh.cap_bottom)
			faces = (2 * (mesh.rings + 1) + caps) * mesh.radial_segments * mm.instance_count
		var dist := focus.distance_to(xf * mm.custom_aabb.get_center())
		result.x += faces
		if dist >= node.visibility_range_begin and (node.visibility_range_end == 0 or dist < node.visibility_range_end):
			result.y += faces
	for child in node.get_children():
		result += _count(child, xf)
	return result
