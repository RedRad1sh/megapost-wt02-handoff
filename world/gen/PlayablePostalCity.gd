class_name PlayablePostalCity
extends RefCounted
## Граф площадок и переходов одновременно задаёт отверстия в ограждениях и геометрию маршрута.

const Biome := preload("res://world/gen/PostalBiome.gd")
const Grid := preload("res://world/gen/WorldGrid.gd")
const Form := preload("res://world/gen/PostalArchitecture.gd")
const G := preload("res://world/gen/PostalGeometry.gd")
const F = G.Finish
const Interiors := preload("res://world/gen/PostalInteriors.gd")
const Lift := preload("res://world/gen/PostalFreightLift.gd")

const STREET_LEVEL := 330.0
const MAIN_LEVEL := 494.0
const HIGH_LEVEL := 678.0
const WIDTH := 7.0
const POST_PATH := "res://assets/models/landmarks/CentralPost.glb"
const POST_ORIGIN := Vector3(0, 0, -1060)
# Blender (0, -76, 494) в координатах Godot. Конец проходит за край плиты на 8–10 м.
const POST_DOCK := POST_ORIGIN + Vector3(0, MAIN_LEVEL, 76)
const POST_PORT := POST_ORIGIN + Vector3(0, MAIN_LEVEL, 85)
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]
# Участки на двух фронтах каньона и в глубине западного и восточного кварталов.
const SITES := {
	Vector2i(-1, 0): [-145.0, -234.0, 40.0, 57.0, -12.0, Form.SORTING],
	Vector2i(0, 0): [9.0, -171.0, 43.0, 36.0, 4.0, Form.EXCHANGE],
	Vector2i(1, 0): [151.0, -261.0, 36.0, 52.0, -12.0, Form.ARCHIVE],
	Vector2i(-1, 1): [-158.0, -407.0, 45.0, 45.0, -8.0, Form.ARCHIVE],
	Vector2i(1, 1): [165.0, -421.0, 51.0, 51.0, 9.0, Form.SORTING],
	Vector2i(-1, 2): [-132.0, -550.0, 34.0, 51.0, 9.0, Form.EXCHANGE],
	Vector2i(1, 2): [125.0, -569.0, 42.0, 49.0, -5.0, Form.ARCHIVE],
	Vector2i(-1, 3): [-172.0, -720.0, 45.0, 59.0, -10.0, Form.SORTING],
	Vector2i(0, 3): [0.0, -729.0, 48.0, 44.0, 0.0, Form.EXCHANGE],
	Vector2i(1, 3): [151.0, -757.0, 36.0, 53.0, 8.0, Form.SORTING],
	Vector2i(-2, 1): [-287.0, -367.0, 33.0, 43.0, -6.0, Form.EXCHANGE],
	Vector2i(-2, 2): [-269.0, -513.0, 39.0, 42.0, 8.0, Form.ARCHIVE],
	Vector2i(-2, 3): [-285.0, -727.0, 35.0, 49.0, -9.0, Form.SORTING],
	Vector2i(2, 0): [251.0, -215.0, 29.0, 40.0, -3.0, Form.SORTING],
	Vector2i(2, 1): [289.0, -365.0, 35.0, 44.0, -8.0, Form.ARCHIVE],
	Vector2i(2, 2): [267.0, -536.0, 37.0, 43.0, 6.0, Form.EXCHANGE],
	Vector2i(2, 3): [264.0, -742.0, 37.0, 43.0, -7.0, Form.ARCHIVE],
	Vector2i(-3, 1): [-408.0, -386.0, 38.0, 47.0, 8.0, Form.SORTING],
	Vector2i(-3, 2): [-392.0, -526.0, 38.0, 45.0, -5.0, Form.EXCHANGE],
	Vector2i(-3, 3): [-415.0, -707.0, 42.0, 56.0, -8.0, Form.ARCHIVE],
	Vector2i(3, 1): [410.0, -396.0, 38.0, 48.0, 8.0, Form.SORTING],
	Vector2i(3, 2): [386.0, -551.0, 35.0, 45.0, -5.0, Form.EXCHANGE],
}


