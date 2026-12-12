extends RefCounted

const PACKS := "res://assets/models/postal_salvage_packs/"
const KIT := "res://assets/models/apartment_kit/"
const KITCHEN := "res://assets/models/apartment_kitchen/"
const SALVAGE := "res://assets/models/postal_salvage/"
const CATALOG := [
	["res://assets/models/resident_tools/adjustable_wrench.gltf", [0.068344, 0.030590, 0.254130], "tools"],
	["res://assets/models/resident_tools/screwdriver_02_a.gltf", [0.027077, 0.027077, 0.269933], "tools"],
	["res://assets/models/resident_tools/screwdriver_02_b.gltf", [0.027067, 0.027067, 0.219980], "tools"],
	[PACKS + "cardboard_box_01.gltf", [0.127351, 0.155252, 0.336998], "storage"],
	[PACKS + "cardboard_box_05.gltf", [0.437706, 0.155393, 0.435213], "storage"],
	[PACKS + "cardboard_box_07.gltf", [0.297283, 0.291050, 0.342739], "storage"],
	[PACKS + "cardboard_box_09.gltf", [0.634216, 0.288594, 0.331910], "storage"],
	[SALVAGE + "metal_cup_enamel.glb", [0.206856, 0.147436, 0.163304], "household"],
	[SALVAGE + "metal_cup_dark.glb", [0.206856, 0.147436, 0.163304], "household"],
	[KITCHEN + "pot_enamel_01.glb", [0.262930, 0.178263, 0.180474], "household"],
	[KITCHEN + "vintage_electric_kettle.glb", [0.320891, 0.304740, 0.248553], "household"],
	["res://assets/models/parcels/letter_envelope.glb", [0.280000, 0.033500, 0.190000], "postal"],
	["res://assets/models/apartment_clutter/cassette_player.glb", [0.129460, 0.048880, 0.236818], "personal"],
	[KIT + "metal_toolbox.glb", [0.400010, 0.347106, 0.292329], "tools"],
	[PACKS + "resident_book_02.gltf", [0.174881, 0.223896, 0.030806], "books"],
	[PACKS + "resident_book_07.gltf", [0.176230, 0.259471, 0.015015], "books"],
	[PACKS + "resident_book_10.gltf", [0.193195, 0.269039, 0.017236], "books"],
	[PACKS + "resident_book_12.gltf", [0.183485, 0.248635, 0.030806], "books"]
]

static func _sample(pool: Array, count: int, rng: RandomNumberGenerator) -> Array:
	var values := pool.duplicate()
	for index in range(values.size() - 1, 0, -1):
		var swap_index := rng.randi_range(0, index)
		var temp = values[index]
		values[index] = values[swap_index]
		values[swap_index] = temp
	return values.slice(0, mini(count, values.size()))

