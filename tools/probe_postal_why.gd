extends SceneTree
## Диагностика CityPostal: на каком шаге отсеиваются кандидаты.
const CP := preload("res://world/city/CityPostal.gd")
const P := preload("res://world/city/CityPlan.gd")

func _initialize() -> void:
	var stat := {"lots": 0, "chance": 0, "neighbor": 0, "role": 0, "try_fail": 0}
	var why := {}
	for z in range(-12, 13):
		for x in range(-12, 13):
			var key := Vector2i(x, z)
			var l := P.lot(key)
			if l.is_empty() or bool(l.get("colossus", false)):
				continue
			stat.lots += 1
			if P.r(key.x, key.y, 0, 900) > CP.CHANCE:
				continue
			stat.chance += 1
			var id: String = CP.ORDER[P.h(key.x, key.y, 0, 901) % CP.ORDER.size()]
			why["pick:" + id] = int(why.get("pick:" + id, 0)) + 1
			var any_role := false
			for t in P.deck_tiers(key):
				if not CP._role_ok(id, key, l, t):
					continue
				any_role = true
				for s in P.SIDES:
					var r := id + ":" + _why(id, key, l, t, s)
					why[r] = int(why.get(r, 0)) + 1
			if any_role:
				stat.role += 1
	print("PDIAG ", stat, " why=", why)
	quit(0)

func _why(id: String, key: Vector2i, l: Dictionary, t: int, s: Vector2i) -> String:
	if s == l.lift_side: return "lift"
	var dr := P.drum(key)
	if not dr.is_empty() and dr.side == s: return "drum"
	var d := P.deck(key, t)
	if d.is_empty(): return "nodeck"
	var y := float(d.y)
	var sz: Dictionary = CP.SIZE[id]
	var lo: Vector3 = sz.lo
	var hi: Vector3 = sz.hi
	for band in P.side_clear(key, s):
		if band.x < y + hi.y + 2.0 and band.y > y + lo.y - 1.0: return "side_clear"
	var wall: Rect2 = d.wall
	for yy in [y + 0.2, y + hi.y * 0.5, y + hi.y + CP.SKIN]:
		if P.rect_at(l, yy) != wall: return "setback"
	var along_z := s.x != 0
	var span_lo := (wall.position.y if along_z else wall.position.x) + CP.SKIN - lo.x
	var span_hi := (wall.end.y if along_z else wall.end.x) - CP.SKIN - hi.x
	if span_hi < span_lo: return "narrow"
	var w := CP._try(id, key, l, t, s, {})
	return "ok" if not w.is_empty() else "enclose_depth"
