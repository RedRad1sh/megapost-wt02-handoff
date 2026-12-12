extends SceneTree
const P := preload("res://world/city/CityPlan.gd")
const I := preload("res://world/city/CityInteriors.gd")

func _initialize() -> void:
	var by := {}
	var lots := 0
	var t0 := Time.get_ticks_usec()
	for z in range(-8, 9):
		for x in range(-8, 9):
			if P.lot(Vector2i(x, z)).is_empty():
				continue
			lots += 1
			var info := I.plan(Vector2i(x, z))
			if not info.is_empty():
				by[info.id] = int(by.get(info.id, 0)) + 1
				if by[info.id] <= 1:
					print("IP ", Vector2i(x, z), " ", info.id, " t=", info.tier, " side=", info.side, " entry=", info.entry_w, " cav=", info.cavity)
	print("IC lots=%d %s plan_ms=%.1f" % [lots, by, (Time.get_ticks_usec() - t0) / 1000.0])
	quit(0)
