extends SceneTree

var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var player: CharacterBody3D = load("res://player/PlayerCourier.tscn").instantiate()
	host.add_child(player)
	var layer := player.collision_layer
	var mask := player.collision_mask
	var snap := player.floor_snap_length
	check(not player.spectator_mode, "spectator starts disabled")
	await physics_frame
	var f9 := InputEventKey.new()
	f9.keycode = KEY_F9
	f9.pressed = true
	player._unhandled_input(f9)
	check(player.spectator_mode, "F9 did not enable spectator")
	player.set_spectator_mode(false)
	check(player.toggle_spectator_mode(), "toggle enables spectator")
	check(player.spectator_mode, "spectator state was not enabled")
	check(player.collision_layer == 0 and player.collision_mask == 0, "spectator keeps player collision active")
	var before := player.global_position
	Input.action_press("jump")
	for _i in 30:
		await physics_frame
	Input.action_release("jump")
	check(player.global_position.y > before.y + 3.0, "spectator did not move from jump input")
	check(not player.toggle_spectator_mode(), "toggle disables spectator")
	check(not player.spectator_mode, "spectator state was not disabled")
	check(player.collision_layer == layer and player.collision_mask == mask, "normal collision state was not restored")
	check(is_equal_approx(player.floor_snap_length, snap), "floor snap was not restored")
	check(player.spectator_speed >= 2.0 and player.spectator_speed <= 240.0, "spectator speed escaped bounds")
	await _check_spectator_shape_query(player)
	await _check_recovery_cancellation(player)
	print("SPECTATOR PASS" if errors.is_empty() else "SPECTATOR FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)

func _check_spectator_shape_query(player: CharacterBody3D) -> void:
	var original_position := player.global_position
	var original_mask := player.collision_mask
	var floor := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(4.0, 0.2, 4.0)
	floor_shape.shape = floor_box
	floor.collision_layer = 2
	floor.add_child(floor_shape)
	player.get_parent().add_child(floor)
	var embedded := StaticBody3D.new()
	var embedded_shape := CollisionShape3D.new()
	var embedded_box := BoxShape3D.new()
	embedded_box.size = Vector3(0.2, 0.2, 0.2)
	embedded_shape.shape = embedded_box
	embedded.collision_layer = original_mask
	embedded.add_child(embedded_shape)
	player.get_parent().add_child(embedded)
	player.set_spectator_mode(true)
	await physics_frame
	var body_center: Vector3 = player.body_shape.global_position
	var capsule_bottom: float = body_center.y - player._capsule.height * 0.5
	floor.global_position = Vector3(original_position.x, capsule_bottom - 0.3, original_position.z)
	await physics_frame
	check(not player._spectator_position_is_invalid(), "saved collision mask was not applied to the shape query")
	embedded.global_position = body_center + Vector3.UP * 0.3
	await physics_frame
	check(player._spectator_position_is_invalid(), "body-shape offset was not used to detect embedded geometry")
	player.set_spectator_mode(false)
	floor.free()
	embedded.free()
	player.collision_mask = original_mask

func _check_recovery_cancellation(player: CharacterBody3D) -> void:
	player.set_spectator_mode(false)
	var position_before := player.global_position
	player.recover_from_fall()
	check(player._recovering, "fall recovery did not start")
	player.set_spectator_mode(true)
	check(not player._recovering, "spectator entry did not cancel recovery")
	player.set_spectator_mode(false)
	player.set_physics_process(false)
	await create_timer(0.8).timeout
	check(not player._recovering, "cancelled recovery later resumed")
	check(player.global_position.is_equal_approx(position_before), "cancelled recovery later teleported player")
	player.set_physics_process(true)
	var recovery_start := player.global_position
	player.last_safe_position = recovery_start + Vector3(0.0, -5.0, 0.0)
	player.recover_from_fall()
	await create_timer(0.8).timeout
	check(not player._recovering, "normal fall recovery did not finish")
	check(not player.global_position.is_equal_approx(recovery_start), "normal fall recovery did not move player")
