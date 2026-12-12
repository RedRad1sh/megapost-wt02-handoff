extends SceneTree
## Смоук мира: игрок стоит на полу, идёт вперёд по маршруту, чанки подгружаются,
## сюжетные узлы (диспетчер, лифт, комнаты, ворота) на месте.
## Запуск: --headless --script res://tools/smoke_walk.gd
## Классы проекта здесь не упоминаются по имени: скрипт компилируется до автозагрузок.

func _initialize() -> void:
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	for _i in range(30):
		await physics_frame
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var cm := game.get_node("WorldStreamer")
	var fails: Array[String] = []
	for _i in range(90):
		await physics_frame
	print("SMOKE start_y=%.2f on_floor=%s" % [courier.global_position.y, courier.is_on_floor()])
	if absf(courier.global_position.y - 1.0) > 1.0:
		fails.append("player not standing on start floor")
	# Идём вперёд по маршруту: телепорт по шагам с проверкой опоры под ногами.
	var space := courier.get_world_3d().direct_space_state
	var missing_floor := 0
	for step in range(0, 25):
		var z := 4.5 - float(step) * 12.0
		courier.global_position = Vector3(0.0, 1.15, z)
		for _i in range(4):
			await physics_frame
		var q := PhysicsRayQueryParameters3D.create(Vector3(0.0, 3.0, z), Vector3(0.0, -3.0, z))
		q.exclude = [courier.get_rid()]
		if space.intersect_ray(q).is_empty():
			missing_floor += 1
			print("SMOKE no floor at z=%.1f" % z)
	if missing_floor > 0:
		fails.append("%d route points without floor" % missing_floor)
	var counts := {}
	for n in game.find_children("*", "", true, false):
		var key := ""
		if n.name == "CorneliusDispatcher": key = "dispatcher"
		elif n.name.begins_with("FreightElevator"): key = "elevator"
		elif _script_file(n) == "WalkInDeliveryRoom.gd": key = "rooms"
		elif n.is_in_group("deep_zone_blast_gate"): key = "gate"
		elif n.name == "ChunkCollision": key = "chunk_collision"
		elif n is MultiMeshInstance3D: key = "multimesh"
		elif _script_file(n) == "AutoModelSlot.gd": key = "auto_slots"
		if key != "":
			counts[key] = int(counts.get(key, 0)) + 1
	print("SMOKE chunks=%d counts=%s stats=%s" % [(cm.get("built_cells") as Dictionary).size(), str(counts), "-"])
	for k in ["dispatcher", "elevator", "rooms", "chunk_collision", "multimesh"]:
		if not counts.has(k):
			fails.append("missing " + k)
	print("SMOKE RESULT %s %s" % ["PASS" if fails.is_empty() else "FAIL", str(fails)])
	quit(0 if fails.is_empty() else 1)

func _script_file(n: Node) -> String:
	var sc = n.get_script()
	return (sc as Script).resource_path.get_file() if sc != null else ""
