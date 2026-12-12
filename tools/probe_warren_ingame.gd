extends SceneTree
## В игре: у ближайших жилых сот — сколько моделей реально в сцене, есть ли двери квартир и мебель за ними.
const W := preload("res://world/city/CityWarren.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var ws = game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var t0 := Time.get_ticks_msec()
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 90000:
		await process_frame
	courier.set_physics_process(false)
	var targets := []
	for radius in range(0, 10):
		for dz in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dz)) != radius or targets.size() >= 3:
					continue
				for wr in W.plan(Vector2i(dx, dz)):
					if wr.res and targets.size() < 3:
						targets.append(wr)
	for wr in targets:
		var p := W.pt(wr, float(wr.cu), float(wr.nd) + 3.0, 0.3)
		courier.global_position = p
		ws._replan(true)
		t0 = Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 30000 and ws.pending_count() > 0:
			await process_frame
		for i in 90:
			await process_frame
		var props := 0
		var kinds := 0
		var lights := 0
		var box: AABB = (wr.rooms as AABB).merge(wr.niche).grow(1.0)
		for mi in game.find_children("Prop_*", "MultiMeshInstance3D", true, false):
			var mm := (mi as MultiMeshInstance3D).multimesh
			var c := 0
			for i in mm.instance_count:
				if box.has_point((mi as Node3D).global_transform * mm.get_instance_transform(i).origin):
					c += 1
			props += c
			kinds += int(c > 0)
		for o in game.find_children("*", "OmniLight3D", true, false):
			lights += int(box.has_point((o as Node3D).global_position))
		var doors := 0
		var furnished := 0
		var specs := 0
		for nd in game.find_children("Walk_*", "", true, false):
			if nd.has_meta("home_doors"):
				for sp in nd.get_meta("home_doors"):
					var hit_b := box.grow(2.0).has_point((sp[0] as Transform3D).origin)
					specs += int(hit_b)
					if hit_b and specs == 1:
						var ab: AABB = nd.get_meta("home_doors_aabb")
						print("  SPEC node=%s origin=%s aabb=%s courier=%s dist_aabb=%.1f" % [nd.name, (sp[0] as Transform3D).origin, ab, courier.global_position, courier.global_position.distance_to(courier.global_position.clamp(ab.position, ab.end))])
		# Пройти по коридору: двери появляются в радиусе 22 м от курьера.
		var vv := float(wr.nd) + 2.0
		while vv < float(wr.nd) + float(wr.rd):
			courier.global_position = W.pt(wr, float(wr.cu), vv, 0.3)
			for i in 20:
				await process_frame
			vv += 5.0
		for d in game.find_children("*HomeDoor*", "", true, false):
			if box.grow(2.0).has_point((d as Node3D).global_position):
				doors += 1
				courier.global_position = (d as Node3D).global_position + (d as Node3D).global_transform.basis.z * 1.0
				d.call("prepare_interior")
				for i in 600:
					await process_frame
					if d.call("is_prepared"):
						break
				var it := (d as Node).get_node_or_null("Interior")
				if it and it.get_child_count() > 3:
					furnished += 1
				else:
					var r: Dictionary = d.get("room")
					print("  EMPTY %s prepared=%s preparing=%s kids=%d w=%.2f items=%d" % [d.name, d.call("is_prepared"), d.get("_preparing"), it.get_child_count() if it else -1, float(r.right) - float(r.left), (d.get("_items") as Array).size()])
		print("INGAME lot=%s t=%d %dx%d props=%d (meshes %d) lights=%d specs=%d doors=%d furnished=%d" % [wr.key, wr.t, wr.wc, wr.dc, props, kinds, lights, specs, doors, furnished])
	quit(0)
