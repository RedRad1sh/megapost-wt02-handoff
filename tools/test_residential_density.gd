extends SceneTree

func _initialize() -> void:
	var builder = load("res://world/gen/ResidentialInterior.gd")
	var errors: Array[String] = []
	for seed in 3:
		var small: Array = builder.plan({"left": -1.275, "right": 1.275, "height": 3.1, "seed": seed})
		var large: Array = builder.plan({"left": -3.8, "right": 2.65, "height": 3.25, "seed": seed})
		if large.size() <= small.size():
			errors.append("large room has no additional lived-in furnishings")
		var gap_filled := false
		for item in large:
			if item.kind == "sideboard":
				gap_filled = true
		if not gap_filled:
			errors.append("usable rear wall remains empty")
		var host := Node3D.new()
		root.add_child(host)
		for item in large:
			if item.kind == "desk":
				builder.build_item(host, item, {"seed": seed})
		if host.find_children("ResidentialNote*", "StaticBody3D", true, false).is_empty():
			errors.append("furnished apartment has no readable note")
		host.free()
	print("RESIDENTIAL DENSITY PASS" if errors.is_empty() else "RESIDENTIAL DENSITY FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
