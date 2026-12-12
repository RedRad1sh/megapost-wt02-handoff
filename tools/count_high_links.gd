extends SceneTree
## Сколько высоток и высотных связей вокруг спавна.
const P := preload("res://world/city/CityPlan.gd")

func _initialize() -> void:
	var tall := 0
	var links := 0
	var lots := 0
	for z in range(-8, 9):
		for x in range(-8, 9):
			var l := P.lot(Vector2i(x, z))
			if l.is_empty():
				continue
			lots += 1
			if float(l.top) > 1300.0:
				tall += 1
			links += P.high_links(Vector2i(x, z)).size()
	print("HL lots=%d tall=%d links=%d" % [lots, tall, links])
	quit(0)
