extends SceneTree
## Какие вертикальные элементы видны в центре кадра 04_look_up: проецирует концы всех труб/боксов/мешей
## на экран и печатает те, чей нижний конец лежит в зоне x 540..720, y 380..500.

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
	(courier.get_node("Head") as Node3D).rotation.x = 0.0
	var cam := courier.get_node("Head/Camera3D") as Camera3D
	cam.rotation.x = deg_to_rad(40.0)
	for i in 60:
		await process_frame
	var found := []
	_walk(game, cam, found)
	found.sort_custom(func(a, b): return a[0] < b[0])
	for f in found.slice(0, 25):
		print("VERT d=%.1f %s" % [f[0], f[1]])
	quit(0)


func _consider(cam: Camera3D, a: Vector3, b: Vector3, label: String, found: Array) -> void:
	if absf(a.y - b.y) < 6.0:
		return
	var lo := a if a.y < b.y else b
	var hi := b if a.y < b.y else a
	# Только близкие (< 300 м): в кадре это толстые тёмные вертикали.
	if minf(cam.global_position.distance_to(lo), cam.global_position.distance_to(hi)) > 200.0:
		return
	for e in [lo, hi]:
		if cam.is_position_behind(e):
			continue
		var p := cam.unproject_position(e)
		if p.x >= 540.0 and p.x <= 740.0 and p.y >= 200.0 and p.y <= 560.0:
			found.append([cam.global_position.distance_to(e), "%s lo=%s hi=%s end_scr=%s" % [label, lo.snapped(Vector3.ONE * 0.1), hi.snapped(Vector3.ONE * 0.1), p.round()]])
			return


func _walk(n: Node, cam: Camera3D, found: Array) -> void:
	if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).is_visible_in_tree():
		var mmi := n as MultiMeshInstance3D
		var mm := mmi.multimesh
		var tube := mm.mesh is CylinderMesh
		for i in mm.instance_count:
			var t := mmi.global_transform * mm.get_instance_transform(i)
			var axis := t.basis.y * 0.5
			_consider(cam, t.origin - axis, t.origin + axis, "%s#%d %s r=%.2f" % [mmi.get_parent().name, i, "tube" if tube else "box", t.basis.x.length() * (0.5 if tube else 1.0)], found)
	elif n is MeshInstance3D and (n as MeshInstance3D).is_visible_in_tree():
		var mi := n as MeshInstance3D
		var box: AABB = mi.global_transform * mi.get_aabb()
		var c := box.get_center()
		_consider(cam, Vector3(c.x, box.position.y, c.z), Vector3(c.x, box.end.y, c.z), "%s size=%s" % [mi.get_path(), box.size.snapped(Vector3.ONE * 0.1)], found)
	for c in n.get_children():
		_walk(c, cam, found)
