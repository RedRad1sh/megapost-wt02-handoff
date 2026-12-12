extends SceneTree
## Structural contract for the finite megaheight backbone, not physical traversal.
## Run: Godot --headless --path <project> --script res://tools/test_vertical_world_contract.gd

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	_check(grid.MIN_BACKBONE_TIER_Y == -150, "minimum backbone tier is not -150")
	_check(grid.MAX_BACKBONE_TIER_Y == 75, "maximum backbone tier is not 75")
	_check(grid.has_method("vertical_tier_count"), "vertical_tier_count() is missing")
	_check(grid.has_method("is_vertical_boundary"), "is_vertical_boundary() is missing")
	if not grid.has_method("vertical_tier_count"):
		_finish()
		return
	_check(grid.vertical_tier_count() == 76, "vertical tier count is not 76")
	_check(grid.vertical_backbone_bounds() == Vector2i(-150, 75), "vertical bounds are incorrect")
	_check(posmod(grid.MIN_BACKBONE_TIER_Y, grid.BACKBONE_STEP.y) == 0, "minimum is not aligned to backbone")
	_check(posmod(grid.MAX_BACKBONE_TIER_Y, grid.BACKBONE_STEP.y) == 0, "maximum is not aligned to backbone")
	var path: Array = grid.find_path(Vector3i(0, -150, 0), Vector3i(0, 75, 0))
	_check(path.size() == 76, "vertical backbone path does not span all tiers")
	_check(not path.is_empty() and path.front() == Vector3i(0, -150, 0), "path does not start at lower terminal")
	_check(not path.is_empty() and path.back() == Vector3i(0, 75, 0), "path does not end at upper terminal")
	_check(grid.find_path(Vector3i(0, 78, 0), Vector3i(0, 75, 0)).is_empty(), "out-of-range upper path was accepted")
	_check(grid.find_path(Vector3i(0, -153, 0), Vector3i(0, -150, 0)).is_empty(), "out-of-range lower path was accepted")
	var horizontal: Array = grid.find_path(Vector3i(-400, 0, -400), Vector3i(400, 0, 400))
	_check(not horizontal.is_empty(), "horizontal route was incorrectly restricted")
	var streamer = load("res://world/WorldStreamer.gd").new()
	for center: Vector3i in [Vector3i(0, 77, 0), Vector3i(0, 80, 0), Vector3i(0, -152, 0)]:
		streamer._ensure_cell(center)
		_check(not streamer.built_cells.has(center), "out-of-range cell bypasses queue bounds")
		var wanted: Dictionary = streamer._wanted_cells(center, 2, 2)
		_check(wanted.has(Vector3i(0, clampi(center.y, -150, 75), 0)), "terminal owner unloaded while player is on its tower")
		for cell: Vector3i in wanted:
			_check(cell.y >= -150 and cell.y <= 75, "stream requests a cell outside vertical bounds: %s" % cell)
	var horizon := Node3D.new()
	var observer := Node3D.new()
	var host := Node3D.new()
	root.add_child(host)
	host.add_child(horizon)
	host.add_child(observer)
	streamer._horizon_root = horizon
	streamer.player = observer
	for height: float in [-1200.0, 0.0, 1248.0]:
		observer.position.y = height
		streamer._update_horizon_follow()
		_check(is_zero_approx(horizon.position.y), "distant skyline chases player's elevation")
	host.free()
	streamer.free()
	_finish()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails.append(message)


func _finish() -> void:
	if _fails.is_empty():
		print("VERTICAL WORLD CONTRACT PASS")
		quit(0)
	else:
		print("VERTICAL WORLD CONTRACT FAIL (%d): %s" % [_fails.size(), "; ".join(_fails)])
		quit(1)
