extends SceneTree
const CP := preload("res://world/city/CityPostal.gd")
const P := preload("res://world/city/CityPlan.gd")
func _initialize() -> void:
	var shown := 0
	for z in range(-6, 7):
		for x in range(-6, 7):
			if shown >= 3:
				continue
			var key := Vector2i(x, z)
			var l := P.lot(key)
			if l.is_empty():
				continue
			var t: int = P.deck_tiers(key)[0]
			var d := P.deck(key, t)
			var wall: Rect2 = d.wall
			for s in P.SIDES:
				if s == l.lift_side or shown >= 3:
					continue
				var n := Vector3(s.x, 0, s.y)
				var face := P._edge(wall, s)
				var c := wall.get_center()
				var entry := Vector3(face, float(d.y), c.y) if s.x != 0 else Vector3(c.x, float(d.y), face)
				var xf := Transform3D(Basis.looking_at(n, Vector3.UP).rotated(Vector3.UP, PI), entry - n * 2.4)
				var sz: Dictionary = CP.SIZE["living"]
				var cav := xf * AABB(sz.lo, sz.hi - sz.lo)
				print("CAV s=%s wall=%s entry=%s cav=%s inner=%s" % [s, wall, entry.snapped(Vector3.ONE*0.1), cav, wall.grow(-3.0)])
				shown += 1
	quit(0)
