extends SceneTree

const CELLS: Array[Vector3i] = [
	Vector3i(-40, 72, -40),
	Vector3i(-40, 72, -36),
	Vector3i(-40, 72, -16),
	Vector3i(-40, 72, -4),
	Vector3i(-36, 72, -24),
]
const PLAYER_HALF := 0.42
const STEP_OFF := 2.1
var _fails: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var builder = load("res://world/gen/CellBuilder.gd")
	var world := Node3D.new()
	root.add_child(world)
	for base in CELLS:
		var node := Node3D.new()
		world.add_child(node)
		var lower: Dictionary = builder.build_cell(node, base, true)
		builder.build_cell(node, base + Vector3i(0, 3, 0), true)
		await physics_frame
		var ladders: Array = lower["ladders"]
		if ladders.is_empty():
			_fails.append("no ladder at %s" % base)
			continue
		var ladder := ladders[0] as Node3D
		var top := ladder.global_position.y + float(ladder.get("height"))
		var space := world.get_world_3d().direct_space_state
		var exits := []
		for direction in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			var spot: Vector3 = Vector3(ladder.global_position.x, top, ladder.global_position.z) + direction * STEP_OFF
			var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 0.6, spot + Vector3.DOWN * 0.8))
			if floor_hit.is_empty():
				continue
			var shape := BoxShape3D.new()
			shape.size = Vector3(PLAYER_HALF * 2.0, 1.7, PLAYER_HALF * 2.0)
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = shape
			query.transform = Transform3D(Basis.IDENTITY, Vector3(spot.x, (floor_hit["position"] as Vector3).y + 1.0, spot.z))
			var hits := space.intersect_shape(query, 8)
			var names: Array[String] = []
			for hit in hits:
				var body := hit.get("collider") as Node
				names.append(str(body.get_path()) if body != null else "?")
			exits.append([direction, hits.size(), names])
		_check(exits.any(func(item): return item[1] == 0), "all step-offs blocked at %s exits=%s" % [base, exits])
		var player := (load("res://player/PlayerCourier.tscn") as PackedScene).instantiate() as CharacterBody3D
		var exit_sign := -signf(ladder.position.z - (base.z * 24.0))
		player.position = ladder.global_position + Vector3(0.0, 0.05, -exit_sign * 1.6)
		node.add_child(player)
		root.get_node("GameManager").call("close_dialogue")
		player.rotation.y = 0.0 if exit_sign < 0.0 else PI
		for _i in 10:
			await physics_frame
		_check(player.is_on_floor(), "player cannot stand at shaft entry %s" % base)
		Input.action_press("move_forward")
		var reached := false
		for _i in 780:
			await physics_frame
			if player.position.y >= top - 0.6 and absf(player.position.z - (ladder.position.z + exit_sign * STEP_OFF)) < 0.35:
				reached = true
				break
		Input.action_release("move_forward")
		for _i in 30:
			await physics_frame
		_check(reached and player.is_on_floor() and absf(player.position.y - (top - 0.5)) < 0.15, "player cannot exit shaft %s: reached=%s grounded=%s position=%s" % [base, reached, player.is_on_floor(), player.position])
		print("LADDER WALK cell=%s reached=%s grounded=%s position=%s" % [base, reached, player.is_on_floor(), player.position])
		node.free()
		await physics_frame
	world.free()
	if _fails.is_empty():
		print("LADDER OBSERVATION INTERFERENCE PASS")
		quit(0)
	else:
		print("LADDER OBSERVATION INTERFERENCE FAIL: " + "; ".join(_fails))
		quit(1)

func _check(ok: bool, message: String) -> void:
	if not ok:
		_fails.append(message)
