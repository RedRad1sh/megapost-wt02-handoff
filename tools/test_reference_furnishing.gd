extends SceneTree

func _initialize() -> void:
	var builder = load("res://world/gen/ResidentialInterior.gd")
	var room := {"left": -3.8, "right": 2.65, "height": 3.25, "seed": 0, "interior_set": "reference"}
	var items: Array = builder.plan(room)
	var paths: PackedStringArray = builder.model_paths(room)
	var errors: Array[String] = []
	for asset: String in ["old_bed_frame", "painted_wooden_nightstand", "painted_wooden_cabinet", "industrial_caged_sconce", "binder_notebook"]:
		if not paths.has("res://assets/models/apartment_kit/" + asset + ".glb"):
			errors.append("reference apartment does not use approved " + asset)
	if paths.has("res://assets/models/residential_cc0/armchair.glb"):
		errors.append("premium armchair remains in ordinary reference dwelling")
	if items != builder.plan(room):
		errors.append("reference plan is not repeatable")
	print("REFERENCE FURNISHING PASS" if errors.is_empty() else "REFERENCE FURNISHING FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
