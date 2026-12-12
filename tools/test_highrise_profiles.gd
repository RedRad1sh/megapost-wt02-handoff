extends SceneTree
## Structural high-rise diversity and terminal geometry checks.
## Run: Godot --headless --path <project> --script res://tools/test_highrise_profiles.gd

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	var builder = load("res://world/gen/CellBuilder.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	var cases: Array[Vector3i] = [Vector3i(0, -150, 0), Vector3i(0, -60, 0), Vector3i(0, 0, 0), Vector3i(0, 60, 0), Vector3i(0, 60, 0), Vector3i(0, 75, 0), Vector3i(96, 60, 96)]
	var profiles := {}
	var signatures := {}
	for cell: Vector3i in cases:
		var profile: String = grid.postal_zone_profile(cell)["mass_profile"]
		profiles[profile] = true
		var node := Node3D.new()
		root.add_child(node)
		var batch = batch_script.new()
		var ladders: Array = []
		var elevators: Array = []
		builder._build_backbone(node, batch, cell, ladders, elevators)
		var visual_count := 0
		for mat in batch._boxes:
			visual_count += (batch._boxes[mat] as Array).size()
		var signature := "%s:%d:%d" % [profile, visual_count, batch._shapes.size()]
		signatures[signature] = true
		_check(visual_count > 0, "no high-rise geometry at %s" % cell)
		node.queue_free()
		await process_frame
	for family in ["exchange_tower", "truss_tower", "archive_stack", "machine_spine", "service_stack", "void_bridge"]:
		var family_batch = batch_script.new()
		builder._build_backbone_profile(family_batch, Vector3i(0, 60, 0), Vector3(0, 480, 0), {"name": "MACHINE_CORE", "mass_profile": family})
		_check(not family_batch._shapes.is_empty(), "profile emits no physical structure: " + family)
		for shape: Array in family_batch._shapes:
			var xf: Transform3D = shape[0]
			var size: Vector3 = shape[1]
			_check(xf.origin.y + size.y * 0.5 <= 503.0, "profile penetrates next floor: " + family)
	_check(profiles.size() >= 4, "only %d high-rise profiles found" % profiles.size())
	_check(signatures.size() >= 4, "high-rise geometry signatures are not diverse")
	_finish()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails.append(message)


func _finish() -> void:
	if _fails.is_empty():
		print("HIGHRISE PROFILES PASS")
		quit(0)
	else:
		print("HIGHRISE PROFILES FAIL (%d): %s" % [_fails.size(), "; ".join(_fails)])
		quit(1)
