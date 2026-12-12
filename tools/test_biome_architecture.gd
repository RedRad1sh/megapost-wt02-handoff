extends SceneTree
## Биомная архитектура мегафасада: разные профили и материальные системы.

func _initialize() -> void:
	var facade = load("res://world/gen/MegaFacade.gd")
	var grid = load("res://world/gen/WorldGrid.gd")
	var errors: Array[String] = []
	for dist in grid.NOISE_DISTRICTS:
		if str(facade.profile_for_district(dist)) == "":
			errors.append("missing massing profile: " + dist)
		if not facade.has_method("technical_band"):
			errors.append("technical band builder missing")
			break
	if not facade.has_method("palette_for_district"):
		errors.append("district palette missing")
	print("BIOME ARCHITECTURE PASS" if errors.is_empty() else "BIOME ARCHITECTURE FAIL: %s" % str(errors))
	quit(0 if errors.is_empty() else 1)
