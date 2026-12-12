extends SceneTree
## Контракт переиспользуемого фасадного окна: глубина, материалы и варианты без плоской светящейся пластины.

func _initialize() -> void:
	var kit = load("res://world/gen/FacadeDetailKit.gd")
	var batch = load("res://core/WorldBatch.gd").new()
	var errors: Array[String] = []
	var signatures: Dictionary = {}
	for variant in 4:
		var result: Dictionary = kit.window(batch, Vector3.ZERO, Vector3.BACK, 2.0, 2.4, variant)
		signatures[str(result)] = true
		if float(result["depth"]) < 0.35:
			errors.append("window recess is too shallow")
		if not bool(result["has_frame"]) or not bool(result["has_glazing"]):
			if variant != 2:
				errors.append("window lacks frame or glazing")
	if signatures.size() != 4:
		errors.append("window variants are not distinct")
	var host := Node3D.new()
	root.add_child(host)
	var stats: Dictionary = batch.commit(host)
	if int(stats["boxes"]) < 60:
		errors.append("insufficient physical facade detail")
	print("FACADE KIT PASS" if errors.is_empty() else "FACADE KIT FAIL: %s" % str(errors))
	quit(0 if errors.is_empty() else 1)
