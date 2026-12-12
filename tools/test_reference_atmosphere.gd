extends SceneTree

func _initialize() -> void:
	var builder = load("res://world/gen/ResidentialInterior.gd")
	var room := {"left": -3.8, "right": 2.65, "height": 3.25, "seed": 0, "interior_set": "reference", "layout_variant": 1}
	var items: Array = builder.plan(room)
	var cold := false
	var warm := false
	var services := 0
	for item in items:
		cold = cold or item.get("kind", "") == "window_fill"
		warm = warm or item.get("light", false)
		if str(item.get("asset", "")).contains("pipe_") or str(item.get("asset", "")).contains("cable_"):
			services += 1
	var errors: Array[String] = []
	if not items.any(func(item: Dictionary) -> bool: return item.get("clutter_support", "") == "bookshelf"):
		errors.append("reference shelving remains empty")
	if not cold or not warm:
		errors.append("room lacks distinct window and practical light sources")
	if services > 0:
		errors.append("unconnected interior service props remain")
	print("REFERENCE ATMOSPHERE PASS" if errors.is_empty() else "REFERENCE ATMOSPHERE FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
