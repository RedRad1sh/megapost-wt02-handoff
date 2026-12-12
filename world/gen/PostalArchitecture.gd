class_name PostalArchitecture
extends RefCounted
## Каждый профиль задаёт собственный набор несущих корпусов и наружных модулей.

const Biome := preload("res://world/gen/PostalBiome.gd")
const G := preload("res://world/gen/PostalGeometry.gd")
const F = G.Finish

enum { ARCHIVE, SORTING, EXCHANGE }


static func build(tower: Node3D, lot: Dictionary) -> Dictionary:
	var half: Vector2 = lot["half"]
	var height: float = lot["height"]
	var seed_value: int = lot["seed"]
	var style: int = lot["zone"]
	var mirror: float = lot["mirror"]
	var wings := _wings(half, height, style, mirror, seed_value)
	var openings: Array[Vector2] = []
	for level: float in lot["levels"]:
		openings.append(Vector2(level - 1.47, level + (8.1 if style == EXCHANGE else 6.5)))
	var stats := {"boxes": 0, "models": 0, "shapes": 0, "batches": 0}
	var cuts: Array[Vector2] = []
	var floor_y := 0.0
	for opening in openings:
		_split_band(cuts, floor_y, opening.x)
		floor_y = opening.y
	_split_band(cuts, floor_y, height)
	for i in cuts.size():
		var section := Node3D.new()
		section.name = "Shell_%02d" % i
		tower.add_child(section)
		var geo := G.new()
		var heights := cuts[i]
		for w in wings.size():
			var wing: Dictionary = wings[w]
			var low := maxf(heights.x, wing.get("bottom", 0.0))
			var high := minf(heights.y, wing["height"])
			if high - low < 0.8:
				continue
			_emit_wing(geo, wing, low, high, style, seed_value + w * 149)
		_channels(geo, half, heights, style, mirror)
		_add(stats, geo.commit(section))

	var supports := G.new()
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var core_height := height * (0.72 if x * mirror > 0.0 else 0.90)
			var position := Vector3(half.x * 0.54 * x, core_height * 0.5, half.y * 0.51 * z)
			supports.box(position, Vector3(9.0, core_height, 8.2), F.DARK, Basis.IDENTITY, true)
	for opening in openings:
		_channels(supports, half, opening, style, mirror)
	_ground_supports(supports, half, style, mirror, height)
	_add(stats, supports.commit(tower))
	return stats


static func _split_band(out: Array[Vector2], low: float, high: float) -> void:
	var segments := maxi(1, ceili((high - low) / 116.0))
	for i in segments:
		out.append(Vector2(lerpf(low, high, float(i) / segments), lerpf(low, high, float(i + 1) / segments)))


