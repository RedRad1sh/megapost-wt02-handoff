extends SceneTree
## Лестницы в собранном мире: опора у подножия, свободный колодец, выход на пол сверху.
## Run: Godot --headless --path <project> --script res://tools/test_ladder_placement.gd

const PLAYER_HALF := 0.42
## Люк до 3 м: точка схода должна быть за его краем, а не внутри проёма.
const STEP_OFF := 2.1

var _fails: Array[String] = []


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails.append(message)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	var builder = load("res://world/gen/CellBuilder.gd")
	var columns := _sample_columns(grid)
	var checked := 0
	for base: Vector3i in columns:
		var world := Node3D.new()
		root.add_child(world)
		for tier_y in range(grid.MIN_BACKBONE_TIER_Y, grid.MAX_BACKBONE_TIER_Y + 1, 3):
			builder.build_cell(world, Vector3i(base.x, tier_y, base.z), true)
		_check(_count_backbone_ladders(world, base) == grid.vertical_tier_count() - 1, "vertical backbone did not build one ladder per inter-tier span at %s" % base)
		await physics_frame
		await physics_frame
		checked += _check_column(world, grid, base)
		world.free()
		await physics_frame
		print("LADDER COLUMN base=%s cumulative_checked=%d failures=%d" % [base, checked, _fails.size()])
	print("LADDER PLACEMENT checked=%d columns=%d" % [checked, columns.size()])
	_check(checked >= columns.size() * (grid.vertical_tier_count() - 1), "too few ladders checked: %d" % checked)
	if _fails.is_empty():
		print("LADDER PLACEMENT PASS")
		quit(0)
	else:
		print("LADDER PLACEMENT FAIL (%d)\n  " % _fails.size() + "\n  ".join(_fails))
		quit(1)


func _check_column(world: Node3D, grid, column: Vector3i) -> int:
	var space := world.get_world_3d().direct_space_state
	var checked := 0
	for node in world.get_tree().get_nodes_in_group("ladder_shaft"):
		var ladder := node as Node3D
		if not world.is_ancestor_of(ladder) or ladder.name == "AccessLadder":
			continue
		var base_pos := ladder.global_position
		var top_y := base_pos.y + float(ladder.get("height"))
		var cell: Vector3i = Vector3i(roundi(base_pos.x / grid.CELL_SIZE.x), floori((base_pos.y + 0.5) / grid.CELL_SIZE.y), roundi(base_pos.z / grid.CELL_SIZE.z))
		var same_column := column.x == cell.x and column.z == cell.z
		if not same_column or cell.y < grid.MIN_BACKBONE_TIER_Y or cell.y > grid.MAX_BACKBONE_TIER_Y:
			continue
		checked += 1
		var label := "%s %s ladder h=%.1f at %s" % [grid.district(cell), cell, float(ladder.get("height")), base_pos]
		if _ray(space, base_pos + Vector3.UP * 0.3, base_pos + Vector3.DOWN * 0.5).is_empty():
			_fails.append("no floor at foot: " + label)
		var shaft_h := top_y - base_pos.y - 1.2
		var blocker := _box_hit(space, base_pos + Vector3(0, 0.6 + shaft_h * 0.5, 0), Vector3(PLAYER_HALF * 2.0, shaft_h, PLAYER_HALF * 2.0))
		if blocker != "":
			_fails.append("shaft blocked by %s: %s" % [blocker, label])
		var exit_found := false
		for dir: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			var spot := Vector3(base_pos.x, top_y, base_pos.z) + dir * STEP_OFF
			var floor_hit := _ray(space, spot + Vector3.UP * 0.6, spot + Vector3.DOWN * 0.8)
			if floor_hit.is_empty():
				continue
			var stand_y: float = (floor_hit["position"] as Vector3).y
			if _box_hit(space, Vector3(spot.x, stand_y + 1.0, spot.z), Vector3(PLAYER_HALF * 2.0, 1.7, PLAYER_HALF * 2.0)) == "":
				exit_found = true
				break
		if not exit_found:
			_fails.append("no step-off floor at top: " + label)
	return checked


func _count_backbone_ladders(world: Node3D, base: Vector3i) -> int:
	var count := 0
	for node in world.get_tree().get_nodes_in_group("ladder_shaft"):
		var ladder := node as Node3D
		if ladder == null or not world.is_ancestor_of(ladder):
			continue
		var ladder_cell := Vector3i(roundi(ladder.global_position.x / 24.0), 0, roundi(ladder.global_position.z / 24.0))
		if ladder_cell.x == base.x and ladder_cell.z == base.z and is_equal_approx(float(ladder.get("height")), 24.5):
			count += 1
	return count


func _sample_columns(grid) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var seen := {}
	for x in range(-40, 41, 4):
		for z in range(-40, 41, 4):
			var cell := Vector3i(x, 0, z)
			var dist: String = grid.district(cell)
			if seen.has(dist):
				continue
			seen[dist] = true
			out.append(cell)
	return out


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))


func _box_hit(space: PhysicsDirectSpaceState3D, center: Vector3, size: Vector3) -> String:
	var shape := BoxShape3D.new()
	shape.size = size
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, center)
	var hits := space.intersect_shape(query, 1)
	if hits.is_empty():
		return ""
	var body := hits[0]["collider"] as Node
	return str(body.get_parent().name) if body != null else "?"
