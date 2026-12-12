extends SceneTree
## Есть ли геометрия гигаструктур в чанках массы и какова её высота.
const G := preload("res://world/city/CityGiga.gd")
const C := preload("res://world/city/CityConfig.gd")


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
	for key in G.SITES:
		var c := Vector3(float(key.x) * C.LOT, 0, float(key.y) * C.LOT)
		courier.global_position = c + (Vector3.ZERO - c).normalized() * 2200.0 + Vector3.UP * 2600.0
		ws._replan(true)
		t0 = Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 30000 and ws.pending_count() > 0:
			await process_frame
		var ck := Vector3i(floori(float(key.x) / C.CHUNK_LOTS), 0, floori(float(key.y) / C.CHUNK_LOTS))
		var e: Dictionary = ws.mass.current.get(ck, {})
		print("GCHK %s chunk=%s level=%s" % [G.SITES[key], ck, e.get("level", "none")])
		if e.is_empty():
			continue
		var node: Node3D = e.node
		for mmi in node.get_children():
			if mmi is MultiMeshInstance3D:
				var mm := (mmi as MultiMeshInstance3D).multimesh
				var ab: AABB = (mmi as Node3D).global_transform * mm.custom_aabb
				print("  mm count=%d aabb_y=%.0f..%.0f vis=%s" % [mm.instance_count, ab.position.y, ab.end.y, (mmi as Node3D).is_visible_in_tree()])
	quit(0)