static func _wings(half: Vector2, high: float, style: int, mirror: float, seed_value: int) -> Array[Dictionary]:
	var wings: Array[Dictionary]
	match style:
		ARCHIVE:
			wings = [
				{"p": Vector2(-0.19 * mirror, -0.16) * half, "s": Vector2(1.21, 1.57) * half, "height": high, "secondary": false, "side": -mirror},
				{"p": Vector2(0.53 * mirror, 0.24) * half, "s": Vector2(0.78, 1.38) * half, "height": high * 0.72, "secondary": true, "side": mirror},
			]
		SORTING:
			wings = [
				{"p": Vector2(-0.18 * mirror, 0.08) * half, "s": Vector2(1.34, 1.64) * half, "height": high, "secondary": false, "side": -mirror},
				{"p": Vector2(0.62 * mirror, -0.24) * half, "s": Vector2(0.54, 1.36) * half, "height": high * 0.87, "secondary": true, "side": mirror},
			]
		_:
			wings = [
				{"p": Vector2(-0.45 * mirror, -0.16) * half, "s": Vector2(0.93, 1.46) * half, "height": high, "secondary": false, "side": -mirror},
				{"p": Vector2(0.48 * mirror, 0.23) * half, "s": Vector2(0.76, 1.30) * half, "height": high * 0.83, "secondary": true, "side": mirror},
			]
	# Верхний корпус стоит на нижнем. Смещение и сечение повторяют выбранный тип цеха.
	var main := wings[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var junction := floorf(high * rng.randf_range(0.72, 0.82) / 6.0) * 6.0
	main["height"] = junction
	main["terrace"] = true
	var section: Vector2 = main["s"]
	var center: Vector2 = main["p"]
	var upper_scale := Vector2(rng.randf_range(0.63, 0.84), rng.randf_range(0.62, 0.80))
	if style == ARCHIVE:
		upper_scale.y = 0.87
	elif style == SORTING:
		upper_scale.x = 0.89
	var inset := section * (Vector2.ONE - upper_scale) * 0.48
	wings.append({
		"p": center + inset * Vector2(-mirror * 0.68, rng.randf_range(-0.72, 0.72)),
		"s": section * upper_scale, "bottom": junction, "height": high,
		"secondary": false, "side": -mirror,
	})
	# Посадочный венец сортировочного отсека и вытянутый архивный блок сидят на своём крыле.
	var wing: Dictionary = wings[1]
	var width: Vector2 = wing["s"]
	var landing: Vector2 = wing["p"]
	var annex_level := minf(float(wing["height"]) - 33.0, high * rng.randf_range(0.39, 0.58))
	var annex_center := landing + Vector2(0.14 * mirror * width.x, 0.052 * width.y)
	var annex_size := width * (Vector2(0.82, 0.94) if style == ARCHIVE else Vector2(1.06, 0.63))
	wings.append({
		"p": annex_center, "s": annex_size, "bottom": annex_level - (50.0 if style == ARCHIVE else 26.0),
		"height": annex_level, "secondary": true, "side": mirror, "annex": true,
	})
	return wings


static func _emit_wing(geo: G, wing: Dictionary, low: float, high: float, style: int, seed_value: int) -> void:
	var size: Vector2 = wing["s"]
	var point: Vector2 = wing["p"]
	var minor: bool = wing["secondary"]
	var body := F.DARK if minor else F.CONCRETE
	var capped := is_equal_approx(high, float(wing["height"]))
	var pitched: bool = capped and not minor and not wing.get("terrace", false)
	var crown_depth := minf((high - low) * 0.52, 26.0 if style == SORTING else 35.0)
	var solid_top := high - crown_depth if pitched else high
	var height := solid_top - low
	geo.box(Vector3(point.x, (solid_top + low) * 0.5, point.y), Vector3(size.x, height, size.y), body, Basis.IDENTITY, true)
	var sides: Array[Vector3] = [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT * float(wing["side"])]
	if wing.get("annex", false):
		sides = [Vector3.BACK, Vector3.RIGHT * float(wing["side"])]
	elif not minor and style == EXCHANGE:
		sides.append(-sides.back())
	for side in sides:
		var along_x := absf(side.z) > 0.5
		var depth := size.y if along_x else size.x
		var span := size.x if along_x else size.y
		var face := Vector3(point.x, 0.0, point.y) + side * depth * 0.5
		_facade(geo, face, side, span, low, solid_top, (style + 1) % 3 if minor else style, seed_value, minor)
	if capped and not pitched:
		geo.box(Vector3(point.x, high - 1.0, point.y), Vector3(size.x + 1.9, 1.7, size.y + 1.9), F.DARK)
	elif pitched:
		var normal := Vector3.RIGHT * float(wing["side"])
		geo.batter(Vector3(point.x, solid_top + crown_depth * 0.5, point.y),
			Vector3(size.y, crown_depth, size.x), normal, body)
		var basis := Basis(Vector3.UP, atan2(normal.x, normal.z))
		for i in 5:
			var roof_rib := Vector3(point.x, solid_top, point.y) + basis.x * (float(i - 2) * size.y * 0.173)
			geo.beam(roof_rib + normal * (size.x * 0.48),
				roof_rib + normal * (size.x * -0.14) + Vector3.UP * (crown_depth - 1.0), 1.04, 0.89, F.PANEL)


static func service_bays(geo: G, lot: Dictionary, level: float, biome: Biome.Kind, reserved: Rect2 = Rect2()) -> void:
	var style: int = lot["zone"]
	var wings := _wings(lot["half"], lot["height"], style, lot["mirror"], lot["seed"])
	var ceiling := 8.1 if style == EXCHANGE else 6.5
	var height := ceiling + 1.44
	var fixtures := Biome.wall(biome)
	var finish := [F.PANEL, F.METAL, F.DARK, G.BIOME_SIGNAL_BASE + biome]
	for wing: Dictionary in wings:
		if float(wing["height"]) < level + ceiling or float(wing.get("bottom", 0.0)) > level:
			continue
		var wing_size: Vector2 = wing["s"]
		var wing_center: Vector2 = wing["p"]
		var occupied := Rect2(wing_center - wing_size * 0.5, wing_size)
		var clearance := 6.65 if not wing["secondary"] else 9.1
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				var plot := Rect2(Vector2(x, z) * (clearance + 36.0) - Vector2.ONE * 36.0, Vector2.ONE * 72.0)
				var room := occupied.intersection(plot)
				if room.size.x < 4.0 or room.size.y < 4.0:
					continue
				if room.intersects(reserved):
					_reserve_room(geo, room, room.intersection(reserved), ceiling, height, wing["secondary"])
					continue
				var c := room.get_center()
				var center := Vector3(c.x, ceiling - height * 0.5, c.y)
				geo.box(center, Vector3(room.size.x, height, room.size.y), F.DARK if wing["secondary"] else F.CONCRETE, Basis.IDENTITY, true)
				var wall := Vector3(signf(c.x), 0.0, 0.0)
				var frame := Basis(Vector3.UP, atan2(wall.x, wall.z))
				var face := Vector3(c.x, 3.15, c.y) + wall * (room.size.x * 0.5)
				geo.box(face + wall * 0.20 + Vector3.UP * 0.56, Vector3(room.size.y * 0.83, 1.33, 0.34), F.GLASS, frame)
				if not wing["secondary"]:
					var base := face + wall * 0.024 - Vector3.UP * face.y
					for piece: Array in fixtures:
						geo.box(base + frame * (piece[0] as Vector3), piece[1], finish[piece[2]], frame)
				if style == SORTING:
					geo.box(face + wall * 0.45 + Vector3.DOWN * 2.66, Vector3(room.size.y * 0.85, 0.34, 0.86), F.PANEL, frame)


# Partitions and colliders leave the same opening in all overlapping wings.
static func _reserve_room(geo: G, bay: Rect2, cut: Rect2, ceiling: float, height: float, minor: bool) -> void:
	var remaining := [
		Rect2(bay.position, Vector2(cut.position.x - bay.position.x, bay.size.y)),
		Rect2(Vector2(cut.end.x, bay.position.y), Vector2(bay.end.x - cut.end.x, bay.size.y)),
		Rect2(Vector2(cut.position.x, bay.position.y), Vector2(cut.size.x, cut.position.y - bay.position.y)),
		Rect2(Vector2(cut.position.x, cut.end.y), Vector2(cut.size.x, bay.end.y - cut.end.y)),
	]
	for area: Rect2 in remaining:
		if area.size.x < 0.02 or area.size.y < 0.02:
			continue
		var center := area.get_center()
		geo.box(Vector3(center.x, ceiling - height * 0.5, center.y),
			Vector3(area.size.x, height, area.size.y), F.DARK if minor else F.CONCRETE, Basis.IDENTITY, true)


static func _facade(geo: G, face: Vector3, normal: Vector3, span: float, low: float, high: float, style: int, seed_value: int, minor: bool) -> void:
	var basis := Basis(Vector3.UP, atan2(normal.x, normal.z))
	var tangent := basis.x
	var tall := high - low
	var cy := (high + low) * 0.5
	var edge := minf(span * 0.14, 4.0)
	var window_span := span - edge * 2.0
	var rib_count := 5 if style == SORTING else (maxi(3, roundi(window_span / 5.8)) if style == ARCHIVE else 3)
	var slot := window_span / float(rib_count)
	var first := -window_span * 0.5

	# Несущие простенки идут вдоль всего фасада, прерываются только у полезных проёмов.
	for end: float in [-1.0, 1.0]:
		var pier := face + tangent * end * (span * 0.5 - edge * 0.46)
		geo.box(pier + Vector3.UP * cy + normal * 0.78, Vector3(edge * 0.72, tall - 0.1, 1.74), F.PANEL if not minor else F.DARK, basis)
	for index in range(1, rib_count):
		var x := first + float(index) * slot
		var width := 0.72 if style == ARCHIVE else (1.2 if style == SORTING else 2.05)
		geo.box(face + tangent * x + Vector3.UP * cy + normal * 0.97,
			Vector3(width, tall - 0.16, 2.05 if style != ARCHIVE else 2.58), F.CONCRETE, basis)

	var floor_step := 5.65 if style == ARCHIVE else (8.60 if style == SORTING else 6.30)
	var first_row := ceili((low + floor_step * 0.52) / floor_step)
	var last_row := floori((high - floor_step * 0.48) / floor_step)
	for row in range(first_row, last_row + 1):
		var height := float(row) * floor_step
		var strip := face + Vector3.UP * height
		if style == SORTING:
			geo.box(strip + normal * 1.36 + Vector3.DOWN * 1.48, Vector3(span - 0.8, 1.38, 3.24), F.PANEL, basis)
		elif style == ARCHIVE and posmod(row + seed_value, 4) == 0:
			geo.box(strip + normal * 1.01 + Vector3.DOWN * 1.24, Vector3(span - 1.2, 0.27, 1.93), F.CONCRETE, basis)
		elif posmod(row + seed_value, 6) == 0:
			geo.box(strip + normal * 1.10 + Vector3.DOWN * 2.21, Vector3(span - 1.2, 1.06, 2.53), F.PANEL, basis)
		for col in rib_count:
			var station := strip + tangent * (first + (float(col) + 0.5) * slot)
			var sample := posmod(hash(Vector3i(row + seed_value, col, int(normal.x * 5 + normal.z * 7))), 101)
			var glass := F.GLASS
			if sample < 5 and posmod(row + (col >> 1), 9) < 4:
				glass = F.WARM_GLASS
			elif sample > 89 and style == EXCHANGE:
				glass = F.COLD_GLASS
			match style:
				ARCHIVE:
					geo.box(station + normal * 0.20, Vector3(slot * 0.58, 2.3, 0.34), glass, basis)
				SORTING:
					geo.box(station + normal * 0.22, Vector3(slot * 0.82, 2.63, 0.40), glass, basis)
					if not minor:
						geo.box(station + normal * 0.62, Vector3(0.32, 2.49, 0.68), F.METAL, basis)
				EXCHANGE:
					if posmod(row + col, 6) == 0:
						geo.box(station + normal * 0.76, Vector3(slot * 0.77, 4.01, 1.81), F.DARK, basis)
						for louver in [-1.0, 0.0, 1.0]:
							geo.box(station + normal * 1.82 + Vector3.UP * louver, Vector3(slot * 0.74, 0.25, 0.74), F.METAL, basis)
					else:
						for offset in [-0.23, 0.23]:
							geo.box(station + tangent * (offset * slot) + normal * 0.20,
								Vector3(slot * 0.30, 2.6, 0.34), glass, basis)
	var band_step := 53.0 if style == SORTING else 71.0
	for i in range(ceili((low + 10.0) / band_step), floori((high - 10.0) / band_step) + 1):
		var p := face + Vector3.UP * (float(i) * band_step)
		geo.box(p + normal * 1.18, Vector3(span + 0.35, 3.8, 3.16), F.DARK, basis)
		if style == SORTING:
			geo.box(p + normal * 2.94 + Vector3.DOWN * 0.6, Vector3(window_span * 0.48, 1.12, 1.16), F.RUST, basis)


static func _channels(geo: G, half: Vector2, heights: Vector2, style: int, mirror: float) -> void:
	var x := half.x * (0.84 if style != EXCHANGE else 0.96) * mirror
	var runner := Vector3(x, 0, half.y * (0.51 if style == SORTING else 0.42))
	var low := heights.x
	var high := heights.y
	var radius := 1.47 if style == SORTING else 0.82
	# Стояки и хомуты дают дополнительный масштаб рядом с оконной сеткой.
	for strand in (2 if style != ARCHIVE else 1):
		var foot := runner + Vector3(0, low, strand * 2.82)
		var top := runner + Vector3(0, high, strand * 2.82)
		geo.tube(foot, top, radius, F.METAL)
		for y in range(ceili((low + 0.7) / 21.0), floori((high - 0.7) / 21.0) + 1):
			var collar := Vector3(foot.x, float(y) * 21.0, foot.z)
			geo.tube(collar + Vector3.DOWN * 0.32, collar + Vector3.UP * 0.32, radius * 1.20, F.RUST)
			geo.box(collar - Vector3.RIGHT * mirror * 1.90, Vector3(3.82, 0.58, 1.2), F.DARK)


static func _ground_supports(geo: G, half: Vector2, style: int, mirror: float, height: float) -> void:
	var face := Vector3.RIGHT * mirror
	var depth := half.x * 0.57
	var support_height := height * (0.25 if style == ARCHIVE else 0.21)
	for row in 3:
		var z := (float(row) - 1.0) * half.y * 0.54
		var center := Vector3(half.x * mirror * 0.77, support_height * 0.5, z)
		geo.batter(center, Vector3(half.y * 0.40, support_height, depth), face, F.DARK if row == 1 else F.CONCRETE)
		geo.beam(center + Vector3.DOWN * support_height * 0.40 + face * (depth * 0.38),
			center + Vector3.UP * support_height * 0.37 - face * (depth * 0.30), 1.34, 1.2, F.PANEL)


static func _add(total: Dictionary, values: Dictionary) -> void:
	for key in total:
		total[key] += int(values.get(key, 0))
