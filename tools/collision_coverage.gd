extends SceneTree
## Доля видимых деталей near/walk-чанков, у которых есть коллизия (луч в центр детали попадает в неё же).
## Тонкие (мин. размер < 0.3 м), лампы и провода не считаются.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var ws = game.get_node("WorldStreamer")
	var t0 := Time.get_ticks_msec()
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	var t1 := Time.get_ticks_msec()
	while ws.detail.busy_near(ws.player.global_position, 150.0) and Time.get_ticks_msec() - t1 < 30000:
		await process_frame
	for i in 10:
		await physics_frame
	var cpos: Vector3 = ws.player.global_position
	print("COV detail=", ws.detail.stats)
	var space := (game as Node3D).get_world_3d().direct_space_state
	var stats := {}
	var q := PhysicsPointQueryParameters3D.new()
	for layer in ["Mass", "Walk"]:
		for chunk in ws.get_node(layer).get_children():
			if not String(chunk.name).begins_with("Near_") and not String(chunk.name).begins_with("Walk_"):
				continue
			for mmi in chunk.get_children():
				if not (mmi is MultiMeshInstance3D):
					continue
				var mm := (mmi as MultiMeshInstance3D).multimesh
				var tube := mm.mesh is CylinderMesh
				for i in mm.instance_count:
					var xf := (mmi as Node3D).global_transform * mm.get_instance_transform(i)
					var s := xf.basis.get_scale()
					var kind := int(mm.get_instance_custom_data(i).r + 0.5)
					var thin := minf(s.x, minf(s.y, s.z)) < 0.3 if not tube else s.x < 0.9
					var ab: AABB = xf * AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
					if kind == 5 or thin or cpos.distance_to(cpos.clamp(ab.position, ab.end)) > 120.0:
						continue
					# Луч снаружи к центру детали: попадание до центра = у детали есть поверхность коллизии.
					var axis := xf.basis.x.normalized() if tube else Vector3.UP
					var ext := (xf.basis.x.length() * 0.5 + 2.0) if tube else (s.y * 0.5 + 2.0)
					var rq := PhysicsRayQueryParameters3D.create(xf.origin + axis * ext, xf.origin)
					var hr := space.intersect_ray(rq)
					q.position = xf.origin
					var hit := not hr.is_empty() or not space.intersect_point(q, 1).is_empty()
					var label := ("%s/%s" % [layer, "tube" if tube else ["бетон", "металл", "тёмн", "настил", "панель", "лампа"][kind]])
					var st: Array = stats.get(label, [0, 0])
					st[0] += 1
					st[1] += int(hit)
					stats[label] = st
					if not hit and not tube and kind == 0 and int(stats.get("_dbg", 0)) < 8:
						stats["_dbg"] = int(stats.get("_dbg", 0)) + 1
						var ck := Vector3i((xf.origin / 48.0).floor())
						var cells: Dictionary = chunk.get_meta("detail_cells", {})
						print("MISS ", chunk.name, "#", i, " size=", s.snapped(Vector3.ONE * 0.1), " at=", xf.origin.snapped(Vector3.ONE * 0.1), " cell=", ck, " in_cells=", cells.has(ck), " n_in_cell=", (cells[ck][0] as Array).size() if cells.has(ck) else -1, " d=", cpos.distance_to(xf.origin))
	stats.erase("_dbg")
	for k in stats:
		print("COV %-16s total=%6d with_collision=%6d (%.0f%%)" % [k, stats[k][0], stats[k][1], 100.0 * stats[k][1] / max(1, stats[k][0])])
	quit(0)
