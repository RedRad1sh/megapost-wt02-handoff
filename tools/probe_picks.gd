extends SceneTree
## Объекты из баг-репорта: есть ли коллизия у центра и у середины каждой грани (смещение 5 см наружу/внутрь).
const ITEMS := [["Near_-2_0_1", 423], ["Near_-2_0_1", 395], ["Near_-2_0_1", 465], ["Near_-1_0_1", 7048], ["Near_-1_0_1", 7049], ["Near_-1_0_1", 3395], ["Near_-1_0_1", 3538], ["Near_-1_0_1", 3556]]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var ws = game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as Node3D
	var t0 := Time.get_ticks_msec()
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	courier.global_position = Vector3(-390, 494, 390)
	ws._replan(true)
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 40000 and ws.pending_count() > 0:
		await process_frame
	for i in 10:
		await physics_frame
	var space := courier.get_world_3d().direct_space_state
	for it in ITEMS:
		var chunk := ws.get_node("Mass").get_node_or_null(it[0])
		if chunk == null:
			print("PK ", it, " chunk missing")
			continue
		var found := false
		for mmi in chunk.get_children():
			if not (mmi is MultiMeshInstance3D):
				continue
			var mm := (mmi as MultiMeshInstance3D).multimesh
			var tube := mm.mesh is CylinderMesh
			if it[1] >= mm.instance_count:
				continue
			if ("тр" in str(it)) != tube and false:
				continue
			var xf := (mmi as Node3D).global_transform * mm.get_instance_transform(it[1])
			var s := xf.basis.get_scale()
			# Луч сверху вниз через центр и луч сбоку — что первым встречается.
			var top := xf.origin + Vector3.UP * (s.y * 0.5 + 3.0) if not tube else xf.origin + xf.basis.x.normalized() * (s.x * 0.5 + 3.0)
			var rq := PhysicsRayQueryParameters3D.create(top, xf.origin)
			var hit := space.intersect_ray(rq)
			var pq := PhysicsPointQueryParameters3D.new()
			pq.position = xf.origin
			var inside := space.intersect_point(pq, 4)
			var names := []
			for h in inside:
				names.append(str((h.collider as Node).name) + ":" + str(h.shape))
			print("PK %s#%d %s size=%s at=%s ray_hit=%s inside=%s" % [it[0], it[1], "tube" if tube else "box", s.snapped(Vector3.ONE * 0.1), xf.origin.snapped(Vector3.ONE * 0.1), "none" if hit.is_empty() else str((hit.position as Vector3).distance_to(xf.origin)).left(5), names])
	quit(0)
