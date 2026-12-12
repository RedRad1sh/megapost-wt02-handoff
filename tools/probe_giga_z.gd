extends SceneTree
## Какие боксы Giga_gate касаются верхней грани y≈3321.44 (z-fighting из баг-репорта).
const Giga := preload("res://world/city/CityGiga.gd")
const Parts := preload("res://world/city/CityParts.gd")
const Tower := preload("res://world/city/CityTower.gd")


func _initialize() -> void:
	var key := Vector2i(9, -6)
	var parts := Parts.new()
	var l := Giga.plan(key)
	var vi := 0
	for v in l.vols:
		vi += 1
		Giga._mass(parts, v, l.tint)
		for s in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			Tower.face(parts, key, vi, v, s, false, l)
	Giga.build(parts, key, true)
	var unit := AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	var hit := Vector3(1758.50, 3321.44, -1268.58)
	var n := 0
	for set in [parts.boxes, parts.tubes]:
		for p in set:
			var ab: AABB = (p[0] as Transform3D) * unit
			if absf(ab.end.y - hit.y) < 1.0 or absf(ab.position.y - hit.y) < 1.0:
				if ab.grow(1.0).has_point(Vector3(hit.x, ab.get_center().y, hit.z)):
					print("Z box c=%s s=%s kind=%.0f" % [ab.get_center(), ab.size, (p[2] as Color).r])
					n += 1
	print("Z total=", n)
	quit(0)
