extends SceneTree

const Plan = preload("res://world/gen/ReferenceApartment.gd")
var builder: GDScript
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	builder = load("res://world/gen/ResidentialInterior.gd")
	var signatures: Array = []
	for variant in 3:
		var room := {"left": -3.8, "right": 2.65, "back": -3.87, "front": -0.22, "height": 3.25, "seed": 0, "interior_set": "reference", "layout_variant": variant}
		var items: Array = Plan.plan(room)
		check(items == Plan.plan(room), "variant %d is not deterministic" % variant)
		signatures.append(items)
		var parent := Node3D.new()
		root.add_child(parent)
		var boxes: Array[AABB] = []
		var bed := AABB()
		for item: Dictionary in items:
			check(not str(item.get("asset", "")).contains("utility_box"), "exterior distribution cabinet remains indoors")
			check(not str(item.get("asset", "")).contains("pipe_"), "unconnected pipe remains indoors")
			check(not str(item.get("asset", "")).contains("rubber_boots"), "boots spawned without entrance tray")
			check(item.get("kind") != "desk", "missing compact desk substituted with primitive")
			builder.build_item(parent, item, room)
			if item.kind != "reference_model":
				continue
			var node: Node3D = parent.get_child(parent.get_child_count() - 1)
			var holder: Node3D = node.get_child(0)
			if holder.name == "ResidentialNotebook":
				holder = holder.get_child(0)
			check(holder.scale.is_equal_approx(Vector3.ONE), "rescaled source model: " + str(item.name))
			var size: Vector3 = node.get_meta("fitted_size")
			var box := node.transform * AABB(Vector3(-size.x * 0.5, 0, -size.z * 0.5), size)
			check(box.position.x >= -3.801 and box.end.x <= 2.651 and box.position.z >= -3.871 and box.end.z <= -0.219, "outside room: " + str(item.name))
			if item.get("clutter_support", "") == "bookshelf":
				var next_board := 0.627549 if box.position.y < 0.627549 else 0.9158 if box.position.y < 0.9158 else 1.232526 if box.position.y < 1.232526 else 1.6187 if box.position.y < 1.6187 else 2.019
				check(box.end.y <= next_board, "shelf prop penetrates next board: " + str(item.name))
			if item.get("solid", false):
				for other: AABB in boxes:
					check(not box.intersects(other), "solid furniture intersects in variant %d: %s" % [variant, item.name])
				boxes.append(box)
				var door_reserve := AABB(Vector3(-0.675, 0.02, -1.25), Vector3(1.35, 2.1, 1.03))
				check(not box.intersects(door_reserve), "furniture obstructs door swing")
			if item.name == "old_bed_frame":
				bed = box
			if item.has("on_surface"):
				var support: Node3D = parent.get_node(str(item.on_surface))
				var support_size: Vector3 = support.get_meta("fitted_size")
				var local_box := support.transform.affine_inverse() * box
				check(local_box.position.x >= -support_size.x * 0.5 - 0.001 and local_box.end.x <= support_size.x * 0.5 + 0.001 and local_box.position.z >= -support_size.z * 0.5 - 0.001 and local_box.end.z <= support_size.z * 0.5 + 0.001, "prop overhangs support: " + str(item.name))
				check(absf(node.position.y - support.position.y - support_size.y - 0.006) < 0.001, "prop floats above support")
		check(absf(bed.position.x + 3.785) < 0.004, "bed not anchored to left wall")
		check(absf(bed.position.z - (-2.32 if variant == 2 else -3.83)) < 0.004, "bed not at scheme depth")
		check(parent.has_node("painted_wooden_table") == (variant == 2), "oversized table is not restricted to workshop")
		check(parent.find_children("ResidentialNotebook", "StaticBody3D", true, false).size() == 1, "missing usable notebook")
		parent.free()
	check(signatures[0] != signatures[1] and signatures[1] != signatures[2] and signatures[0] != signatures[2], "layout selection produces same furniture plan")
	for seed in 3:
		var room := {"left": -3.8, "right": 2.65, "height": 3.25, "seed": seed, "interior_set": "reference"}
		var explicit := room.duplicate()
		explicit.layout_variant = seed
		check(Plan.plan(room) == Plan.plan(explicit), "seed does not select matching layout")
	var gallery: Array = Plan.plan({"interior_set": "reference_gallery", "seed": 0})
	var outdoor := Node3D.new()
	root.add_child(outdoor)
	builder.build_item(outdoor, gallery[0], {})
	var cabinet: Node3D = outdoor.get_child(0)
	check(cabinet.get_meta("fitted_size").is_equal_approx(Vector3(0.9200001955, 1.1203334332, 0.4319999814)), "outdoor distribution cabinet still miniaturized")
	outdoor.free()
	print("REFERENCE LAYOUTS PASS" if errors.is_empty() else "REFERENCE LAYOUTS FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