static func build(parent: Node3D, seed_value: int) -> Dictionary:
	var route := Node3D.new()
	route.name = "UpperPostalCity"
	parent.add_child(route)
	var post := _mount_post(route)
	var plan := _layout(seed_value, post != null)
	var tops: Array[Vector3] = []
	var bounds := AABB()
	var skyline_reservations: Array[Rect2] = []
	var stats := {"boxes": 0, "models": 0, "shapes": 0, "batches": 0}
	var interiors := {}
	for plot: Vector2i in plan["towers"]:
		var lot: Dictionary = plan["towers"][plot]
		var tower := Node3D.new()
		tower.name = "Tower_%d_%d" % [plot.x + 1, plot.y]
		tower.position = lot["center"]
		tower.rotation.y = lot["yaw"]
		route.add_child(tower)
		_accumulate(stats, Form.build(tower, lot))
		for level: float in lot["levels"]:
			_build_deck(tower, lot, level, stats, interiors)
		tops.append(tower.position + Vector3.UP * float(lot["height"]))
		var half: Vector2 = lot["half"] + Vector2(6.0, 3.0)
		var footprint := AABB(Vector3(-half.x, 0, -half.y), Vector3(half.x * 2.0, lot["height"], half.y * 2.0))
		var tower_bounds := tower.transform * footprint
		bounds = bounds.merge(tower_bounds)
		skyline_reservations.append(Rect2(Vector2(tower_bounds.position.x, tower_bounds.position.z),
			Vector2(tower_bounds.size.x, tower_bounds.size.z)))
	for edge: Dictionary in plan["bridges"]:
		_build_bridge(route, edge, stats)
		if is_equal_approx(edge["level"], STREET_LEVEL) or edge["post_office"]:
			var path: Array = edge["path"]
			for i in path.size() - 1:
				var a: Vector3 = path[i]
				var b: Vector3 = path[i + 1]
				skyline_reservations.append(Rect2(Vector2(a.x, a.z), Vector2(b.x - a.x, b.z - a.z)).abs().grow(5.0))
	_build_lower_works(route, stats)
	var lifts: Array[Node3D] = []
	for stop: Dictionary in plan["lifts"]:
		var lot: Dictionary = plan["towers"][stop["plot"]]
		var low: float = stop["low"]
		var high: float = stop["high"]
		var direction: Vector2i = stop["side"]
		var outward := _normal(lot, direction)
		var shaft := _port(lot, low, direction) + outward * 2.3
		lifts.append(Lift.build(route, shaft, outward, high - low))
	var starts := {}
	var start_lot: Dictionary = plan["towers"][Vector2i(0, 0)]
	for level: float in [STREET_LEVEL, MAIN_LEVEL, HIGH_LEVEL]:
		var place: Vector3 = (start_lot if level != HIGH_LEVEL else plan["towers"][Vector2i(0, 3)])["center"]
		var marker := Marker3D.new()
		marker.name = "Spawn_%d" % int(level)
		marker.position = place + Vector3.UP * level
		route.add_child(marker)
		starts[int(level)] = marker
	if post != null:
		bounds = bounds.merge(_mesh_bounds(post))
	stats["towers"] = tops.size()
	stats["bridges"] = plan["bridges"].size()
	stats["lifts"] = lifts.size()
	stats["interiors"] = interiors.size()
	return {"node": route, "stats": stats, "size": bounds.size, "tower_tops": tops, "towers": plan["towers"],
		"bridges": plan["bridges"], "lifts": lifts, "starts": starts, "spawn_point": starts[int(MAIN_LEVEL)], "post_office": post, "skyline_reservations": skyline_reservations, "interiors": interiors}


