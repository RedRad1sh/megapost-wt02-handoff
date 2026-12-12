extends SceneTree
const CP := preload("res://world/city/CityPostal.gd")
const P := preload("res://world/city/CityPlan.gd")
func _initialize() -> void:
	var shown := {}
	for z in range(-12, 13):
		for x in range(-12, 13):
			var key := Vector2i(x, z)
			var l := P.lot(key)
			if l.is_empty() or bool(l.get("colossus", false)):
				continue
			for id in ["archive", "shaft", "courier"]:
				if int(shown.get(id, 0)) >= 2:
					continue
				for t in P.deck_tiers(key):
					if not CP._role_ok(id, key, l, t) or int(shown.get(id, 0)) >= 2:
						continue
					var d := P.deck(key, t)
					var wall: Rect2 = d.wall
					for s in P.SIDES:
						if s == l.lift_side or int(shown.get(id, 0)) >= 2:
							continue
						var sz: Dictionary = CP.SIZE[id]
						var lo: Vector3 = sz.lo
						var hi: Vector3 = sz.hi
						var n := Vector3(s.x, 0, s.y)
						var face := P._edge(wall, s)
						var c := wall.get_center()
						var entry := Vector3(face, float(d.y), c.y) if s.x != 0 else Vector3(c.x, float(d.y), face)
						var xf := Transform3D(Basis.looking_at(n, Vector3.UP).rotated(Vector3.UP, PI), entry - n * 2.4)
						var deep := xf * AABB(lo, Vector3(hi.x - lo.x, hi.y - lo.y, hi.z - 1.0 - lo.z))
						print("ENC %s t=%d s=%s wall=%s deep=[%s .. %s] heights: %s/%s/%s" % [id, t, s, wall, Vector2(deep.position.x, deep.position.z).snapped(Vector2.ONE), Vector2(deep.end.x, deep.end.z).snapped(Vector2.ONE),
							P.rect_at(l, float(d.y) + 0.2) == wall, P.rect_at(l, float(d.y) + hi.y * 0.5) == wall, P.rect_at(l, float(d.y) + hi.y + 3.0) == wall])
						shown[id] = int(shown.get(id, 0)) + 1
	quit(0)
