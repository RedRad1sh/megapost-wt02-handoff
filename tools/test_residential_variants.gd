extends SceneTree

var Cluster: GDScript
const Batch = preload("res://core/WorldBatch.gd")
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Cluster = load("res://world/gen/ResidentialCluster.gd")
	var probe = Cluster.new()
	var configurable := false
	for method in probe.get_method_list():
		if method.name == "build":
			configurable = method.args.size() == 4
	if not configurable:
		print("RESIDENTIAL VARIANTS FAIL: cluster has no composition parameters")
		quit(1)
		return
	var signatures := {}
	for profile in 5:
		var host := Node3D.new()
		root.add_child(host)
		var batch := Batch.new()
		var section := {"profile": profile, "palette": 0, "turns": 0, "lower_doors": 2}
		Cluster.new().build(host, batch, Vector3.ZERO, section)
		var entries := host.find_children("HomeEntry*", "Marker3D", true, false)
		check(entries.size() == [3, 4, 4, 3, 3][profile], "wrong entrance count for profile %d" % profile)
		var signature := ""
		for shape in batch._shapes:
			signature += str(shape)
		signatures[signature.sha256_text()] = true
		var rotated := Node3D.new()
		root.add_child(rotated)
		var rotated_batch := Batch.new()
		section.turns = 1
		Cluster.new().build(rotated, rotated_batch, Vector3(24, 0, 24), section)
		var frame := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(24, 0, 24))
		check(batch._shapes.size() == rotated_batch._shapes.size(), "rotation changes collision count")
		for i in mini(batch._shapes.size(), rotated_batch._shapes.size()):
			var expected: Transform3D = frame * batch._shapes[i][0]
			check(expected.is_equal_approx(rotated_batch._shapes[i][0]), "collision rotation differs from architecture")
		for entry in entries:
			var other := rotated.get_node(NodePath(entry.name)) as Marker3D
			check(other != null and other.position.is_equal_approx(frame * entry.position), "entrance rotation differs from architecture")
		var low_host := Node3D.new()
		root.add_child(low_host)
		var low_batch := Batch.new()
		low_batch.batch_detail = false
		section.turns = 0
		Cluster.new().build(low_host, low_batch, Vector3.ZERO, section)
		check(low_batch._shapes == batch._shapes, "detail reduction changes collision geometry")
		var near_boxes := 0
		var far_boxes := 0
		for boxes in batch._boxes.values():
			near_boxes += boxes.size()
		for boxes in low_batch._boxes.values():
			far_boxes += boxes.size()
		check(far_boxes < near_boxes / 2, "distant section keeps costly grating geometry")
		batch.commit(host)
		await physics_frame
		await physics_frame
		await walk_entries(host, entries)
		host.free()
		rotated.free()
		low_host.free()
	check(signatures.size() == 5, "profiles only recolor identical collision geometry")
	print("RESIDENTIAL VARIANTS PASS" if errors.is_empty() else "RESIDENTIAL VARIANTS FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

func walk_entries(host: Node3D, entries: Array[Node]) -> void:
	var courier := CharacterBody3D.new()
	var player = load("res://player/PlayerCourier.tscn").instantiate()
	var capsule: CapsuleShape3D = player.get_node("CollisionShape3D").shape.duplicate()
	player.free()
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	courier.add_child(collision)
	host.add_child(courier)
	courier.position = Vector3(0, 0.95, 0)
	courier.floor_snap_length = 0.3
	for entry: Marker3D in entries:
		if entry.position.y < 1.0:
			if not await walk_to(courier, Vector3(0, 0, -2.45)) or not await walk_to(courier, entry.position):
				courier.free()
				return
	var route := [Vector3(0, 0, -2.45), Vector3(0, 0, 0), Vector3(-5.85, 0, -0.85), Vector3(-5.85, 0, -2), Vector3(-5.85, 1.8, -5.6), Vector3(-5.85, 1.8, -6.55), Vector3(-7.5, 1.8, -6.55), Vector3(-7.5, 1.8, -5.6), Vector3(-7.5, 3.6, -2), Vector3(-7.5, 3.6, -1.35), Vector3(-4, 3.6, -1.35)]
	for point in route:
		if not await walk_to(courier, point):
			courier.free()
			return
	for entry: Marker3D in entries:
		if entry.position.y > 1.0:
			if not await walk_to(courier, entry.position):
				break
	courier.free()

func walk_to(courier: CharacterBody3D, target: Vector3) -> bool:
	for tick in 300:
		await physics_frame
		var delta := target - courier.position
		delta.y = 0
		if delta.length() < 0.10:
			check(absf(courier.position.y - target.y - 0.925) < 0.18, "wrong floor at " + str(target))
			return true
		if not courier.is_on_floor():
			courier.velocity.y -= 9.8 * courier.get_physics_process_delta_time()
		var movement := delta.normalized() * 3.2
		courier.velocity.x = movement.x
		courier.velocity.z = movement.z
		courier.move_and_slide()
	check(false, "blocked toward %s at %s" % [target, courier.position])
	return false

func check(ok: bool, message: String) -> void:
	if not ok and not errors.has(message):
		errors.append(message)