static func _layout(seed_value: int, has_post: bool) -> Dictionary:
	var towers := {}
	var rng := RandomNumberGenerator.new()
	for plot: Vector2i in SITES:
		rng.seed = Grid.hash3(Vector3i(plot.x, seed_value, plot.y), 443)
		var site: Array = SITES[plot]
		var levels: Array[float] = [STREET_LEVEL, MAIN_LEVEL]
		var outer := absi(plot.x) >= 2
		var height := rng.randf_range(537.0, 790.0 if outer else 890.0)
		if plot.y >= 2:
			levels.append(HIGH_LEVEL)
			var cap := 961.0 if plot == Vector2i(-1, 3) or plot == Vector2i(1, 2) else 900.0
			height = rng.randf_range(718.0, cap)
		var center := Vector3(float(site[0]), 0, (float(site[1]) + 729.0) * 0.89 - 729.0)
		var yaw := deg_to_rad(float(site[4]))
		if plot != Vector2i(0, 3):
			center += Vector3(rng.randf_range(-4.0, 4.0), 0.0, rng.randf_range(-5.5, 5.5))
			yaw += deg_to_rad(rng.randf_range(-1.7, 1.7))
		var half := Vector2(site[2], site[3]) + Vector2(rng.randf_range(-1.9, 2.1), rng.randf_range(-2.4, 2.4))
		var ports := {}
		for level in levels:
			ports[level] = []
		var look := Vector2i.ZERO
		if plot == Vector2i(1, 2):
			look = Vector2i.LEFT
		elif plot == Vector2i(-1, 1):
			look = Vector2i.RIGHT
		var mirror := 1.0 if plot.x <= 0 else -1.0
		towers[plot] = {"center": center, "half": half, "height": snappedf(height, 1.0), "levels": levels,
			"ports": ports, "seed": int(rng.randi()), "zone": site[5], "yaw": yaw, "mirror": mirror, "look": look,
			"plot": plot}

	var bridges: Array[Dictionary] = []
	for plot: Vector2i in towers:
		var lot: Dictionary = towers[plot]
		for step: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			if not towers.has(plot + step):
				continue
			var other: Dictionary = towers[plot + step]
			for level: float in lot["levels"]:
				if level in other["levels"]:
					lot["ports"][level].append(step)
					other["ports"][level].append(-step)
					bridges.append({"a": plot, "b": plot + step, "from": _port(lot, level, step),
						"to": _port(other, level, -step), "from_normal": _normal(lot, step),
						"to_normal": _normal(other, -step), "level": level, "post_office": false})
	if has_post:
		var plot := Vector2i(0, 3)
		var lot: Dictionary = towers[plot]
		lot["ports"][MAIN_LEVEL].append(Vector2i.DOWN)
		bridges.append({"a": plot, "b": "CentralPost", "from": _port(lot, MAIN_LEVEL, Vector2i.DOWN),
			"to": POST_DOCK, "from_normal": _normal(lot, Vector2i.DOWN),
			"to_normal": Vector3.BACK, "level": MAIN_LEVEL, "post_office": true})
	for link: Dictionary in bridges:
		link["path"] = _bridge_path(link["from"], link["to"], link["from_normal"], -link["to_normal"])
	var lifts := [
		{"plot": Vector2i(-1, 0), "low": STREET_LEVEL, "high": MAIN_LEVEL, "side": Vector2i.LEFT},
		{"plot": Vector2i(-1, 3), "low": MAIN_LEVEL, "high": HIGH_LEVEL, "side": Vector2i.DOWN},
	]
	for stop: Dictionary in lifts:
		var lot: Dictionary = towers[stop["plot"]]
		for level: float in [stop["low"], stop["high"]]:
			lot["ports"][level].append(stop["side"])
	return {"towers": towers, "bridges": bridges, "lifts": lifts}


static func _direction(step: Vector2i) -> Vector3:
	return Vector3(step.x, 0, -step.y)


static func _normal(lot: Dictionary, step: Vector2i) -> Vector3:
	return _direction(step).rotated(Vector3.UP, float(lot["yaw"]))


static func _port(lot: Dictionary, level: float, step: Vector2i) -> Vector3:
	var half: Vector2 = lot["half"]
	var horizontal := _normal(lot, step) * (half.x if step.x != 0 else half.y)
	return (lot["center"] as Vector3) + Vector3.UP * level + horizontal


static func deck_biome(lot: Dictionary, level: float) -> Biome.Kind:
	var row: int = lot.plot.y
	var column: int = lot.plot.x
	match lot.zone:
		Form.ARCHIVE:
			return Biome.Kind.INCIDENT if level == MAIN_LEVEL and posmod(column + row, 3) == 0 else Biome.Kind.ARCHIVE
		Form.SORTING:
			return Biome.Kind.MACHINE if level == HIGH_LEVEL else Biome.Kind.SORTING
		_:
			if level == STREET_LEVEL:
				return Biome.Kind.LIVING
			if level == HIGH_LEVEL and column == 0:
				return Biome.Kind.GHOST
			return Biome.Kind.PNEUMATIC


