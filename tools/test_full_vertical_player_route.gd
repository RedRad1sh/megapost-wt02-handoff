extends SceneTree
## Full normal PlayerCourier route from the finite lower terminal to the upper terminal.
## Run: Godot --headless --path <project> --script res://tools/test_full_vertical_player_route.gd

const LOWER := Vector3i(0, -150, 0)
const UPPER := Vector3i(0, 75, 0)
const STEP := Vector3i(0, 3, 0)
const WALK_FRAMES := 900
const CLIMB_FRAMES := 900

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for _i in count:
		await physics_frame


func _wait_for_ladder(streamer: Node, cell: Vector3i) -> Node3D:
	streamer.ensure_destination(cell)
	for _i in 1200:
		if streamer.built_cells.has(cell):
			var entry: Dictionary = streamer.built_cells.get(cell, {})
			var ladders: Array = entry.get("ladders", [])
			if not ladders.is_empty():
				return ladders[0] as Node3D
		await process_frame
		await physics_frame
	return null


func _walk_to_position(courier: CharacterBody3D, target: Vector3) -> bool:
	var flat_target := Vector3(target.x, courier.global_position.y, target.z)
	var start := courier.global_position
	courier.look_at(flat_target, Vector3.UP)
	Input.action_press("move_forward")
	var reached := false
	var trail: Array[Vector3] = []
	for _i in WALK_FRAMES:
		await physics_frame
		if _i % 60 == 0:
			trail.append(courier.global_position)
		var horizontal := Vector2(courier.global_position.x - target.x, courier.global_position.z - target.z).length()
		if horizontal < 0.22:
			reached = true
			break
	Input.action_release("move_forward")
	await _frames(12)
	if not reached:
		print("WALK FAIL start=%s target=%s trail=%s" % [start, target, trail])
	_check(reached, "player did not reach waypoint %s from %s" % [target, courier.global_position])
	_check(courier.is_on_floor(), "player lost floor while walking to waypoint %s: %s" % [target, courier.global_position])
	return reached and courier.is_on_floor()


func _walk_to_ladder_entry(courier: CharacterBody3D, ladder: Node3D) -> bool:
	var entry_side := signf(courier.global_position.z - ladder.global_position.z)
	var entry := ladder.global_position + Vector3(0.0, 0.05, entry_side * 1.65)
	return await _walk_to_position(courier, entry)


func _walk_well_to_ladder(courier: CharacterBody3D, ladder: Node3D) -> bool:
	var side := signf(courier.global_position.z)
	if is_zero_approx(side):
		side = 1.0
	var floor_y := courier.global_position.y
	for waypoint in [
		Vector3(5.0, floor_y, side * 5.25),
		Vector3(3.9, floor_y, side * 4.7),
		Vector3(3.9, floor_y, -side * 4.7),
		Vector3(5.0, floor_y, -side * 5.25),
	]:
		if not await _walk_to_position(courier, waypoint):
			return false
	return await _walk_to_ladder_entry(courier, ladder)


func _climb_ladder(courier: CharacterBody3D, ladder: Node3D) -> bool:
	var exit_side := signf(courier.global_position.z - ladder.global_position.z)
	courier.rotation.y = PI if exit_side < 0.0 else 0.0
	var top := ladder.global_position.y + float(ladder.get("height"))
	var exit_position := ladder.global_position + Vector3(0.0, 0.0, exit_side * 2.1)
	Input.action_press("move_forward")
	var reached := false
	var turned := false
	for _i in CLIMB_FRAMES:
		await physics_frame
		if not turned and courier.global_position.y >= top - 0.8:
			courier.rotation.y += PI
			turned = true
		if courier.global_position.y >= top - 0.6 and absf(courier.global_position.z - exit_position.z) < 0.8:
			reached = true
			break
	Input.action_release("move_forward")
	await _frames(40)
	_check(reached, "player did not climb ladder at %s: position=%s target_y=%.2f" % [ladder.global_position, courier.global_position, top])
	_check(courier.is_on_floor(), "player did not land after ladder at %s: %s" % [ladder.global_position, courier.global_position])
	return reached and courier.is_on_floor()


func _run() -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	await _frames(30)
	var gm := root.get_node_or_null("GameManager")
	if gm != null:
		gm.call("close_dialogue")
	var home_courier := game.get_node("PlayerCourier") as CharacterBody3D
	home_courier.queue_free()
	var streamer := game.get_node("WorldStreamer")
	var lower_ladder := await _wait_for_ladder(streamer, LOWER)
	_check(lower_ladder != null, "lower terminal has no upward ladder")
	if lower_ladder == null:
		game.queue_free()
		await process_frame
		_finish()
		return
	var player_scene := load("res://player/PlayerCourier.tscn") as PackedScene
	var courier := player_scene.instantiate() as CharacterBody3D
	courier.name = "PlayerCourier"
	var lower_entry_side := -signf(lower_ladder.global_position.z - grid.node_pos(LOWER).z)
	courier.position = lower_ladder.global_position + Vector3(0.0, 0.05, lower_entry_side * 1.6)
	courier.rotation.y = PI if lower_entry_side < 0.0 else 0.0
	game.add_child(courier)
	streamer.player = courier
	await _frames(15)
	_check(courier.is_on_floor(), "lower terminal entry is not grounded: %s" % courier.global_position)
	_check(not courier.get("spectator_mode"), "full route started in spectator mode")
	_check(courier.collision_mask != 0, "full route started with collision disabled")
	var total_segments := int((UPPER.y - LOWER.y) / STEP.y)
	for segment in total_segments:
		var current := LOWER + STEP * segment
		var current_ladder := lower_ladder if segment == 0 else await _wait_for_ladder(streamer, current)
		_check(current_ladder != null, "route segment %d has no current ladder at %s" % [segment, current])
		if current_ladder == null:
			break
		if segment > 0:
			var well_platform: bool = grid.district(current) == grid.DISTRICT_WELL
			var opposite_side := signf(courier.global_position.z) != signf(current_ladder.global_position.z)
			var reached_entry := await _walk_well_to_ladder(courier, current_ladder) if well_platform and opposite_side else await _walk_to_ladder_entry(courier, current_ladder)
			if not reached_entry:
				break
		if not await _climb_ladder(courier, current_ladder):
			break
		_check(not courier.get("spectator_mode"), "route segment %d entered spectator mode" % segment)
		_check(courier.collision_mask != 0, "route segment %d disabled collision" % segment)
		print("VERTICAL PLAYER SEGMENT %d/%d reached=true position=%s" % [segment + 1, total_segments, courier.global_position])
	_check(courier.global_position.y >= grid.node_pos(UPPER).y - 0.6, "player did not reach upper terminal height: %s" % courier.global_position)
	_check(courier.is_on_floor(), "player is not grounded at upper terminal: %s" % courier.global_position)
	_check(not courier.get("spectator_mode") and courier.collision_mask != 0, "upper terminal route bypassed normal collision")
	print("FULL VERTICAL PLAYER ROUTE reached=%s grounded=%s position=%s collision_mask=%d" % [_fails.is_empty(), courier.is_on_floor(), courier.global_position, courier.collision_mask])
	game.queue_free()
	await process_frame
	_finish()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails.append(message)


func _finish() -> void:
	if _fails.is_empty():
		print("FULL VERTICAL PLAYER ROUTE PASS")
		quit(0)
	else:
		print("FULL VERTICAL PLAYER ROUTE FAIL (%d): %s" % [_fails.size(), "; ".join(_fails)])
		quit(1)
