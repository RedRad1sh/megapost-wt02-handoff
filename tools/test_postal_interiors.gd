extends SceneTree
## Postal interiors: four rooms exist, have markers, floor under them and an unobstructed doorway.
const ROOMS := ["CourierQuarters", "SortingHall", "UndeliveredLettersBureau", "MachineHall"]
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var gen = load("res://world/gen/BuildingGen.gd")
	var started := Time.get_ticks_msec()
	var city: Dictionary = gen.build_megacity(world, 418273)
	var build_ms := Time.get_ticks_msec() - started
	await physics_frame
	await physics_frame
	var upper: Dictionary = city.get("upper_city", {})
	var rooms: Dictionary = upper.get("interiors", {})
	check(rooms.size() == ROOMS.size(), "expected %d interiors, got %d" % [ROOMS.size(), rooms.size()])
	var space := world.get_world_3d().direct_space_state
	for id: String in ROOMS:
		var node := rooms.get(id) as Node3D
		check(node != null and is_instance_valid(node), id + " missing")
		if node == null:
			continue
		var points := {}
		for marker_name in ["Entrance", "Threshold", "Inside"]:
			var m := node.find_child(marker_name, true, false) as Node3D
			check(m != null, "%s has no %s marker" % [id, marker_name])
			if m != null:
				points[marker_name] = m.global_position
		if points.size() < 3:
			continue
		for key in ["Entrance", "Inside"]:
			var p: Vector3 = points[key]
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, p + Vector3.DOWN * 2.0))
			check(not hit.is_empty(), "%s: no floor under %s" % [id, key])
		# Walk the doorway at chest height: Entrance -> Threshold -> Inside must be free of colliders.
		var lift := Vector3.UP * 1.2
		for leg in [["Entrance", "Threshold"], ["Threshold", "Inside"]]:
			var a: Vector3 = points[leg[0]] + lift
			var b: Vector3 = points[leg[1]] + lift
			var blocked := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b))
			check(blocked.is_empty(), "%s: path %s->%s blocked at %s" % [id, leg[0], leg[1], str(blocked.get("position", ""))])
		var lights := node.find_children("*", "Light3D", true, false).size()
		var bodies := node.find_children("*", "CollisionShape3D", true, false).size()
		print("INTERIOR %s y=%.0f lights=%d colliders=%d" % [id, (points["Inside"] as Vector3).y, lights, bodies])
	print("INTERIORS build_ms=%d rooms=%d" % [build_ms, rooms.size()])
	world.queue_free()
	await process_frame
	print("INTERIORS PASS" if failures.is_empty() else "INTERIORS FAIL: " + "; ".join(failures))
	quit(0 if failures.is_empty() else 1)