static func _build_deck(tower: Node3D, lot: Dictionary, level: float, total: Dictionary, rooms: Dictionary) -> void:
	var deck := Node3D.new()
	deck.name = "Deck_%d" % int(level)
	deck.position.y = level
	tower.add_child(deck)
	var geo := G.new()
	var half: Vector2 = lot["half"]
	var corner_cut := minf(half.x, half.y) * 0.19
	var ring := PackedVector3Array([
		Vector3(-half.x + corner_cut, 0, -half.y), Vector3(half.x - corner_cut, 0, -half.y),
		Vector3(half.x, 0, -half.y + corner_cut), Vector3(half.x, 0, half.y - corner_cut),
		Vector3(half.x - corner_cut, 0, half.y), Vector3(-half.x + corner_cut, 0, half.y),
		Vector3(-half.x, 0, half.y - corner_cut), Vector3(-half.x, 0, -half.y + corner_cut),
	])
	G.slab(deck, ring, ring, 1.42, F.DECK)
	var biome := deck_biome(lot, level)
	deck.set_meta("postal_biome", Biome.NAMES[biome])
	var interior := Interiors.site(lot["plot"], level)
	var reservation := Interiors.footprint(interior) if not interior.is_empty() else Rect2()
	Form.service_bays(geo, lot, level, biome, reservation)
	if not interior.is_empty():
		var built := Interiors.build(deck, interior, lot["seed"])
		rooms[interior["id"]] = built["node"]
		_accumulate(total, built["stats"])
	for i in [1, 3, 5, 7]:
		_guard(geo, ring[i], ring[(i + 1) % ring.size()], false)
	var look_side: Vector2i = lot["look"] if level == MAIN_LEVEL else Vector2i.ZERO
	for step: Vector2i in DIRS:
		var normal := _direction(step)
		var side := Vector3.UP.cross(normal)
		var dist := half.x if step.x != 0 else half.y
		var span := (half.y if step.x != 0 else half.x) - corner_cut
		var edge := normal * dist
		var open: bool = step in lot["ports"][level] or step == look_side
		var gap := 5.5 if step == look_side else WIDTH * 0.5
		if open:
			_guard(geo, edge - side * span, edge - side * gap, false)
			_guard(geo, edge + side * gap, edge + side * span, false)
			_threshold(geo, edge, normal)
		else:
			_guard(geo, edge - side * span, edge + side * span, false)
		if step == look_side:
			_overlook(deck, geo, edge, normal)
	_accumulate(total, geo.commit(deck))
	total["shapes"] += 1


static func _threshold(geo: G, edge: Vector3, normal: Vector3) -> void:
	var rotation := Basis(Vector3.UP, atan2(normal.x, normal.z))
	for direction: float in [-1.0, 1.0]:
		var side := rotation.x * direction
		geo.box(edge - normal * 0.46 + side * 2.35 + Vector3.UP * 0.017, Vector3(0.30, 0.029, 0.65), F.PAINT, rotation)


