extends SceneTree
## Проверка человеческого масштаба инженерных модулей стенда мегаструктуры.

func _initialize() -> void:
	var preview = load("res://tools/hive_monolith_preview.gd").new()
	preview.boxes = load("res://core/WorldBatch.gd").new()
	preview.mats = {}
	for key in ["concrete", "board", "dark", "void", "rust", "steel", "black", "amber", "dim", "wet"]:
		preview.mats[key] = StandardMaterial3D.new()
	var errors: Array[String] = []
	preview.service_module(Vector3(10, 20, 30), 12.0, 20.0)
	if int(preview.detail_stats.get("service_modules", 0)) != 1:
		errors.append("service module was not registered")
	if int(preview.detail_stats.get("doors", 0)) != 2:
		errors.append("service module must contain two human-scale doors")
	if int(preview.detail_stats.get("ladder_rungs", 0)) != 67:
		errors.append("20 m ladder must have 67 rungs at 0.30 m spacing")
	if int(preview.detail_stats.get("catwalk_posts", 0)) != 24:
		errors.append("two double-sided 12 m catwalks must have 24 railing posts")
	if errors.is_empty():
		print("HIVE DETAILS PASS")
	else:
		print("HIVE DETAILS FAIL: ", errors)
	preview.free()
	quit(0 if errors.is_empty() else 1)
