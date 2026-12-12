extends SceneTree

const SURFACES := [0.108, 0.392, 0.672, 0.960, 1.277, 1.663]
const CEILINGS := [0.348, 0.627549, 0.9158, 1.232526, 1.6187, 2.019]
var errors: Array[String] = []
var builder: GDScript

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	builder = load("res://world/gen/ResidentialInterior.gd")
	for variant in 3:
		var signatures := {}
		var groupings := {}
		var inventories := {}
		var quantities := {}
		var tool_gaps := {}
		var tool_depths := {}
		var interior_depth_rows := 0
		for seed in range(-8, 16):
			var room := {"left": -3.8, "right": 2.65, "height": 3.25, "seed": seed, "interior_set": "reference", "layout_variant": variant}
			var items: Array = builder.plan(room)
			check(items == builder.plan(room), "same room changes its contents on revisit")
			var signature: Array = []
			var categories := {}
			var names := {}
			var row_repeats := {}
			var grouping: Array = []
			var shelf_assets: Array = []
			for item: Dictionary in items:
				if item.has("asset"):
					row_repeats[item.asset] = row_repeats.get(item.asset, 0) + 1
					check(row_repeats[item.asset] <= 1, "same model repeated including fixed furniture props")
				if item.get("clutter_support", "") == "bookshelf":
					grouping.append([item.clutter_level, category_of(item.asset)])
					shelf_assets.append(item.asset)
					check(absf(float(item.yaw)) <= 0.18, "clutter rotation exceeds light-disorder limit")
				if item.has("clutter_support"):
					check(not names.has(item.name), "clutter descriptor names collide")
					names[item.name] = true
					if category_of(item.asset) == "books":
						check(absf(float(item.get("model_pitch", 0))) > 1.5, "unsupported upright book on a surface")
					if item.clutter_support == "nightstand":
						check(category_of(item.asset) in ["books", "postal", "personal"], "nightstand used as kitchen or tool storage")
					if item.clutter_support == "workbench":
						check(category_of(item.asset) in ["tools", "postal"], "workbench filled with unrelated household objects")
				var category := category_of(str(item.get("asset", "")))
				if not category.is_empty():
					categories[category] = true
					signature.append([item.asset, item.position, item.yaw])
			if variant == 1:
				shelf_assets.sort()
				inventories[hash(shelf_assets)] = true
				quantities[shelf_assets.size()] = true
				check(shelf_assets.size() >= 6, "random inventory leaves shelving largely unused")
			check(categories.size() >= 4, "room contains fewer than four kinds of belongings")
			signatures[hash(signature)] = true
			if variant == 1:
				groupings[hash(grouping)] = true
				var tools: Array = items.filter(func(item: Dictionary) -> bool: return item.get("clutter_support", "") == "bookshelf" and item.clutter_level == 3)
				for a in tools.size():
					tool_depths[roundi((tools[a].position[2] + 3.53) / 0.04)] = true
					for b in range(a + 1, tools.size()):
						tool_gaps[roundi(absf(tools[a].position[0] - tools[b].position[0]) / 0.05)] = true
				var edge_groups := 0
				for level in SURFACES.size():
					var left_edge := INF
					var right_edge := -INF
					var back_edge := INF
					var front_edge := -INF
					for prop: Dictionary in items:
						if prop.get("clutter_support", "") != "bookshelf" or prop.clutter_level != level:
							continue
						var b: Array = prop.bounds
						left_edge = minf(left_edge, b[0])
						right_edge = maxf(right_edge, b[0] + b[3])
						back_edge = minf(back_edge, b[2])
						front_edge = maxf(front_edge, b[2] + b[5])
					if back_edge > -3.745 and front_edge < -3.315:
						interior_depth_rows += 1
					if minf(left_edge + 1.598, -0.378 - right_edge) < 0.075:
						edge_groups += 1
				check(edge_groups < SURFACES.size(), "every shelf row is translated to a side")
				for level in SURFACES.size():
					var row_categories := {}
					var count := 0
					for item: Dictionary in items:
						var p: Array = item.position
						if float(p[0]) < -1.63 or float(p[0]) > -0.35 or float(p[2]) < -3.78 or float(p[2]) > -3.24:
							continue
						if absf(float(p[1]) - SURFACES[level] - 0.006) > 0.002:
							continue
						count += 1
						row_categories[category_of(str(item.get("asset", "")))] = true
					check(count >= 1, "usable shelf level %d has no composition" % level)
					var coherent := false
					for allowed: Array in [["storage", "tools"], ["postal", "books"], ["household"]]:
						if row_categories.keys().all(func(category: String) -> bool: return category in allowed):
							coherent = true
					check(coherent, "unrelated belongings mixed on shelf level %d" % level)
			if not "--plans-only" in OS.get_cmdline_user_args():
				check_built(items, room, variant)
		check(signatures.size() >= 8, "contents repeat despite different room seeds")
		if variant == 1:
			check(groupings.size() >= 3, "seeds only jitter objects without changing compositions")
			check(inventories.size() >= 8, "shelf inventory repeats despite different room seeds")
			check(quantities.size() >= 3, "shelf quantity never changes across seeds")
			check(tool_gaps.size() >= 8, "tool spacing only mirrors fixed slots instead of varying independently")
			check(tool_depths.size() >= 5, "tools do not occupy varied depths across seeds")
			check(interior_depth_rows >= 12, "shelf rows are always translated to front or back edges")
	for seed in 3:
		var room := {"left": -1.275, "right": 1.275, "height": 3.1, "seed": seed}
		var items: Array = builder.plan(room)
		var paths: PackedStringArray = builder.model_paths(room)
		var found := {}
		for item: Dictionary in items:
			var category := category_of(str(item.get("asset", "")))
			if category.is_empty():
				continue
			found[category] = true
			check(paths.has(item.asset), "ordinary room clutter is absent from lazy-load manifest")
		check(found.size() >= 3, "ordinary cabins still lack varied model-based belongings")
		if not "--plans-only" in OS.get_cmdline_user_args():
			check_built(items.filter(func(item: Dictionary) -> bool: return item.get("clutter_support", "") == "household_shelf"), room, -1)
	print("RESIDENTIAL CLUTTER PASS" if errors.is_empty() else "RESIDENTIAL CLUTTER FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)

func check_built(items: Array, room: Dictionary, variant: int) -> void:
	var host := Node3D.new()
	root.add_child(host)
	var props: Array[AABB] = []
	var row_widths := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for item: Dictionary in items:
		builder.build_item(host, item, room)
		if not item.has("asset") or category_of(item.asset).is_empty():
			continue
		var node: Node3D = host.get_child(host.get_child_count() - 1)
		var actual := AABB()
		var first := true
		for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			var box := mesh.global_transform * mesh.mesh.get_aabb()
			actual = box if first else actual.merge(box)
			first = false
		check(not first, "selected prop has no real model")
		if item.get("clutter_support", "") == "workbench":
			var work_area := AABB(Vector3(-2.85, 0.95, -3.10), Vector3(0.55, 0.40, 0.34))
			check(not actual.intersects(work_area), "repair tools occupy the reserved working space")
		if item.has("clutter_support") and category_of(item.asset) == "books":
			check(actual.size.y < 0.04, "placed book is standing rather than lying flat")
		if item.has("bounds"):
			var b: Array = item.bounds
			var declared := AABB(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]))
			check(declared.grow(0.002).encloses(actual), "clutter descriptor does not enclose actual geometry")
		if item.has("on_surface"):
			var support: Node3D = host.get_node(item.on_surface)
			var size: Vector3 = support.get_meta("fitted_size")
			var local_box := support.global_transform.affine_inverse() * actual
			check(absf(local_box.position.y - size.y - 0.006) < 0.002, "clutter floats above or sinks into its support")
			check(local_box.position.x >= -size.x * 0.5 and local_box.end.x <= size.x * 0.5 and local_box.position.z >= -size.z * 0.5 and local_box.end.z <= size.z * 0.5, "clutter overhangs its support")
		for other in props:
			check(not actual.grow(-0.002).intersects(other.grow(-0.002)), "belongings intersect in variant %d seed %d: %s" % [variant, room.seed, item.name])
		props.append(actual)
		if item.get("clutter_support", "") != "bookshelf":
			continue
		var level: int = item.clutter_level
		check(actual.position.x >= -1.64 and actual.end.x <= -0.34 and actual.position.z >= -3.79 and actual.end.z <= -3.23, "prop leaves its shelf footprint")
		if item.has("stack_on"):
			var lower: Node3D = host.get_node(item.stack_on)
			var lower_size: Vector3 = lower.get_meta("fitted_size")
			check(absf(actual.position.y - lower.position.y - lower_size.y - 0.002) < 0.002, "stacked book lacks a physical support")
			var upper_size: Vector3 = node.get_meta("fitted_size")
			for x in [-0.5, 0.5]:
				for z in [-0.5, 0.5]:
					var corner := lower.to_local(node.to_global(Vector3(upper_size.x * x, 0, upper_size.z * z)))
					check(absf(corner.x) <= lower_size.x * 0.5 + 0.001 and absf(corner.z) <= lower_size.z * 0.5 + 0.001, "stacked book overhangs lower book")
		else:
			check(absf(actual.position.y - SURFACES[level] - 0.006) < 0.003, "prop is not resting on its shelf")
		check(actual.end.y < CEILINGS[level] - 0.002, "shelf contents penetrate next board")
		row_widths[level] += actual.size.x
	if variant == 1:
		for width: float in row_widths:
			check(width > 0.0, "shelf has no placed belongings")
	host.free()

func category_of(path: String) -> String:
	if path.contains("resident_book_") or path.ends_with("shelf_books.glb"):
		return "books"
	if path.contains("cardboard_box") or path.ends_with("parcel_box.glb"):
		return "storage"
	if path.contains("cup_") or path.contains("kettle") or path.contains("pot_enamel"):
		return "household"
	if path.contains("resident_tools") or path.contains("metal_toolbox"):
		return "tools"
	if path.contains("letter_envelope") or path.contains("binder_notebook"):
		return "postal"
	if path.contains("cassette_player") or path.contains("radio_transceiver"):
		return "personal"
	return ""

func check(ok: bool, message: String) -> void:
	if not ok and not errors.has(message):
		errors.append(message)