static func _overlook(deck: Node3D, geo: G, edge: Vector3, normal: Vector3) -> void:
	var tangent := Vector3.UP.cross(normal)
	var beginning := edge - normal * 0.19
	var end := edge + normal * 6.8
	var floor := PackedVector3Array([beginning - tangent * 5.5, end - tangent * 4.8, end + tangent * 5.5, beginning + tangent * 5.5])
	var visible_floor := PackedVector3Array()
	for point in floor:
		visible_floor.append(point - Vector3.UP * 0.026)
	G.slab(deck, visible_floor, floor, 1.02, F.DECK)
	_guard(geo, floor[0], floor[1], false)
	_guard(geo, floor[1], floor[2], false)
	_guard(geo, floor[2], floor[3], false)
	for side: float in [-1.0, 1.0]:
		var start := edge + tangent * (side * 4.65)
		geo.beam(start - normal * 1.83 + Vector3.DOWN * 6.5, start + normal * 5.9 + Vector3.DOWN * 0.73, 0.74, 0.65, F.METAL)
		for wire in 3:
			var inner := start - normal * 6.6 + tangent * (side * wire * 0.11) + Vector3.UP * 0.055
			var curve := start + normal * (2.65 + wire * 0.62) + tangent * side * -0.32 + Vector3.UP * 0.12
			var hook := start + normal * 5.95 + tangent * side * 0.15 + Vector3.UP * 0.10
			geo.tube(inner, curve, 0.036 + wire * 0.009, F.METAL)
			geo.tube(curve, hook, 0.036 + wire * 0.009, F.METAL)
	var mark := Marker3D.new()
	mark.name = "Overlook"
	mark.position = edge + normal * 5.20 + tangent * 3.52 + Vector3.UP * 1.68
	mark.basis = Basis(Vector3.UP, atan2(normal.x, normal.z) + PI)
	deck.add_child(mark)


static func _guard(geo: G, a: Vector3, b: Vector3, freight: bool) -> void:
	var length := a.distance_to(b)
	if length < 0.06:
		return
	var uprights := maxi(1, ceili(length / (5.6 if freight else 2.75)))
	var barrier := 1.22 if freight else 1.11
	# Полная плоскость нужна физике, а стойки и поручни оставляют вид вниз.
	geo.guard_collider(a, b, 0.16, barrier)
	var curb := 0.50 if freight else 0.18
	geo.beam(a + Vector3.UP * curb * 0.5, b + Vector3.UP * curb * 0.5, 0.29, curb, F.DARK)
	geo.tube(a + Vector3.UP * barrier, b + Vector3.UP * barrier, 0.065 if freight else 0.046, F.RUST)
	geo.tube(a + Vector3.UP * 0.65, b + Vector3.UP * 0.65, 0.032, F.METAL)
	for i in range(1, uprights + 1):
		var p := a.lerp(b, (float(i) - 0.5) / float(uprights))
		geo.box(p + Vector3.UP * (barrier * 0.5), Vector3(0.15, barrier, 0.15), F.RUST)
		geo.box(p + Vector3.UP * 0.11, Vector3(0.32, 0.12, 0.32), F.METAL)


static func _bridge_path(a: Vector3, b: Vector3, source: Vector3, incoming: Vector3) -> Array[Vector3]:
	var direction := (b - a).normalized()
	if direction.dot(source) > 0.95 and direction.dot(incoming) > 0.95:
		return [a, b]
	var entry := minf(7.3, a.distance_to(b) * 0.17)
	return [a, a + source * entry, b - incoming * entry, b]


static func _bridge_offsets(points: Array[Vector3], source: Vector3, incoming: Vector3) -> Array[Vector3]:
	var across: Array[Vector3] = [Vector3.UP.cross(source)]
	for i in range(1, points.size() - 1):
		var before := Vector3.UP.cross((points[i] - points[i - 1]).normalized())
		var after := Vector3.UP.cross((points[i + 1] - points[i]).normalized())
		var bisector := (before + after).normalized()
		across.append(bisector / maxf(bisector.dot(after), 0.55))
	across.append(Vector3.UP.cross(incoming))
	return across


static func _build_bridge(parent: Node3D, edge: Dictionary, total: Dictionary) -> void:
	var node := Node3D.new()
	node.name = "Bridge_%d" % parent.get_child_count()
	node.position = (edge["from"] + edge["to"]) * 0.5
	parent.add_child(node)
	var points: Array[Vector3] = []
	points.assign(edge["path"])
	var across := _bridge_offsets(points, edge["from_normal"], -edge["to_normal"])
	var imported: bool = edge["post_office"]
	var grade := 0.024 if imported else 0.0
	for i in points.size():
		points[i] -= node.position + Vector3.UP * grade
	var freight: bool = is_equal_approx(float(edge["level"]), STREET_LEVEL)
	var thickness := 2.1 if freight else 0.94
	var geo := G.new()
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var direction := (b - a).normalized()
		var offset_a := across[i]
		var offset_b := across[i + 1]
		var visible := _bridge_footprint(a, b, offset_a, offset_b)
		var expanded := _bridge_footprint(a - direction * 0.37, b + direction * 0.37, offset_a, offset_b)
		G.slab(node, visible, expanded, thickness, F.DECK)
		total["shapes"] += 1
		var dock_gap := direction * POST_PORT.distance_to(POST_DOCK) if imported else Vector3.ZERO
		_bridge_details(geo, a, b - dock_gap, offset_a, offset_b, thickness, freight, imported)
	_accumulate(total, geo.commit(node))


