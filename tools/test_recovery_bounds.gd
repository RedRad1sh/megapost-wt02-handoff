extends SceneTree
## Recovery must return a node INSIDE the vertical world bounds, even when the courier
## falls below the bottom terminal or above the top terminal.
## Run: Godot --headless --path <project> --script res://tools/test_recovery_bounds.gd
## RED without the Y clamp in WorldStreamer.nearest_safe_node(): it rounds the fallen
## position to an out-of-bounds backbone tier and teleports the courier into the void.

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await physics_frame


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)


func _floor_hit(game: Node3D, pos: Vector3, exclude: Array[RID]) -> bool:
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 2.0, pos + Vector3.DOWN * 3.0)
	q.exclude = exclude
	return not game.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _run() -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	await _frames(30)
	var gm := root.get_node_or_null("GameManager")
	if gm != null:
		gm.call("close_dialogue")
	var streamer := game.get_node_or_null("WorldStreamer")
	var courier := game.get_node_or_null("PlayerCourier") as CharacterBody3D
	if streamer == null or courier == null:
		_fails.append("MainGame missing WorldStreamer/PlayerCourier")
		_finish()
		return
	var bounds: Vector2i = grid.vertical_backbone_bounds()
	var bottom_y: float = grid.node_pos(Vector3i(0, bounds.x, 0)).y
	var top_y: float = grid.node_pos(Vector3i(0, bounds.y, 0)).y
	var ex: Array[RID] = [courier.get_rid()]

	streamer.call("ensure_destination", Vector3i(0, bounds.x, 0))
	await _frames(120)
	var below := Vector3(0.0, bottom_y - 80.0, 0.0)
	var safe_below: Vector3 = streamer.call("nearest_safe_node", below)
	await _frames(2)
	_check(safe_below.y >= bottom_y - 0.01, "recovery below bottom returned y=%.2f < bottom %.2f (out of bounds)" % [safe_below.y, bottom_y])
	_check(safe_below.y <= top_y + 2.0, "recovery below bottom returned y=%.2f above top %.2f" % [safe_below.y, top_y])
	_check(_floor_hit(game, safe_below - Vector3.UP * 1.2, ex), "recovery below bottom node %s has no floor" % safe_below)

	streamer.call("ensure_destination", Vector3i(0, bounds.y, 0))
	await _frames(120)
	var above := Vector3(0.0, top_y + 80.0, 0.0)
	var safe_above: Vector3 = streamer.call("nearest_safe_node", above)
	await _frames(2)
	_check(safe_above.y <= top_y + 2.0, "recovery above top returned y=%.2f > top %.2f (out of bounds)" % [safe_above.y, top_y])
	_check(safe_above.y >= bottom_y - 0.01, "recovery above top returned y=%.2f below bottom %.2f" % [safe_above.y, bottom_y])
	_check(_floor_hit(game, safe_above - Vector3.UP * 1.2, ex), "recovery above top node %s has no floor" % safe_above)

	print("RECOVERY BOUNDS below=%s above=%s bottom_y=%.1f top_y=%.1f" % [safe_below, safe_above, bottom_y, top_y])
	game.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	if _fails.is_empty():
		print("RECOVERY BOUNDS PASS")
		quit(0)
	else:
		print("RECOVERY BOUNDS FAIL (%d): %s" % [_fails.size(), "; ".join(_fails)])
		quit(1)