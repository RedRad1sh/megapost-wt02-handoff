extends SceneTree
const P := preload("res://world/city/CityPlan.gd")
const I := preload("res://world/city/CityInteriors.gd")

func _initialize() -> void:
	var sp := Vector3.ZERO
	var d := P.deck(Vector2i.ZERO, 0)
	var rows := []
	for z in range(-4, 5):
		for x in range(-4, 5):
			var info := I.plan(Vector2i(x, z))
			if info.is_empty():
				continue
			var e: Vector3 = info.wall_pt
			rows.append([Vector2(e.x, e.z).length(), "%-8s lot=(%d,%d) tier=%d y=%d side=%s door_xz=(%d,%d)" % [info.id, x, z, info.tier, int(info.y), info.side, int(e.x), int(e.z)]])
	rows.sort_custom(func(a, b): return a[0] < b[0])
	print("SPAWN deck y=", d.y)
	for r in rows.slice(0, 12):
		print("NEAR ", r[1], " dist=", int(r[0]))
	quit(0)
