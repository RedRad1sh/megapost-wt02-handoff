extends SceneTree
## Где в городе служебные локации почты: сколько каждого типа, ярусы, ближайшие к старту.
const CP := preload("res://world/city/CityPostal.gd")
func _initialize() -> void:
	var count := {}
	var near := []
	for z in range(-12, 13):
		for x in range(-12, 13):
			var w := CP.plan(Vector2i(x, z))
			if w.is_empty():
				continue
			count[w.id] = int(count.get(w.id, 0)) + 1
			near.append([Vector2(x, z).length(), "%s lot=(%d,%d) t=%d entry=%s" % [w.id, x, z, w.t, (w.entry as Vector3).snapped(Vector3.ONE)]])
	near.sort_custom(func(a, b): return a[0] < b[0])
	print("POSTAL ", count, " total=", near.size())
	for n in near.slice(0, 8):
		print("POSTAL near ", n[1])
	quit(0)