static func _bridge_footprint(a: Vector3, b: Vector3, offset_a: Vector3, offset_b: Vector3) -> PackedVector3Array:
	var first := offset_a * (WIDTH * 0.5)
	var second := offset_b * (WIDTH * 0.5)
	return PackedVector3Array([a - first, b - second, b + second, a + first])


static func _bridge_details(geo: G, a: Vector3, b: Vector3, across_a: Vector3, across_b: Vector3,
		thickness: float, freight: bool, imported: bool) -> void:
	var length := a.distance_to(b)
	for side: float in [-1.0, 1.0]:
		var start := a + across_a * (side * (WIDTH * 0.5 - 0.12))
		var end := b + across_b * (side * (WIDTH * 0.5 - 0.12))
		_guard(geo, start, end, freight)
		var under := Vector3.DOWN * (thickness + 0.30)
		geo.beam(start + under, end + under, 0.34, 0.56, F.METAL)
		if freight:
			geo.beam(start + under * 1.65, end + under * 1.65, 0.44, 0.64, F.METAL)
		var supports := maxi(1, floori(length / 12.0))
		for i in supports:
			var p := start.lerp(end, (float(i) + 0.16) / supports)
			var q := start.lerp(end, (float(i) + 0.83) / supports)
			geo.beam(p + under, q + Vector3.DOWN * 0.27, 0.28, 0.28, F.PANEL)
		if freight or imported:
			geo.tube(start + Vector3.DOWN * 1.0, end + Vector3.DOWN * 1.0, 0.27, F.RUST)
		if imported:
			_bridge_cables(geo, start, end, across_a * -side)
	var stripes := maxi(1, floori(length / 6.1))
	var direction := (b - a).normalized()
	var mark_side := Vector3.UP.cross(direction)
	var mark_basis := Basis.looking_at(direction, Vector3.UP, true)
	for i in stripes:
		var center := a.lerp(b, (float(i) + 0.4) / stripes)
		geo.box(center + mark_side * 1.60 + Vector3.UP * 0.020, Vector3(0.17, 0.026, minf(length * 0.26, 1.7)), F.PAINT, mark_basis)


static func _bridge_cables(geo: G, a: Vector3, b: Vector3, inward: Vector3) -> void:
	for line in 3:
		var p := a + inward * (0.29 + line * 0.17) + Vector3.UP * (0.075 + line * 0.012)
		var q := a.lerp(b, 0.18 + line * 0.027) + inward * (0.55 + line * 0.15) + Vector3.UP * 0.09
		var r := a.lerp(b, 0.44 + line * 0.022) + inward * 0.39 + Vector3.UP * 0.11
		var s := b + inward * 0.29 + Vector3.UP * 0.09
		geo.tube(p, q, 0.036, F.METAL)
		geo.tube(q, r, 0.036, F.METAL)
		geo.tube(r, s, 0.036, F.METAL)


