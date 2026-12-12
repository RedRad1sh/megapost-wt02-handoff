extends SceneTree

const Batch = preload("res://core/WorldBatch.gd")
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var builder = load("res://world/gen/CellBuilder.gd")
	var host := Node3D.new()
	root.add_child(host)
	var batch := Batch.new()
	var ladders: Array = []
	builder._build_local(host, batch, Vector3i(1, 0, 1), ladders)
	var cp := Vector3(24, 0, 24)
	var concrete: Material = load("res://world/WorldMaterials.gd").role("wall_board", 2.4, 0.27)
	for item in batch._boxes[concrete]:
		var bounds: AABB = item[0] * AABB(-item[1] * 0.5, item[1])
		check(bounds.end.y < 7.01, "cluster canopy intersects next floor underside")
	check(host.find_children("HomeEntry*", "Marker3D", true, false).size() == 3, "reference requires three identifiable door approaches")
	builder._build_local(host, batch, Vector3i(1, 1, 1), ladders)
	batch.commit(host)
	builder.build_cell(host, Vector3i(2, 0, 1))
	await physics_frame
	await physics_frame
	var courier := CharacterBody3D.new()
	var player: CharacterBody3D = load("res://player/PlayerCourier.tscn").instantiate()
	var capsule: CapsuleShape3D = player.get_node("CollisionShape3D").shape.duplicate()
	player.free()
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	courier.add_child(collision)
	host.add_child(courier)
	courier.position = cp + Vector3(0, capsule.height * 0.5 + 0.03, 0)
	courier.floor_snap_length = 0.3
	var route := [
		Vector3(0, 0, -2.45), Vector3(-1.1, 0, -2.45), Vector3(4.4, 0, -2.45),
		Vector3(0, 0, 0), Vector3(-5.85, 0, -0.85),
		Vector3(-5.85, 0, -2.0), Vector3(-5.85, 1.8, -5.6),
		Vector3(-5.85, 1.8, -6.55), Vector3(-7.5, 1.8, -6.55),
		Vector3(-7.5, 1.8, -5.6), Vector3(-7.5, 3.6, -2.0),
		Vector3(-7.5, 3.6, -1.35), Vector3(-4.0, 3.6, -1.35), Vector3(1.1, 3.6, -2.45),
		Vector3(-4.0, 3.6, -1.35), Vector3(-7.5, 3.6, -1.35), Vector3(-7.5, 3.6, -2.0),
		Vector3(-7.5, 1.8, -5.6), Vector3(-7.5, 1.8, -6.55),
		Vector3(-5.85, 1.8, -6.55), Vector3(-5.85, 1.8, -5.6),
		Vector3(-5.85, 0, -2.0), Vector3(-5.85, 0, -0.85), Vector3(0, 0, 0),
		Vector3(13, 0, 0), Vector3(0, 0, 0), Vector3(-13, 0, 0), Vector3(0, 0, 0),
		Vector3(0, 0, -2.45), Vector3(7.2, 0, -2.45), Vector3(8.7, 0, -2.45),
		Vector3(8.7, 0, -8.85), Vector3(0, 0, -8.85), Vector3(0, 0, -13),
	]
	for point in route:
		if not await walk_to(courier, cp + point):
			break
	var space := root.get_world_3d().direct_space_state
	var under_gallery := PhysicsRayQueryParameters3D.create(cp + Vector3(3, -2.0, -2.0), cp + Vector3(3, -0.3, -2.0))
	check(space.intersect_ray(under_gallery).is_empty(), "solid cell slab obscures suspended gallery brackets")
	for edge in [[Vector3(3, 0.7, 0), Vector3(3, 0.7, 2.1)], [Vector3(-7, 0.7, 0), Vector3(-7, 0.7, -2.1)], [Vector3(3, 0.7, -8.85), Vector3(3, 0.7, -7.95)]]:
		check(not space.intersect_ray(PhysicsRayQueryParameters3D.create(cp + edge[0], cp + edge[1])).is_empty(), "connecting deck has an unguarded edge at " + str(edge[0]))
	for point in [Vector3(-1.1, 0, -2.45), Vector3(4.4, 0, -2.45), Vector3(1.1, 3.6, -2.45)]:
		var query := PhysicsRayQueryParameters3D.create(cp + point + Vector3.UP * 1.5, cp + point + Vector3.UP * 2.5)
		check(space.intersect_ray(query).is_empty(), "insufficient door approach headroom")
	courier.free()
	host.free()
	print("RESIDENTIAL CLUSTER PASS" if errors.is_empty() else "RESIDENTIAL CLUSTER FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

func walk_to(courier: CharacterBody3D, target: Vector3) -> bool:
	for frame in 500:
		await physics_frame
		var delta := target - courier.position
		delta.y = 0
		if delta.length() < 0.10:
			var capsule: CapsuleShape3D = courier.get_child(0).shape
			check(absf(courier.position.y - target.y - capsule.height * 0.5) < 0.18, "wrong floor height at " + str(target - Vector3(24, 0, 24)))
			return true
		if not courier.is_on_floor():
			courier.velocity.y -= 9.8 * courier.get_physics_process_delta_time()
		var velocity := delta.normalized() * 3.2
		courier.velocity.x = velocity.x
		courier.velocity.z = velocity.z
		courier.move_and_slide()
	check(false, "courier blocked toward %s at %s" % [target - Vector3(24, 0, 24), courier.position - Vector3(24, 0, 24)])
	return false

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
