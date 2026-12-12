extends SceneTree
## Behavioral grapple test: range, hidden anchors, safe landing and player-node preservation.
## Run: Godot --headless --path <project> --script res://tools/test_grappling_route.gd

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var anchor_scene = load("res://world/interactables/GrappleAnchor.tscn")
	var player_scene = load("res://player/PlayerCourier.tscn")
	if anchor_scene == null or player_scene == null:
		_fails.append("grapple anchor scene is missing")
		_finish()
		return
	var world := Node3D.new()
	root.add_child(world)
	var player: CharacterBody3D = player_scene.instantiate()
	world.add_child(player)
	player.global_position = Vector3(6.0, 12.05, 0.0)
	var original_player := player
	await physics_frame
	var hidden = anchor_scene.instantiate()
	world.add_child(hidden)
	hidden.global_position = Vector3(0.0, 12.0, 0.0)
	hidden.quest_hint_id = "upper_relay_hint"
	hidden.revealed = false
	_check(not player.grapple_to_anchor(hidden), "hidden grapple anchor was accepted")
	var far = anchor_scene.instantiate()
	world.add_child(far)
	far.global_position = Vector3(0.0, 300.0, 0.0)
	_check(not player.grapple_to_anchor(far), "out-of-range grapple anchor was accepted")
	var floor := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(5.0, 1.0, 5.0)
	floor_shape.shape = floor_box
	floor.add_child(floor_shape)
	floor.collision_layer = 1
	floor.position = Vector3(0.0, 11.5, 0.0)
	world.add_child(floor)
	var valid = anchor_scene.instantiate()
	world.add_child(valid)
	valid.global_position = Vector3(0.0, 12.0, 0.0)
	valid.revealed = true
	_check(player.grapple_to_anchor(valid), "valid grapple anchor was rejected")
	# The marker identifies a landing surface, not an exact landing coordinate.
	for _i in range(ceili(5.2 * Engine.physics_ticks_per_second)):
		if not player._grapple_active:
			break
		await physics_frame
	var on_target := false
	for i in player.get_slide_collision_count():
		var contact := player.get_slide_collision(i)
		on_target = on_target or (contact.get_collider() == floor and contact.get_normal().y > 0.8)
	_check(player.is_on_floor() and on_target and player._grapple.last_result == &"landed", "grapple did not land on the anchor's platform: %s" % player.global_position)
	_check(player == original_player, "grapple replaced the player node")
	_check(player.collision_layer != 0 and player.collision_mask != 0, "grapple did not preserve collision")
	_check(not player._grapple_active, "grapple traversal did not finish")
	await _check_generated_anchors()
	var inspector_script = load("res://world/interactables/RareNoteAndNPC.gd")
	var inspector = inspector_script.new()
	inspector.interactable_kind = inspector.Kind.ROUTE_BUREAU_INSPECTOR
	world.add_child(inspector)
	inspector.interact_with_courier()
	root.get_node("GameManager").close_dialogue()
	_check(hidden.available(), "inspector quest hint did not reveal hidden anchor")
	world.free()
	for _i in 2:
		await process_frame
		await physics_frame
	_finish()


func _check_generated_anchors() -> void:
	var builder = load("res://world/gen/CellBuilder.gd")
	if not builder.has_method("grapple_anchor_spec"):
		_check(false, "backbone generator has no deterministic grapple route contract")
		return
	var ordinary_cell := Vector3i(999, 999, 999)
	var hidden_cell := Vector3i(999, 999, 999)
	var anchored_cells := 0
	var sampled_cells := 0
	for y in range(60, 151, 6):
		for x in range(-32, 33, 8):
			for z in range(-16, 17, 8):
				var cell := Vector3i(x, y, z)
				sampled_cells += 1
				var spec: Dictionary = builder.grapple_anchor_spec(cell)
				if spec.is_empty():
					continue
				anchored_cells += 1
				if spec["hidden"] and hidden_cell.x == 999:
					hidden_cell = cell
				elif not spec["hidden"] and ordinary_cell.x == 999:
					ordinary_cell = cell
	_check(anchored_cells > 0 and float(anchored_cells) / float(sampled_cells) <= 0.2, "grapple anchors are not a deterministic minority: %d/%d" % [anchored_cells, sampled_cells])
	_check(ordinary_cell.x != 999, "no ordinary generated grapple anchors found")
	_check(hidden_cell.x != 999, "no hidden generated grapple anchors found")
	for cell in [ordinary_cell, hidden_cell]:
		if cell.x == 999:
			continue
		await _check_generated_anchor_cell(cell)


func _check_generated_anchor_cell(cell: Vector3i) -> void:
	var builder = load("res://world/gen/CellBuilder.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	var anchor_script = load("res://world/interactables/GrappleAnchor.gd")
	var node := Node3D.new()
	root.add_child(node)
	var batch = batch_script.new()
	var ladders: Array = []
	var elevators: Array = []
	builder._build_backbone(node, batch, cell, ladders, elevators)
	var anchors: Array[Node3D] = []
	for child in node.get_children():
		if child.get_script() == anchor_script:
			anchors.append(child)
	_check(anchors.size() == 1, "selected route cell did not emit exactly one anchor at %s" % cell)
	if anchors.is_empty():
		node.free()
		return
	var anchor = anchors[0]
	var spec: Dictionary = builder.grapple_anchor_spec(cell)
	_check(anchor.available() != spec["hidden"], "generated anchor visibility ignores quest state at %s" % cell)
	if spec["hidden"]:
		_check(not String(anchor.quest_hint_id).is_empty(), "hidden generated anchor has no quest hint")
		_check(not anchor.get_meta("quest_hint_id", "").is_empty(), "hidden route has no hint metadata")
	var landing: Vector3 = anchor.get_landing_position()
	var supported := false
	for item: Array in batch._shapes:
		var xf: Transform3D = item[0]
		var size: Vector3 = item[1]
		if absf(xf.origin.y + size.y * 0.5 - landing.y) < 0.1 and absf(xf.origin.x - landing.x) <= size.x * 0.5 and absf(xf.origin.z - landing.z) <= size.z * 0.5:
			supported = true
	_check(supported, "generated grapple landing has no collision-bearing roof at %s" % cell)
	node.free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails.append(message)


func _finish() -> void:
	if _fails.is_empty():
		print("GRAPPLING ROUTE PASS")
		quit(0)
	else:
		print("GRAPPLING ROUTE FAIL (%d): %s" % [_fails.size(), "; ".join(_fails)])
		quit(1)
