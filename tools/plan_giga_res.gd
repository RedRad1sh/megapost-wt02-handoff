extends SceneTree
## План: гигаструктуры (размеры, кто рядом), жилые ряды (сколько, квартир, где ближайшие), пересечения.
const P := preload("res://world/city/CityPlan.gd")
const G := preload("res://world/city/CityGiga.gd")
const R := preload("res://world/city/CityResidential.gd")


func _initialize() -> void:
	var t0 := Time.get_ticks_usec()
	for key in G.SITES:
		var l := P.lot(key)
		var feet := 0
		for i in G._stacks(G.SITES[key]).size():
			feet += 1
		var bad := []
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				var k: Vector2i = key + Vector2i(dx, dz)
				if k == key:
					continue
				var o := P.lot(k)
				if o.is_empty():
					continue
				for v in o.vols:
					for i in G._stacks(G.SITES[key]).size():
						for gv in G._stack_of(key, i):
							if (v.rect as Rect2).intersects(gv.rect) and float(v.lo) < float(gv.hi) and float(gv.lo) < float(v.hi):
								bad.append(k)
		print("GIGA %s %s top=%.0f center=%s stacks=%d decks=%d overlaps=%s" % [G.SITES[key], key, l.top, l.center, feet, P.deck_tiers(key).size(), bad])
	var nests := 0
	var huts := 0
	var ups := 0
	var yaws := 0
	var sizes := {}
	var near: Array = []
	for z in range(-8, 9):
		for x in range(-8, 9):
			var k := Vector2i(x, z)
			if P.lot(k).is_empty():
				continue
			for t in P.deck_tiers(k):
				for ns in R.nests(k, t):
					nests += 1
					huts += (ns.huts as Array).size()
					for h in ns.huts:
						ups += int(h.level > 0)
						yaws += int(absf(float(h.yaw)) > 0.01)
						sizes["%.0fx%.0f" % [h.w, h.d]] = true
					var c: Vector3 = (ns.bounds as AABB).get_center()
					near.append([Vector2(c.x, c.z).length() + absf(c.y - 494.0), "lot=%s t=%d at=(%d,%d,%d) huts=%d res=%s" % [k, t, int(c.x), int(c.y), int(c.z), (ns.huts as Array).size(), ns.res]])
	near.sort_custom(func(a, b): return a[0] < b[0])
	print("RES nests=%d huts=%d upper=%d rotated=%d distinct_sizes=%d plan_ms=%.0f" % [nests, huts, ups, yaws, sizes.size(), (Time.get_ticks_usec() - t0) / 1000.0])
	for n in near.slice(0, 5):
		print("RES near ", n[1])
	quit(0)
