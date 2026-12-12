extends SceneTree
const P := preload("res://world/city/CityPlan.gd")
const I := preload("res://world/city/CityInteriors.gd")

func _initialize() -> void:
	var n := 0
	for z in range(-6, 7):
		for x in range(-6, 7):
			var key := Vector2i(x, z)
			var l := P.lot(key)
			if l.is_empty() or bool(l.get("colossus", false)):
				continue
			var tiers := P.deck_tiers(key)
			if tiers.size() < 3:
				continue
			var t: int = tiers[1]
			var d := P.deck(key, t)
			var ws: Array = []
			var yy := P.tier_y(t) - 60.0
			while yy < P.tier_y(t) + 60.0:
				ws.append(P.rect_at(l, yy).size.round())
				yy += 20.0
			print("WHY ", key, " tiers=", tiers.size(), " wall@t=", (d.wall as Rect2).size.round(), " sizes y-60..+60: ", ws, " top=", l.top)
			n += 1
			if n > 8:
				quit(0)
				return
	quit(0)
