extends SceneTree
## Normal PlayerCourier lower-terminal route: no spectator, no flight, real ladder and collision.
## Run: Godot --headless --path <project> --script res://tools/test_lower_endpoint_traversal.gd

const LOWER := Vector3i(0, -150, 0)
const NEXT := Vector3i(0, -147, 0)

var _fails: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _frames(count: int) -> void:
	for _i in count:
		await physics_frame

func _run() -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	await _frames(30)
	var gm := root.get_node_or_null("GameManager")
	if gm != null:
		gm.call("close_dialogue")
	var home_courier := game.get_node("PlayerCourier") as CharacterBody3D
	home_courier.set_physics_process(false)
	var streamer := game.get_node("WorldStreamer")
	print("LOWER DISTRICT well=%s backbone=%s" % [grid.district(LOWER) == grid.DISTRICT_WELL, grid.is_backbone(LOWER)])
	streamer.ensure_destination(LOWER)
	streamer.ensure_destination(NEXT)
	var ready := false
	for _i in 1200:
		await process_frame
		await physics_frame
		if streamer.built_cells.has(LOWER) and streamer.built_cells.has(NEXT):
			var lower_entry: Dictionary = streamer.built_cells.get(LOWER, {})
			if not (lower_entry.get("ladders", []) as Array).is_empty():
				ready = true
				break
	_check(ready, "lower endpoint cells did not build")
	if not ready:
		game.queue_free()
		await process_frame
		_finish()
		return
	var entry: Dictionary = streamer.built_cells.get(LOWER, {})
	var ladders: Array = entry.get("ladders", [])
	_check(not ladders.is_empty(), "lower terminal has no upward ladder")
	if ladders.is_empty():
		game.queue_free()
		await process_frame
		_finish()
		return
	var ladder := ladders[0] as Node3D
	home_courier.queue_free()
	await process_frame
	var player_scene := load("res://player/PlayerCourier.tscn") as PackedScene
	var courier := player_scene.instantiate() as CharacterBody3D
	courier.name = "PlayerCourier"
	var exit_sign := -signf(ladder.global_position.z - grid.node_pos(LOWER).z)
	courier.position = ladder.global_position + Vector3(0.0, 0.05, -exit_sign * 1.6)
	courier.rotation.y = 0.0 if exit_sign < 0.0 else PI
	game.add_child(courier)
	await process_frame
	courier.velocity = Vector3.ZERO
	await _frames(15)
	_check(courier.is_on_floor(), "lower endpoint entry is not grounded: %s" % courier.global_position)
	_check(not courier.get("spectator_mode"), "lower endpoint route entered spectator mode")
	_check(courier.collision_mask != 0, "lower endpoint route disabled collision mask")
	Input.action_press("move_forward")
	var reached := false
	var top := ladder.global_position.y + float(ladder.get("height"))
	for _i in 780:
		await physics_frame
		if courier.global_position.y >= top - 0.6 and absf(courier.global_position.z - (ladder.global_position.z + exit_sign * 2.1)) < 0.5:
			reached = true
			break
	Input.action_release("move_forward")
	await _frames(40)
	var floor_ray := PhysicsRayQueryParameters3D.create(courier.global_position + Vector3.UP, courier.global_position + Vector3.DOWN * 3.0)
	floor_ray.exclude = [courier.get_rid()]
	var floor_hit := courier.get_world_3d().direct_space_state.intersect_ray(floor_ray)
	print("LOWER EXIT DIAG position=%s floor=%s ray=%s slides=%d" % [courier.global_position, courier.is_on_floor(), floor_hit, courier.get_slide_collision_count()])
	_check(reached, "PlayerCourier did not climb out of lower endpoint: position=%s target_y=%.2f" % [courier.global_position, top])
	_check(courier.is_on_floor(), "PlayerCourier lost floor at lower endpoint exit: %s" % courier.global_position)
	_check(not courier.get("spectator_mode") and courier.collision_mask != 0, "lower endpoint route bypassed normal collision")
	print("LOWER ENDPOINT WALK reached=%s grounded=%s position=%s collision_mask=%d" % [reached, courier.is_on_floor(), courier.global_position, courier.collision_mask])
	game.queue_free()
	await process_frame
	_finish()

func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails.append(message)

func _finish() -> void:
	if _fails.is_empty():
		print("LOWER ENDPOINT TRAVERSAL PASS")
		quit(0)
	else:
		print("LOWER ENDPOINT TRAVERSAL FAIL (%d): %s" % [_fails.size(), "; ".join(_fails)])
		quit(1)