static func row(items: Array[Dictionary], seed: int, support: Transform3D, width: float, depth: float, clearance: float, label: String, level: int, on_surface: String = "") -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, label, level])
	var variation := posmod(seed, 3)
	var mirror := -1.0 if posmod(seed, 2) else 1.0
	var shift := rng.randf_range(-0.018, 0.018)
	var recipes: Array = []
	var shelf_limit := 0
	# Entries specify asset, local X/Z, yaw and the preceding prop supporting a stack.
	if label == "bookshelf":
		var pool: Array = []
		match level:
			0:
				pool = [3, 4, 5]
				shelf_limit = 1 + int(rng.randf() > 0.45)
			1:
				pool = [11, 14, 15, 16, 17]
				shelf_limit = 1 + int(rng.randf() > 0.48)
			2:
				pool = [14, 15, 16, 17]
				shelf_limit = 2 + int(rng.randf() > 0.38)
			3:
				pool = [0, 1, 2]
				shelf_limit = 2 + int(rng.randf() > 0.42)
			4:
				pool = [7, 9, 10]
				shelf_limit = 1 + int(rng.randf() > 0.45)
			5:
				pool = [3, 4, 5]
				shelf_limit = 1 + int(rng.randf() > 0.40)
		var candidates: Array = _sample(pool, pool.size(), rng)
		var selected := 0
		for candidate in candidates:
			if selected >= shelf_limit:
				break
			var asset: String = CATALOG[candidate][0]
			if items.any(func(item: Dictionary) -> bool: return item.get("asset", "") == asset):
				continue
			var dims: Array = CATALOG[candidate][1]
			var category: String = CATALOG[candidate][2]
			var candidate_height: float = float(dims[2]) if category == "books" else float(dims[1])
			var candidate_depth: float = float(dims[1]) if category == "books" else float(dims[2])
			if candidate_height > clearance - 0.010 or candidate_depth > depth - 0.024 or float(dims[0]) > width - 0.024:
				continue
			var stack_on := 0 if level == 2 and selected == 1 else -1
			recipes.append([candidate, 0.0, 0.0, 0.0, stack_on])
			selected += 1
	elif label == "nightstand":
		shelf_limit = 1
		recipes = [[14 + variation, -0.03, -0.025, rng.randf_range(-0.08, 0.08), -1]]
	elif label == "workbench":
		mirror = 1.0
		recipes = [[0, -0.30, -0.015, PI * 0.5, -1], [1 + variation % 2, -0.30, 0.07, PI * 0.5, -1]]
	elif label == "household_shelf":
		shelf_limit = 2
		if level == 0:
			recipes = [[9, -0.30, 0.0, 0.0, -1], [7 + variation % 2, 0.04, 0.0, 0.0, -1]]
		else:
			recipes = [[11, -0.28, 0.0, 0.0, -1], [14 + variation, 0.13, 0.0, PI * 0.5, -1]]
	var shelf := label in ["bookshelf", "household_shelf"]
	var placed := {}
	for index in recipes.size():
		var recipe: Array = recipes[index]
		var entry: Array = CATALOG[recipe[0]]
		var asset: String = entry[0]
		if items.any(func(item: Dictionary) -> bool: return item.get("asset", "") == asset):
			continue
		var dims: Array = entry[1]
		var size := Vector3(dims[0], dims[1], dims[2])
		var pitch := PI * 0.5 if entry[2] == "books" else 0.0
		var posed := Transform3D(Basis(Vector3.RIGHT, pitch), Vector3.ZERO) * AABB(-size * 0.5, size)
		var stack: Dictionary = placed.get(int(recipe[4]), {})
		var strength := [0.65, 0.85, 1.0][posmod(seed, 3)] as float
		var angle := rng.randf_range(-0.16, 0.16) * strength
		var offset := Vector3(rng.randf_range(-0.012, 0.012), 0, rng.randf_range(-0.024, 0.024)) * strength
		var base := Vector3(float(recipe[1]) * mirror + shift, 0.006, recipe[2])
		var base_yaw: float = recipe[3]
		if not stack.is_empty():
			base = stack.local + Vector3.UP * (stack.height + 0.002)
			base_yaw = stack.yaw
			angle *= 0.15
			offset *= 0.15
		var local := base
		var yaw := base_yaw
		var footprint := AABB()
		var accepted := false
		for attempt in range(48 if shelf else 4):
			var amount: float = [1.0, 0.5, 0.25, 0.0][mini(attempt, 3)]
			local = base + offset * amount
			yaw = base_yaw + angle * amount
			if shelf and attempt == 4:
				stack = {}
			if shelf and stack.is_empty():
				yaw = float(recipe[3]) + rng.randf_range(-0.16, 0.16)
				var rotated := Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO) * AABB(Vector3(-posed.size.x * 0.5, 0, -posed.size.z * 0.5), posed.size)
				var margin_x := (width - rotated.size.x) * 0.5 - 0.012
				var margin_z := (depth - rotated.size.z) * 0.5 - 0.012
				if margin_x < 0 or margin_z < 0:
					continue
				local = Vector3(rng.randf_range(-margin_x, margin_x), 0.006, rng.randf_range(-margin_z, margin_z))
			footprint = Transform3D(Basis(Vector3.UP, yaw), local) * AABB(Vector3(-posed.size.x * 0.5, 0, -posed.size.z * 0.5), posed.size)
			if footprint.position.x < -width * 0.5 or footprint.end.x > width * 0.5 or footprint.position.z < -depth * 0.5 or footprint.end.z > depth * 0.5 or footprint.end.y > clearance - 0.004:
				continue
			if placed.values().any(func(other: Dictionary) -> bool: return footprint.intersects(other.box)):
				continue
			var supported := true
			if not stack.is_empty():
				var relative := Transform3D(Basis(Vector3.UP, stack.yaw), stack.local).affine_inverse() * Transform3D(Basis(Vector3.UP, yaw), local)
				for x in [-0.5, 0.5]:
					for z in [-0.5, 0.5]:
						var corner := relative * Vector3(posed.size.x * x, 0, posed.size.z * z)
						supported = supported and absf(corner.x) <= stack.size.x * 0.5 and absf(corner.z) <= stack.size.z * 0.5
			if supported:
				accepted = true
				break
		if not accepted:
			continue
		var position := support * local
		var world_yaw := support.basis.get_euler().y + yaw
		var bounds := Transform3D(Basis(Vector3.UP, world_yaw), position) * AABB(Vector3(-posed.size.x * 0.5, 0, -posed.size.z * 0.5), posed.size)
		var item := {"kind": "reference_model", "asset": asset, "name": "Belonging_%s_%d_%d" % [label, level, index], "position": [position.x, position.y, position.z], "yaw": world_yaw, "model_pitch": pitch, "seed": seed, "variant": 0, "textile": 0, "original_scale": true, "solid": false, "clutter_category": entry[2], "clutter_support": label, "clutter_level": level, "bounds": [bounds.position.x, bounds.position.y, bounds.position.z, bounds.size.x, bounds.size.y, bounds.size.z]}
		if not on_surface.is_empty():
			item["on_surface"] = on_surface
			item.erase("bounds")
		if not stack.is_empty():
			item["stack_on"] = stack.name
		items.append(item)
		placed[index] = {"local": local, "height": posed.size.y, "name": item.name, "yaw": yaw, "size": posed.size, "box": footprint}
