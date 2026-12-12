extends SceneTree
const P := preload("res://world/city/CityPlan.gd")
func _initialize() -> void:
	var spans := []
	for z in range(-12, 13):
		for x in range(-12, 13):
			var key := Vector2i(x, z)
			var l := P.lot(key)
			if l.is_empty() or bool(l.get("colossus", false)):
				continue
			for t in P.deck_tiers(key):
				var d := P.deck(key, t)
				var r: Rect2 = d.wall
				spans.append(Vector2(minf(r.size.x, r.size.y), maxf(r.size.x, r.size.y)))
	spans.sort_custom(func(a, b): return a.x < b.x)
	var n := spans.size()
	print("SPANS n=%d min=%s p25=%s p50=%s p75=%s max=%s" % [n, spans[0], spans[n / 4], spans[n / 2], spans[3 * n / 4], spans[n - 1]])
	var ok := {}
	for need in [[11, 45], [23.4, 34.3], [5.6, 30.1], [54.6, 53.2], [15.9, 28.0]]:
		var c := 0
		for s in spans:
			# ширина вдоль грани need[0]+6, глубина need[1]+6 — любая ориентация
			if (s.x >= need[1] + 6.0 and s.y >= need[0] + 6.0) or (s.y >= need[1] + 6.0 and s.x >= need[0] + 6.0):
				c += 1
		ok[str(need)] = c
	print("FIT ", ok)
	quit(0)
