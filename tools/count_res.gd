extends SceneTree
const P := preload("res://world/city/CityPlan.gd")
const R := preload("res://world/city/CityResidential.gd")
const T := preload("res://world/city/CityTower.gd")
func _initialize() -> void:
	var res_lots := 0
	var res_nests := 0
	for z in range(-12, 13):
		for x in range(-12, 13):
			var k := Vector2i(x, z)
			if P.lot(k).is_empty() or not R.is_residential(k):
				continue
			res_lots += 1
			for t in P.deck_tiers(k):
				res_nests += R.nests(k, t).size()
	print("RESBIOME lots=%d nests=%d biome_of_0_0=%d" % [res_lots, res_nests, T.biome(Vector2i.ZERO)])
	quit(0)
