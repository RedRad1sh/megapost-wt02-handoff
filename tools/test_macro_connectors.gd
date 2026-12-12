extends SceneTree

const Grid := preload("res://world/gen/WorldGrid.gd")
var builder
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var grid = load("res://world/gen/WorldGrid.gd")
	if not grid.has_method("macro_connector_cells"):
		failures.append("no shared connector plan tied to occupied local floors")
		_finish()
		return
	builder = load("res://world/gen/CellBuilder.gd")
	var selected := {}
	var emitted := 0
	for x in range(-10, 11):
		for z in range(-10, 11):
			var macro := Vector3i(x, 0, z)
			var pair: Array = grid.macro_connector_cells(macro)
			if pair.is_empty():
				continue
			emitted += 1
			_check(pair.size() == 2, "connector must have two occupied endpoints")
			var a: Vector3i = pair[0]
			var b: Vector3i = pair[1]
			var step: Vector3i = b - a
			_check(step in [Vector3i.RIGHT, Vector3i.BACK], "connector is not between adjacent building pads")
			_check(grid.has_macro_connector(a, step) and grid.has_macro_connector(b, -step), "connector does not open both endpoint parapets")
			_check(a.y == b.y and posmod(a.y, 3) == 1, "connector is not aligned to a local building floor")
			_check(Grid.district(a) not in [Grid.DISTRICT_WELL, Grid.DISTRICT_MONOLITH] and Grid.district(b) not in [Grid.DISTRICT_WELL, Grid.DISTRICT_MONOLITH], "connector terminates in a void or solid monolith")
			var axis := "x" if a.x != b.x else "z"
			if not selected.has(axis):
				selected[axis] = pair
	_check(emitted > 0 and emitted < 60, "connectors are missing or still form a dense macro grid")
	_check(selected.size() == 2, "both connector orientations must be sampled")
	for pair: Array in selected.values():
		await _walk(pair)
	_finish()

func _walk(pair: Array) -> void:
	var host := Node3D.new()
	root.add_child(host)
	var a: Vector3 = Grid.node_pos(pair[0])
	var b: Vector3 = Grid.node_pos(pair[1])
	builder.build_cell(host, pair[0], true)
	builder.build_cell(host, pair[1], true)
	var player := load("res://player/PlayerCourier.tscn").instantiate() as CharacterBody3D
	host.add_child(player)
	root.get_node("GameManager").close_dialogue()
	var direction := (b - a).normalized()
	var destination := b - direction * 6.0
	player.position = a + direction * 6.0 + Vector3.UP * 0.05
	player.look_at(player.position + direction, Vector3.UP)
	for i in 10:
		await physics_frame
	root.get_node("GameManager").close_dialogue()
	_check(player.is_on_floor(), "connector entry has no grounded landing")
	var reached := false
	Input.action_press("move_forward")
	for i in 400:
		await physics_frame
		if player.position.distance_to(destination) < 0.5:
			reached = true
			break
	Input.action_release("move_forward")
	for i in 15:
		await physics_frame
	_check(reached and player.is_on_floor() and absf(player.position.y - b.y) < 0.1, "player cannot cross connector %s -> %s; position=%s" % [pair[0], pair[1], player.position])
	print("CONNECTOR WALK a=%s b=%s reached=%s grounded=%s" % [pair[0], pair[1], reached, player.is_on_floor()])
	host.free()
	await physics_frame

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _finish() -> void:
	print("MACRO CONNECTORS PASS" if failures.is_empty() else "MACRO CONNECTORS FAIL: " + "; ".join(failures))
	quit(0 if failures.is_empty() else 1)
