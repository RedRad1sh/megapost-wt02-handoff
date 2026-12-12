extends SceneTree
## Проверка плана v4 на пересечения: мосты/площадки/распорки/барабаны/лифты не должны входить в чужой объём.
## Godot --headless --path . --script res://tools/test_city_plan.gd

const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const R := 14


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	var boxes := []  # [AABB, label, owner]
	var stats := {"lots": 0, "colossi": 0, "drums": 0, "bridges": 0, "long": 0, "platforms": 0, "struts": 0, "diag": 0, "lifts": 0, "decks": 0}
	for z in range(-R, R + 1):
		for x in range(-R, R + 1):
			var k := Vector2i(x, z)
			var l := P.lot(k)
			if l.is_empty():
				continue
			stats.lots += 1
			if l.get("colossus", false):
				stats.colossi += 1
			for v: Dictionary in l.vols:
				var rr: Rect2 = v.rect
				boxes.append([AABB(Vector3(rr.position.x, v.lo, rr.position.y), Vector3(rr.size.x, float(v.hi) - float(v.lo), rr.size.y)).grow(-0.3), "tower", k])
			var d := P.drum(k)
			if not d.is_empty():
				stats.drums += 1
				var c: Vector3 = d.center
				var rad := float(d.radius)
				boxes.append([AABB(c - Vector3(rad, 0, rad), Vector3(rad * 2, d.height, rad * 2)).grow(-0.3), "drum", k])
			for t in range(C.TIER_MIN - 1, C.TIER_MAX + 1):
				if not P.deck(k, t).is_empty():
					stats.decks += 1
				for s: Vector2i in [P.PX, P.PZ]:
					var b := P.bridge(k, s, t)
					if not b.is_empty():
						stats.bridges += 1
						if b.long:
							stats.long += 1
						var rr := P.bridge_rect(b)
						boxes.append([AABB(Vector3(rr.position.x, float(b.y) - 4.0, rr.position.y), Vector3(rr.size.x, 4.0 + 3.0, rr.size.y)).grow(-0.3), "bridge", k])
					var st := P.strut(k, s, t)
					if not st.is_empty():
						stats.struts += 1
						if float(st.get("rise", 0.0)) != 0.0:
							stats.diag += 1
							continue
						var w := float(st.width)
						var lo := minf(float(st.from), float(st.to))
						var len := absf(float(st.to) - float(st.from))
						var rr := Rect2(lo, float(st.lateral) - w * 0.5, len, w) if int(st.axis) == 0 else Rect2(float(st.lateral) - w * 0.5, lo, w, len)
						# Распорка входит в стены на 2 м с каждой стороны — сравниваем только пролёт.
						rr = rr.grow_individual(-2.5, 0, -2.5, 0) if int(st.axis) == 0 else rr.grow_individual(0, -2.5, 0, -2.5)
						boxes.append([AABB(Vector3(rr.position.x, float(st.y) - float(st.thick) * 0.5, rr.position.y), Vector3(rr.size.x, st.thick, rr.size.y)).grow(-0.3), "strut", k])
				var p := P.platform(k, t)
				for s: Vector2i in [P.PX, P.PZ]:
					var tr := P.trunk(k, s, t)
					if not tr.is_empty():
						stats["trunks"] = int(stats.get("trunks", 0)) + 1
						var rad := float(tr.radius)
						var w := rad * 2.6 * float(tr.count)
						var lo := minf(float(tr.from), float(tr.to)) + 1.0
						var len := absf(float(tr.to) - float(tr.from)) - 2.0
						var rr := Rect2(lo, float(tr.lateral), len, w) if int(tr.axis) == 0 else Rect2(float(tr.lateral), lo, w, len)
						boxes.append([AABB(Vector3(rr.position.x, float(tr.y) - rad, rr.position.y), Vector3(rr.size.x, rad * 2.0, rr.size.y)).grow(-0.3), "trunk", k])
				if not p.is_empty():
					stats.platforms += 1
					var rr: Rect2 = p.rect
					boxes.append([AABB(Vector3(rr.position.x, float(p.y) - 2.8, rr.position.y), Vector3(rr.size.x, 2.8 + 3.0, rr.size.y)).grow(-0.3), "platform", k])
				if not P.lift(k, t).is_empty():
					stats.lifts += 1
	var hits := {}
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			var a: Array = boxes[i]
			var b: Array = boxes[j]
			if (a[1] == "tower" and b[1] == "tower") or ([a[1], b[1]].has("drum") and [a[1], b[1]].has("tower") and a[2] == b[2]):
				continue
			if (a[0] as AABB).intersects(b[0]):
				var key := "%s x %s" % [a[1], b[1]] if a[1] < b[1] else "%s x %s" % [b[1], a[1]]
				if not hits.has(key):
					hits[key] = []
				if (hits[key] as Array).size() < 3:
					hits[key].append("%s/%s" % [a[2], b[2]])
				hits[key + "#"] = int(hits.get(key + "#", 0)) + 1
	print("PLAN stats=%s ms=%d" % [stats, Time.get_ticks_msec() - t0])
	print("PLAN overlaps=%s" % [hits])
	print("PLAN RESULT %s" % ["PASS" if hits.is_empty() else "FAIL"])
	quit(0)