static func _build_lower_works(parent: Node3D, total: Dictionary) -> void:
	var node := Node3D.new()
	node.name = "LowerSortingBasin"
	parent.add_child(node)
	var geo := G.new()
	var bases: Array[Array] = [
		[Vector3(-36, 0, -349), Vector3(100, 169, 83), -18.0],
		[Vector3(37, 0, -506), Vector3(117, 218, 95), 8.0],
		[Vector3(-53, 0, -652), Vector3(106, 246, 69), -13.0],
		[Vector3(11, 0, -813), Vector3(142, 157, 91), 4.0],
	]
	for spec in bases:
		var base: Vector3 = spec[0]
		var size: Vector3 = spec[1]
		var basis := Basis(Vector3.UP, deg_to_rad(float(spec[2])))
		geo.box(base + Vector3.UP * (size.y * 0.5), size, F.DARK, basis)
		geo.box(base + Vector3.UP * (size.y + 6.0) - basis.z * 13.4, Vector3(size.x * 0.71, 12.0, size.z * 0.6), F.CONCRETE, basis)
		for row: int in range(1, floori(size.y / 17.0)):
			var strip := base + Vector3.UP * (float(row) * 17.0) + basis.z * size.z * 0.5
			geo.box(strip + basis.z * 0.5, Vector3(size.x * 0.72, 4.0, 1.26), F.GLASS, basis)
			geo.box(strip + basis.z * 1.17 + Vector3.DOWN * 2.54, Vector3(size.x * 0.79, 1.23, 2.40), F.CONCRETE, basis)
		for edge: float in [-1.0, 1.0]:
			var center := base + basis.x * edge * size.x * 0.27 + basis.z * size.z * 0.48
			geo.batter(center + Vector3.UP * size.y * 0.22,
				Vector3(11.0, size.y * 0.44, 18.0), basis.z, F.CONCRETE)
	var duct := [Vector3(110, 246, -534), Vector3(91, 246, -533), Vector3(37, 223, -500),
		Vector3(-18, 223, -500), Vector3(-53, 253, -635), Vector3(-113, 253, -663)]
	for line in 2:
		var offset := Vector3(0, 0, -4.0 * float(line))
		for i in duct.size() - 1:
			geo.tube(duct[i] + offset, duct[i + 1] + offset, 1.42, F.METAL)
	_accumulate(total, geo.commit(node))


static func _mount_post(parent: Node3D) -> Node3D:
	if not ResourceLoader.exists(POST_PATH, "PackedScene"):
		return null
	var scene := load(POST_PATH) as PackedScene
	if scene == null:
		return null
	var post := scene.instantiate() as Node3D
	var deck := post.find_child("PostalCargoDeck", true, false) as MeshInstance3D
	if deck == null:
		post.free()
		push_warning("CentralPost.glb: no PostalCargoDeck mesh")
		return null
	post.name = "CentralPost"
	post.position = POST_ORIGIN
	parent.add_child(post)
	deck.create_trimesh_collision()
	_weather_post(post, deck)
	# Обозначаем безопасную точку стыковки на оригинальном настиле.
	var arrival := Marker3D.new()
	arrival.name = "CargoArrival"
	arrival.position = POST_DOCK - POST_ORIGIN
	post.add_child(arrival)
	return post


static func _weather_post(post: Node3D, landing: MeshInstance3D) -> void:
	var finishes := {}
	for part: MeshInstance3D in post.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null:
			continue
		for index in part.mesh.get_surface_count():
			var material := part.get_active_material(index) as BaseMaterial3D
			if material == null or material.albedo_texture != null or material.emission_enabled:
				continue
			var label := material.resource_name.to_lower()
			var kind := -1.0
			if "бетон" in label or "плиты площади" in label:
				kind = 1.0 if part == landing or "настил" in label or "плиты площади" in label else 0.0
			elif "сталь" in label or "кожухи труб" in label:
				kind = 2.0
			elif "разметка" in label:
				kind = 4.0
			if kind < 0.0:
				continue
			var key := "%d_%d" % [material.get_instance_id(), int(kind)]
			if not finishes.has(key):
				finishes[key] = G.weathered(material.albedo_color, kind)
			part.set_surface_override_material(index, finishes[key])


static func _mesh_bounds(post: Node3D) -> AABB:
	var bounds := AABB(post.position, Vector3.ZERO)
	for mesh: MeshInstance3D in post.find_children("*", "MeshInstance3D", true, false):
		var to_parent := mesh.transform
		var ancestor := mesh.get_parent_node_3d()
		while ancestor != post:
			to_parent = ancestor.transform * to_parent
			ancestor = ancestor.get_parent_node_3d()
		bounds = bounds.merge(post.transform * to_parent * mesh.get_aabb())
	return bounds


static func _accumulate(total: Dictionary, batch: Dictionary) -> void:
	for key in ["boxes", "models", "shapes", "batches"]:
		total[key] += int(batch.get(key, 0))
