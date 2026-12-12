extends SceneTree
## Terminal platforms have actual floor collision and no ladder into a missing tier.
## Run: Godot --headless --path <project> --script res://tools/test_terminal_platforms.gd

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	var builder = load("res://world/gen/CellBuilder.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	for cell: Vector3i in [Vector3i(0, -150, 0), Vector3i(0, 75, 0)]:
		var node := Node3D.new()
		root.add_child(node)
		var batch = batch_script.new()
		var ladders: Array = []
		var elevators: Array = []
		builder._build_backbone(node, batch, cell, ladders, elevators)
		_check(not batch._shapes.is_empty(), "terminal has no collision at %s" % cell)
		var floor_y: float = grid.node_pos(cell).y
		var floor_found := false
		for item: Array in batch._shapes:
			var xf: Transform3D = item[0]
			var size: Vector3 = item[1]
			if absf(xf.origin.y + size.y * 0.5 - floor_y) < 0.15 and size.x >= 8.0 and size.z >= 8.0:
				floor_found = true
		_check(floor_found, "terminal lacks a broad floor platform at %s" % cell)
		if cell.y == 75:
			_check(ladders.is_empty(), "upper terminal creates a ladder above the world")
		node.queue_free()
		await process_frame
	_finish()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails.append(message)


func _finish() -> void:
	if _fails.is_empty():
		print("TERMINAL PLATFORMS PASS")
		quit(0)
	else:
		print("TERMINAL PLATFORMS FAIL (%d): %s" % [_fails.size(), "; ".join(_fails)])
		quit(1)
