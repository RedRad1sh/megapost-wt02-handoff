extends SceneTree
## Regression test for the world's full vertical backbone route.
## Run: Godot --headless --path <project> --script res://tools/test_vertical_traversal.gd

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails.append(message)


func _run() -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	if grid == null:
		_fails.append("could not load WorldGrid.gd")
		_finish()
		return
	_check(grid.has_method("vertical_backbone_bounds"), "WorldGrid missing vertical_backbone_bounds()")
	if not grid.has_method("vertical_backbone_bounds"):
		_finish()
		return
	var streamer_script = load("res://world/WorldStreamer.gd")
	_check(streamer_script != null and streamer_script.has_method("vertical_span_cells"), "WorldStreamer missing vertical_span_cells()")
	if streamer_script == null or not streamer_script.has_method("vertical_span_cells"):
		_finish()
		return
	var bounds: Vector2i = grid.vertical_backbone_bounds()
	var span: Array[Vector3i] = streamer_script.vertical_span_cells(Vector3i(0, 0, 0))
	_check(span.size() == int((bounds.y - bounds.x) / grid.BACKBONE_STEP.y) + 1, "vertical streamer span has %d cells for bounds %s" % [span.size(), bounds])
	_check(bounds.y == 75, "vertical traversal still targets the old ceiling")
	_check(span.front() == Vector3i(0, bounds.x, 0), "vertical streamer span starts at %s" % span.front())
	_check(span.back() == Vector3i(0, bounds.y, 0), "vertical streamer span ends at %s" % span.back())
	_check(bounds.x < 0 and bounds.y > 0, "vertical bounds do not span below and above home: %s" % bounds)
	_check(posmod(bounds.x, grid.BACKBONE_STEP.y) == 0, "minimum vertical bound is not a backbone tier: %s" % bounds.x)
	_check(posmod(bounds.y, grid.BACKBONE_STEP.y) == 0, "maximum vertical bound is not a backbone tier: %s" % bounds.y)
	var start := Vector3i(0, bounds.x, 0)
	var goal := Vector3i(0, bounds.y, 0)
	var path: Array[Vector3i] = grid.find_path(start, goal)
	_check(path.size() == int((bounds.y - bounds.x) / grid.BACKBONE_STEP.y) + 1, "vertical path length is %d for bounds %s" % [path.size(), bounds])
	if not path.is_empty():
		_check(path[0] == start, "vertical path does not start at minimum tier")
		_check(path[-1] == goal, "vertical path does not reach maximum tier")
	for i in range(1, path.size()):
		_check(path[i] - path[i - 1] == Vector3i(0, grid.BACKBONE_STEP.y, 0), "vertical path has a non-contiguous step at %d: %s -> %s" % [i, path[i - 1], path[i]])
	_check_streaming_contract(streamer_script)
	_finish()


func _check_streaming_contract(streamer_script: GDScript) -> void:
	var streamer = streamer_script.new()
	var player = load("res://player/PlayerCourier.tscn").instantiate()
	player.spectator_mode = true
	streamer.player = player
	streamer._center = Vector3i.ZERO
	var wanted: Dictionary = streamer._wanted_cells(Vector3i.ZERO, streamer.H_RADIUS, streamer.V_RADIUS)
	_check(not wanted.has(Vector3i(0, 75, 0)), "ordinary spectator unconditionally requests the full vertical column")
	_check(streamer.has_method("set_vertical_capture_enabled"), "WorldStreamer has no explicit vertical capture request")
	if streamer.has_method("set_vertical_capture_enabled"):
		streamer.set_vertical_capture_enabled(true)
		wanted = streamer._wanted_cells(Vector3i.ZERO, streamer.H_RADIUS, streamer.V_RADIUS)
		_check(wanted.has(Vector3i(0, 75, 0)), "explicit vertical capture did not request the upper terminal")
	player.spectator_mode = false
	wanted = streamer._wanted_cells(Vector3i(0, 75, 0), streamer.H_RADIUS, streamer.V_RADIUS)
	_check(wanted.has(Vector3i(0, 75, 0)), "terminal approach does not protect the upper platform")
	_check(not wanted.has(Vector3i(0, -150, 0)), "upper approach also requests the distant lower terminal")
	streamer.free()
	player.free()


func _finish() -> void:
	if _fails.is_empty():
		print("VERTICAL TRAVERSAL PASS")
		quit(0)
	else:
		print("VERTICAL TRAVERSAL FAIL (%d) " % _fails.size(), "; ".join(_fails))
		quit(1)
