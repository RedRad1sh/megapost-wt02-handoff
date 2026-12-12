extends SceneTree
## Пересечения: детали рельефа фасада (боксы/трубы, тип 0/1/4) с крупными связями между башнями
## (распорки/подпорки/площадки/мосты/балки — боксы толщиной >= 4 м, лежащие вне тела башни).
## Окном: dummy-рендер возвращает нулевые трансформы MultiMesh.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var ws = game.get_node("WorldStreamer")
	var t0 := Time.get_ticks_msec()
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	var big: Array = []
	var small: Array = []
	var unit := AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	for chunk in ws.get_node("Mass").get_children():
		if not String(chunk.name).begins_with("Near_"):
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
				if kind == 5:
					continue
				var ab: AABB = xf * unit
				var axis_aligned := xf.basis.orthonormalized().is_equal_approx(Basis.IDENTITY)
				# Связь: горизонтально вытянутая (> 30 м), толстая, бетонная/настил.
				if not tube and (kind == 0 or kind == 3) and maxf(s.x, s.z) > 30.0 and s.y >= 4.0 and s.y < 30.0:
					big.append([ab, "%s#%d" % [chunk.name, i], axis_aligned, xf])
				elif (tube and s.y > 20.0 and absf(xf.basis.y.normalized().y) > 0.95) or (not tube and kind == 4):
					small.append([ab, "%s#%d %s" % [chunk.name, i, "стояк" if tube else "панель"], xf])
	var hits := 0
	var shown := 0
	for sm in small:
		var a: AABB = (sm[0] as AABB).grow(-0.3)
		for bg in big:
			var b: AABB = bg[0]
			if not bg[2]:
				continue
			if a.intersects(b):
				hits += 1
				if shown < 8:
					shown += 1
					print("CROSS %s  x  %s  overlap=%s" % [sm[1], bg[1], a.intersection(b).size.snapped(Vector3.ONE * 0.1)])
				break
	print("CROSS big=%d small=%d intersecting=%d" % [big.size(), small.size(), hits])
	quit(0)
