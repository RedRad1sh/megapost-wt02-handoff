extends SceneTree

var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var builder = load("res://world/gen/ResidentialInterior.gd")
	for variant in 3:
		var room := {"left": -3.8, "right": 2.65, "height": 3.25, "seed": 0, "interior_set": "reference", "layout_variant": variant}
		var items: Array = builder.plan(room)
		var paths: PackedStringArray = builder.model_paths(room)
		check(paths.has("res://assets/models/postal_salvage/metal_sink.glb"), "missing supplied sink")
		check(paths.has("res://assets/models/postal_salvage/metal_cup_enamel.glb") or paths.has("res://assets/models/postal_salvage/metal_cup_dark.glb"), "missing Netiks cup")
		check(paths.has("res://assets/models/postal_salvage/metal_desk.glb") == (variant != 2), "compact metal desk not assigned to A/B")
		check(items.any(func(item: Dictionary) -> bool: return item.kind == "reference_sink_drain"), "sink drain ends above floor without connection")
		if variant == 1:
			check(items.any(func(item: Dictionary) -> bool: return item.get("clutter_category", "") == "books"), "individual books absent from shelves")
			check(items.any(func(item: Dictionary) -> bool: return item.get("clutter_category", "") == "storage"), "archival boxes absent from shelves")
		var host := Node3D.new()
		root.add_child(host)
		for item: Dictionary in items:
			builder.build_item(host, item, room)
		if host.has_node("metal_sink"):
			var sink: Node3D = host.get_node("metal_sink")
			check(sink.position.y > 0.3, "wall mounted sink placed on floor")
		if variant != 2 and host.has_node("metal_desk"):
			var desk: Node3D = host.get_node("metal_desk")
			var size: Vector3 = desk.get_meta("fitted_size")
			check(size.is_equal_approx(Vector3(1.1, 0.716534, 0.6)), "desk physical calibration changed")
			check(host.has_node("metal_stool_02"), "desk has no seat")
			var note: Node3D = host.get_node("binder_notebook")
			check(absf(note.position.y - size.y - 0.006) < 0.001, "notebook not on desk")
		host.free()
	print("REFERENCE SALVAGE PASS" if errors.is_empty() else "REFERENCE SALVAGE FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
