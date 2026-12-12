extends SceneTree
## Что видно в пикселе: ray из камеры спавна, список геометрии, чьи AABB пересекает луч.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var ws = game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var t0 := Time.get_ticks_msec()
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	courier.set_physics_process(false)
	courier.rotation.y = deg_to_rad(270.0)
	(courier.get_node("Head/Camera3D") as Camera3D).rotation.x = deg_to_rad(40.0)
	for i in 60:
		await process_frame
	var cam := courier.get_node("Head/Camera3D") as Camera3D
	for px in [Vector2(430, 440), Vector2(560, 370), Vector2(690, 20), Vector2(170, 440), Vector2(560, 580), Vector2(1210, 370)]:
		var from := cam.project_ray_origin(px)
		var dir := cam.project_ray_normal(px)
		print("PROBE px=", px, " from=", from, " dir=", dir)
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 3000.0)
		var hit := courier.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			print("  PHYS hit at ", hit.position, " normal ", hit.normal, " d=", from.distance_to(hit.position), " ", (hit.collider as Node).get_path())
		var hits := []
		_walk(game, from, dir, hits)
		hits.sort_custom(func(a, b): return a[0] < b[0])
		for h in hits.slice(0, 6):
			print("  hit d=%.1f %s" % [h[0], h[1]])
	quit(0)


func _walk(n: Node, from: Vector3, dir: Vector3, hits: Array) -> void:
	if n is GeometryInstance3D and (n as GeometryInstance3D).is_visible_in_tree():
		var g := n as GeometryInstance3D
		var box: AABB = g.global_transform * g.get_aabb()
		var hit = box.intersects_ray(from, dir)
		if hit != null:
			var mat = g.material_override
			hits.append([from.distance_to(hit), "%s (%s) mat=%s" % [g.get_path(), g.get_class(), mat.resource_path if mat else "-"]])
	for c in n.get_children():
		_walk(c, from, dir, hits)
