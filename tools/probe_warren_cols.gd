extends SceneTree
## Ищет «невидимые» коллизии в сотах: точки на высоте груди по сетке 0.5 м внутри комнат,
## занятые коллизией, но без видимой геометрии рядом (луч по рендер-AABB). Печатает причину-узел.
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
	var space := courier.get_world_3d().direct_space_state
	for wr in targets:
		courier.global_position = W.pt(wr, float(wr.cu), float(wr.nd) + 3.0, 0.3)
		ws._replan(true)
		t0 = Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 30000 and ws.pending_count() > 0:
			await process_frame
		for i in 120:
			await process_frame
		var rooms: AABB = wr.rooms
		var owners := {}
		var total := 0
		var blocked := 0
		var x := rooms.position.x + 0.25
		while x < rooms.end.x:
			var z := rooms.position.z + 0.25
			while z < rooms.end.z:
				for h in [0.4, 1.2]:
					total += 1
					var pq := PhysicsPointQueryParameters3D.new()
					pq.position = Vector3(x, float(wr.y) + h, z)
					var hits := space.intersect_point(pq, 4)
					if hits.is_empty():
						continue
					blocked += 1
					for hh in hits:
						var col: Object = hh.collider
						var sh: Object = (col as CollisionObject3D).shape_owner_get_owner((col as CollisionObject3D).shape_find_owner(int(hh.shape))) if col is CollisionObject3D else null
						var tag := "%s/%s" % [(col as Node).name, (sh as Node).name if sh else "?"]
						if sh is CollisionShape3D and (sh as CollisionShape3D).shape is BoxShape3D:
							var bs: Vector3 = ((sh as CollisionShape3D).shape as BoxShape3D).size
							tag += " box %.1fx%.1fx%.1f" % [bs.x, bs.y, bs.z]
						owners[tag] = int(owners.get(tag, 0)) + 1
				z += 0.5
			x += 0.5
		print("COLS lot=%s t=%d pts=%d blocked=%d (%.0f%%)" % [wr.key, wr.t, total, blocked, 100.0 * blocked / maxf(1, total)])
		var arr := []
		for k in owners:
			arr.append([owners[k], k])
		arr.sort_custom(func(a, b): return a[0] > b[0])
		for e in arr.slice(0, 8):
			print("   %d %s" % [e[0], e[1]])
	quit(0)
