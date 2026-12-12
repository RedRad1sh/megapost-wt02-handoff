extends SceneTree

const Grid := preload("res://world/gen/WorldGrid.gd")

var failures: Array[String] = []
var builder
var batch_script

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check(Grid.MAX_BACKBONE_TIER_Y == 75, "upper backbone tier is not 75")
	_check(Grid.vertical_tier_count() == 76, "vertical tier count is not 76")
	_check(Grid.vertical_backbone_bounds() == Vector2i(-150, 75), "vertical bounds are not -150..75")
	var streamer_script = load("res://world/WorldStreamer.gd")
	builder = load("res://world/gen/CellBuilder.gd")
	batch_script = load("res://core/WorldBatch.gd")
	var streamer_instance = streamer_script.new()
	_check(streamer_instance.has_method("loading_snapshot"), "WorldStreamer has no loading_snapshot()")
	streamer_instance.free()
	var hud_scene = load("res://ui/HUD.tscn").instantiate()
	_check(hud_scene.find_child("LoadingPanel", true, false) != null, "HUD has no visible world loading panel")
	_check(hud_scene.find_child("LoadingProgress", true, false) != null, "HUD has no world loading progress bar")
	hud_scene.free()
	_check(_count_floor_surface_overlaps() == 0, "start floor has coincident visual upper surfaces")
	_check(_count_start_ceiling_candidates() == 0, "start safe zone contains a low ceiling volume")
	_finish()

func _count_floor_surface_overlaps() -> int:
	var node := Node3D.new()
	root.add_child(node)
	var batch = batch_script.new()
	builder._build_full_platform(node, batch, Vector3i.ZERO, Vector3.ZERO, Vector3(8.0, 0.0, 8.0), false, Vector3(-8.0, 0.0, -8.0), 24.0)
	var floors: Array = []
	for material in batch._boxes:
		for item: Array in batch._boxes[material]:
			var xf: Transform3D = item[0]
			var size: Vector3 = item[1]
			var top := xf.origin.y + size.y * 0.5
			if top >= -0.02 and top <= 0.10 and size.x >= 2.0 and size.z >= 2.0:
				floors.append([xf.origin, size, top])
	var overlaps := 0
	for i in floors.size():
		for j in range(i + 1, floors.size()):
			var a: Array = floors[i]
			var b: Array = floors[j]
			if absf(float(a[2]) - float(b[2])) > 0.08:
				continue
			if _xz_overlap(a[0], a[1], b[0], b[1]):
				overlaps += 1
				if overlaps <= 8:
					print("FLOOR OVERLAP a=", a, " b=", b)
	node.free()
	return overlaps

func _count_start_ceiling_candidates() -> int:
	var node := Node3D.new()
	root.add_child(node)
	var batch = batch_script.new()
	builder._build_full_platform(node, batch, Vector3i.ZERO, Vector3.ZERO, Vector3(8.0, 0.0, 8.0), false, Vector3(-8.0, 0.0, -8.0), 24.0)
	var candidates := 0
	for group: Dictionary in batch._instances.values():
		if String(group.get("path", "")) != builder.MODEL_RIB:
			continue
		var rib_mesh: Mesh = MegaMeshLib.entry(builder.MODEL_RIB)["mesh"]
		for xf: Transform3D in group["xforms"]:
			var box: AABB = xf * rib_mesh.get_aabb()
			if box.position.z < 7.0 and box.end.z > -7.0 and box.position.x < 7.0 and box.end.x > -7.0:
				candidates += 1
	_check(candidates == 0, "start safe zone contains a low ceiling volume")
	candidates = 0
	for material in batch._boxes:
		for item: Array in batch._boxes[material]:
			var xf: Transform3D = item[0]
			var size: Vector3 = item[1]
			var bottom := xf.origin.y - size.y * 0.5
			if bottom < 9.0 and bottom > 3.0 and size.x > 2.0 and size.z > 2.0 and absf(xf.origin.x) < 7.0 and absf(xf.origin.z) < 7.0:
				candidates += 1
				print("CEILING CANDIDATE pos=", xf.origin, " size=", size, " bottom=", bottom)
	node.free()
	return candidates

func _xz_overlap(a_pos: Vector3, a_size: Vector3, b_pos: Vector3, b_size: Vector3) -> bool:
	return absf(a_pos.x - b_pos.x) < (a_size.x + b_size.x) * 0.5 - 0.01 and absf(a_pos.z - b_pos.z) < (a_size.z + b_size.z) * 0.5 - 0.01

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _finish() -> void:
	if failures.is_empty():
		print("WORLD RUNTIME CONTRACT PASS")
	else:
		print("WORLD RUNTIME CONTRACT FAIL (%d): %s" % [failures.size(), "; ".join(failures)])
	quit(0 if failures.is_empty() else 1)
