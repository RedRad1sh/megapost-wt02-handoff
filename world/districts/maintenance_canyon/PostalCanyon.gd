extends RefCounted
## Самостоятельный модуль. Локальная ось +Z ведёт в следующую секцию.

const G := preload("res://world/districts/maintenance_canyon/CanyonGeometry.gd")
const LENGTH := 48.0
const LEVELS: Array[float] = [-26.0, -13.0, 0.0, 15.0, 32.0]
const BAY := 6.0
const LANE := 11.4
const WALK_W := 3.6
const EDGE := LANE - WALK_W * 0.5
const STAIR_X := 7.85
const STAIR_W := 2.7
const BOTTOM := -215.0
const TOP := 134.0
const CONCRETE := Color("#728492")
const PANEL := Color("#8799a2")
const DARK := Color("#3f505d")
const SHADOW := Color("#252f35")
const STEEL := Color("#48545d")
const OXIDE := Color("#92532f")
const PAINT := Color("#a0704b")
const LIGHT := Color("#d6aa7c")
const SIDES: Array[float] = [-1.0, 1.0]


static func plan(seed_value: int, index: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	var walls: Array[Dictionary] = []
	var bridges: Array[Dictionary] = []
	var stairs: Array[Dictionary] = []
	for side in SIDES:
		for bay in 8:
			var address := index * 8 + bay
			rng.seed = hash(Vector3i(seed_value, address, int(side)))
			walls.append({
				"side": side, "z": (float(bay) + 0.5) * BAY,
				"face": 14.1 + rng.randf_range(0.01, 1.79) + sin(address * 0.42 + side) * 0.42,
				"profile": posmod(floori(float(address + int(side)) / 2.0) + int(rng.randi_range(0, 1)), 4),
				"tone": rng.randf_range(0.0, 0.22), "offset": rng.randf_range(-2.15, 2.15),
				"console": posmod(address + int(side), 5) == 0,
			})
	var has_stairs := posmod(index, 2) == 0
	for tier in LEVELS.size():
		rng.seed = hash(Vector3i(seed_value, index, tier + 17))
		var z := rng.randf_range(21.5, 26.5) if has_stairs else rng.randf_range(6.8, 41.2)
		bridges.append({"tier": tier, "z": z, "width": rng.randf_range(3.45, 4.75),
			"closed": tier != 2 and rng.randf() < 0.38, "crossbeam": rng.randf_range(0.60, 1.48)})
	if has_stairs:
		for tier in LEVELS.size() - 1:
			var side := SIDES[tier % 2]
			var start := 5.8 if tier % 2 == 0 else 42.2
			stairs.append({"side": side, "low": tier,
				"a": Vector3(side * STAIR_X, LEVELS[tier], start),
				"b": Vector3(side * STAIR_X, LEVELS[tier + 1], LENGTH - start)})
	return {"section": index, "walls": walls, "bridges": bridges, "stairs": stairs}


static func bounds(index: int) -> AABB:
	return AABB(Vector3(-36.0, BOTTOM - 1.0, index * LENGTH - 0.09), Vector3(72.0, TOP - BOTTOM + 4.0, LENGTH + 0.18))


static func build_section(parent: Node3D, seed_value: int, index: int,
		district_transform := Transform3D.IDENTITY, with_collision := true) -> Dictionary:
	var section := Node3D.new()
	section.name = "MaintenanceCanyon_%d" % index
	section.transform = district_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, index * LENGTH))
	parent.add_child(section)
	var design := plan(seed_value, index)
	var geo := G.new()
	for bank: Dictionary in design.walls:
		_wall(geo, bank)
	for bridge: Dictionary in design.bridges:
		_bridge(geo, bridge)
	for stair: Dictionary in design.stairs:
		_stair(geo, stair)
	_deep_services(geo, index)
	var sockets := {}
	for tier in LEVELS.size():
		for side in SIDES:
			_gallery(geo, side, tier, design)
			var bank_name := "L" if side < 0.0 else "R"
			for end in ["Near", "Far"]:
				var key := "%s_%s_%d" % [end, bank_name, tier]
				var direction := Vector3.FORWARD if end == "Near" else Vector3.BACK
				var z := 0.0 if end == "Near" else LENGTH
				sockets[key] = _marker(section, key, Vector3(side * LANE, LEVELS[tier], z), direction)
	var entry := _marker(section, "Spawn", Vector3(-LANE, 0.055, 10.30), Vector3.BACK)
	return {"node": section, "plan": design, "sockets": sockets, "spawn": entry,
		"stats": geo.commit(section, with_collision)}


static func _marker(section: Node3D, label: String, at: Vector3, facing: Vector3) -> Marker3D:
	var socket := Marker3D.new()
	socket.name = label
	socket.transform = Transform3D(Basis.looking_at(facing, Vector3.UP), at)
	section.add_child(socket)
	return socket


static func _wall(geo: G, bay: Dictionary) -> void:
	var side: float = bay.side
	var z: float = bay.z
	var face: float = bay.face
	var scale: float = bay.tone
	var tone := CONCRETE.lerp(DARK, scale)
	var profile: int = bay.profile
	# Корпус остаётся за галереями. Все выступы отсчитываются от его внутренней грани.
	geo.box(Vector3((face + 9.6) * side, (TOP + BOTTOM) * 0.5, z),
		Vector3(19.2, TOP - BOTTOM, BAY), tone, Basis.IDENTITY, true)
	for y in [-181.0, -139.0, -100.0, -64.0, -41.0, -6.0, 7.1, 23.5, 42.5, 58.0, 81.0, 108.0, 129.0]:
		var dy := float(y) + float(bay.offset) * 0.22
		var lip := 0.38 if absf(dy) < 47.0 else 1.15
		geo.box(Vector3(side * (face - lip * 0.30), dy, z), Vector3(lip, 0.85, BAY - 0.13), PANEL.lerp(tone, 0.32))
	for band in range(-6, 5):
		var y := float(band) * 22.0 + float(bay.offset)
		match profile:
			0:
				_recess(geo, side, face, Vector2(y + 4.00, z), Vector2(4.95, 2.7), tone)
				_recess(geo, side, face, Vector2(y + 9.80, z - 1.24), Vector2(1.95, 1.23), tone)
			1:
				_recess(geo, side, face, Vector2(y + 5.32, z - 1.22), Vector2(1.39, 6.6), tone)
				_recess(geo, side, face, Vector2(y + 6.22, z + 0.98), Vector2(2.01, 7.5), tone)
			2:
				geo.box(Vector3(side * (face - 0.143), y + 5.15, z), Vector3(0.32, 6.2, 4.28), DARK)
				for i in 6:
					geo.box(Vector3(side * (face - 0.425), y + 3.30 + i * 0.77, z), Vector3(0.26, 0.29, 4.10), STEEL)
				geo.box(Vector3(side * (face - 0.63), y + 7.05, z + 1.92), Vector3(0.25, 3.5, 0.47), OXIDE)
			_:
				geo.box(Vector3(side * (face - 0.50), y + 5.98, z + 0.12), Vector3(1.03, 7.8, 3.18), tone.lightened(0.09))
				_recess(geo, side, face - 1.02, Vector2(y + 6.05, z + 0.10), Vector2(2.02, 4.8), tone)
		if (band + profile) % 3 == 0:
			var height := y + 11.5
			geo.box(Vector3(side * (face - 0.65), height, z), Vector3(1.35, 0.4, 4.3), STEEL)
			for across in [-1.63, 1.66]:
				geo.beam(Vector3(side * (face + .02), height - 1.47, z + across),
					Vector3(side * (face - 1.32), height - .23, z + across), .16, .18, OXIDE)
	var pipe_tint := OXIDE if profile in [2, 3] else STEEL
	var pipe_x := side * (face - .245)
	var pipe_z := z + (2.12 if profile % 2 == 0 else -2.08)
	var start_y := -132.0 + profile * 9.2
	var stop_y := 108.0 + profile * 4.6
	geo.tube(Vector3(pipe_x, start_y, pipe_z), Vector3(pipe_x, stop_y, pipe_z),
		.141 if profile != 2 else .267, pipe_tint)
	for y in [-91.5, -52.5, -16.2, 9.3, 34.3, 67.0, 104.3]:
		geo.box(Vector3(pipe_x, y, pipe_z), Vector3(.53, .19, .64), OXIDE if profile == 0 else STEEL)
	if bay.console:
		_pylon(geo, side, face, z, 58.0 + float(bay.offset) * 1.72, tone)
		_pylon(geo, side, face, z, -56.0 + float(bay.offset) * 2.1, tone.darkened(.07))


static func _pylon(geo: G, side: float, face: float, z: float, y: float, tone: Color) -> void:
	geo.box(Vector3(side * (face - 1.42), y, z), Vector3(3.10, 15.8, 5.76), tone)
	geo.box(Vector3(side * (face - 2.23), y + 8.20, z), Vector3(4.62, .74, 5.73), PANEL)
	_recess(geo, side, face - 2.985, Vector2(y - 2.7, z - .17), Vector2(4.14, 5.33), tone)
	for offset in [-1.68, .91]:
		geo.beam(Vector3(side * (face + .04), y - 11.1, z + offset),
			Vector3(side * (face - 3.34), y - 7.69, z + offset), .43, .62, OXIDE)


static func _recess(geo: G, side: float, face: float, center: Vector2, size: Vector2, tone: Color) -> void:
	var y := center.x
	var z := center.y
	var w := size.x
	var h := size.y
	geo.box(Vector3(side * (face - .03), y, z), Vector3(.12, h, w), SHADOW)
	for s in SIDES:
		geo.box(Vector3(side * (face - .20), y, z + s * w * .47), Vector3(.31, h + .12, .18), tone.lightened(.08))
		geo.box(Vector3(side * (face - .22), y + s * h * .48, z), Vector3(.37, .15, w), DARK)
	geo.box(Vector3(side * (face - .16), y + h * .188, z + w * .17), Vector3(.12, h * .59, .12), STEEL)


static func _bridge(geo: G, bridge: Dictionary) -> void:
	var y: float = LEVELS[bridge.tier]
	var z: float = bridge.z
	var w: float = bridge.width
	var tint := CONCRETE.lerp(PANEL, 0.44)
	geo.box(Vector3(0, y - .49, z), Vector3(EDGE * 2.0, .98, w), tint)
	geo.collider(Vector3(0, y - .49, z), Vector3(EDGE * 2.0 + .10, .98, w))
	var crossbeam: float = bridge.crossbeam
	geo.box(Vector3(0, y - .98 - crossbeam * .50, z), Vector3(EDGE * 1.95, crossbeam, w * .59), tint.darkened(.09))
	for side in SIDES:
		var lip := z + side * (w * .5 - .05)
		geo.box(Vector3(0, y - .54, lip), Vector3(EDGE * 2.0, .62, .23), DARK)
		_rail(geo, Vector3(-EDGE, y, lip), Vector3(EDGE, y, lip), 0.96, 7)
		geo.box(Vector3(0, y - 1.38, z + side * 1.02), Vector3(EDGE * 2.0, .27, .29), OXIDE)
		for i in range(-4, 4):
			geo.beam(Vector3((i + .5) * 2.17, y - 1.43, z + side * 1.02),
				Vector3((i + 1) * 2.17, y - .88, z + side * 1.53), .12, .16, STEEL)
		var end := side * (EDGE - 0.48)
		geo.box(Vector3(end, y - 1.03, z), Vector3(.71, 1.02, w + .35), DARK)
		geo.beam(Vector3(end + side * 2.52, y - 3.35, z),
			Vector3(end - side * 1.64, y - .89, z), .79, .47, OXIDE)
		geo.box(Vector3(end, y + .017, z), Vector3(.26, .04, w - .63), PAINT)
		geo.box(Vector3(end - side * .66, y - .43, z - w * .5 - .11),
			Vector3(.31, .11, .11), LIGHT, Basis.IDENTITY, false, 1.0, .42)
	if bridge.closed:
		geo.box(Vector3(0, y + 3.50, z), Vector3(EDGE * 2.0, .51, w + .26), DARK)
		for i in range(-3, 4):
			for s in SIDES:
				geo.box(Vector3(i * 2.49, y + 1.73, z + s * (w * .50 + .045)),
					Vector3(.20, 3.46, .20), OXIDE)
	_cable(geo, Vector3(-10.73, y - 1.41, z - 1.48), Vector3(11.0, y - 1.56, z - 1.51), 2.35, .052)


static func _gallery(geo: G, side: float, tier: int, design: Dictionary) -> void:
	var y: float = LEVELS[tier]
	var x := side * LANE
	geo.box(Vector3(x, y - .39, LENGTH * .5), Vector3(WALK_W, .78, LENGTH), CONCRETE)
	geo.collider(Vector3(x, y - .39, LENGTH * .5), Vector3(WALK_W + .045, .78, LENGTH + .035))
	for b: Dictionary in design.walls:
		if b.side != side:
			continue
		var fill: float = b.face - (LANE + WALK_W * .5) + .075
		geo.box(Vector3(side * (b.face - fill * .5), y - .40, b.z),
			Vector3(fill, .80, BAY), PANEL, Basis.IDENTITY, true)
		if b.profile == 2:
			geo.beam(Vector3(side * (b.face + .15), y - 3.40, b.z),
				Vector3(side * (EDGE + .58), y - .72, b.z), .86, .59, DARK)
			geo.box(Vector3(side * (b.face - .16), y - 2.21, b.z), Vector3(.46, 3.10, .84), DARK)
		elif b.profile != 1:
			geo.beam(Vector3(side * (b.face + .15), y - 3.17, b.z),
				Vector3(side * (EDGE + .58), y - .70, b.z), .43, .41, DARK)
		geo.box(Vector3(side * (b.face - .26), y + 2.94, b.z), Vector3(.53, .11, .65),
			LIGHT, Basis.IDENTITY, false, 1.0, .25)
	var cross: Dictionary = design.bridges[tier]
	var clear: Array[Vector2] = [Vector2(cross.z - cross.width * .5, cross.z + cross.width * .5)]
	for stair: Dictionary in design.stairs:
		if stair.side != side or tier not in [stair.low, stair.low + 1]:
			continue
		var a: Vector3 = stair.a if tier == stair.low else stair.b
		var width := 1.27
		var extension := EDGE - (STAIR_X - STAIR_W * .5)
		var bridge_x := side * (EDGE - extension * .5)
		clear.append(Vector2(a.z - width, a.z + width))
		var start: Vector3 = stair.a
		var finish: Vector3 = stair.b
		var approach := signf(finish.z - start.z) if tier == stair.low else signf(start.z - finish.z)
		if tier == stair.low:
			_landing(geo, Vector3(bridge_x, y, a.z), extension, width * 2.0, .59)
		else:
			# Встречная кромка верхней площадки освобождает верхние ступени.
			_landing(geo, Vector3(bridge_x, y, a.z - approach * width * .5), extension, width, .044)
			var side_width := EDGE - (STAIR_X + STAIR_W * .5)
			var side_x := side * (EDGE - side_width * .5)
			_landing(geo, Vector3(side_x, y, a.z + approach * width * .5), side_width, width, .30)
		var inner := side * (STAIR_X - STAIR_W * .5)
		for s in SIDES:
			var cap := side * (STAIR_X + STAIR_W * .5) if s == approach else inner
			_rail(geo, Vector3(cap, y, a.z + s * width), Vector3(side * EDGE, y, a.z + s * width), .91, 2)
		_rail(geo, Vector3(inner, y, a.z - width), Vector3(inner, y, a.z + width), .91, 2)
	clear.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
	var cursor := 0.0
	for gap in clear:
		_gallery_rail(geo, side * EDGE, y, cursor, gap.x)
		cursor = maxf(cursor, gap.y)
	_gallery_rail(geo, side * EDGE, y, cursor, LENGTH)


static func _landing(geo: G, at: Vector3, width: float, depth: float, thickness: float) -> void:
	var center := at - Vector3.UP * (thickness * .5)
	geo.box(center, Vector3(width, thickness, depth), PANEL)
	geo.collider(center, Vector3(width + .048, thickness, depth + .014))


static func _gallery_rail(geo: G, edge: float, y: float, a: float, b: float) -> void:
	if b - a > .08:
		_rail(geo, Vector3(edge, y, a), Vector3(edge, y, b), .96, ceili((b - a) / 2.18))


static func _rail(geo: G, a: Vector3, b: Vector3, h: float, count: int, solid := true) -> void:
	geo.beam(a + Vector3.UP * h, b + Vector3.UP * h, .10, .096, OXIDE)
	geo.beam(a + Vector3.UP * (h * .52), b + Vector3.UP * (h * .52), .073, .064, STEEL)
	# Невидимая непрерывная полоса закрывает промежутки, включая наклонный марш.
	if solid:
		var delta := b - a
		geo.collider(a.lerp(b, .5) + Vector3.UP * h * .53, Vector3(.10, h * 1.05, delta.length()),
			Basis.looking_at(delta.normalized(), Vector3.UP, true))
	for i in count + 1:
		var at := a.lerp(b, float(i) / float(count))
		geo.box(at + Vector3.UP * h * .5, Vector3(.087, h, .087), STEEL)


static func _stair(geo: G, direction: Dictionary) -> void:
	var a: Vector3 = direction.a
	var b: Vector3 = direction.b
	var delta := b - a
	var basis := Basis.looking_at(delta.normalized(), Vector3.UP, true)
	geo.collider(a.lerp(b, .5) - basis.y * .22, Vector3(STAIR_W, .44, delta.length() + .026), basis)
	var count := ceili(delta.y / .193)
	var tread := absf(delta.z) / float(count)
	for i in count:
		var at := a.lerp(b, (float(i) + .5) / float(count))
		geo.box(at - Vector3.UP * .158, Vector3(STAIR_W, .316, tread + .007),
			PANEL if i % 9 == 0 else CONCRETE)
	for side in SIDES:
		var rim := Vector3(side * (STAIR_W * .5 - .029), 0, 0)
		geo.beam(a + rim - Vector3.UP * .27, b + rim - Vector3.UP * .27, .29, .36, DARK)
		var margin := 1.265 / absf(delta.z)
		_rail(geo, a.lerp(b, margin) + rim, a.lerp(b, 1.0 - margin) + rim, .94, ceili(delta.length() / 2.6))


static func _deep_services(geo: G, index: int) -> void:
	for i in 7:
		var y := -70.0 - i * 17.1 if i < 4 else 55.0 + (i - 4) * 24.0
		var z := 7.0 + 6.9 * float(posmod(index + i * 3, 6))
		var w := 1.8 + float(i % 3) * 1.3
		geo.box(Vector3(0, y, z), Vector3(29.6, 1.2 + float(i % 3) * .51, w), CONCRETE)
		for side in SIDES:
			geo.box(Vector3(side * 13.65, y - 1.18, z), Vector3(2.94, 1.86, w + 1.07), OXIDE)
		if i % 2 == 0:
			_cable(geo, Vector3(-14.2, y - 1.12, z + 1.51), Vector3(14.7, y - .85, z + 2.01), 3.31, .090)
	for y in [-47.0, -97.0, 69.0]:
		for side in SIDES:
			var x := side * 12.86
			geo.tube(Vector3(x, y, 0), Vector3(x, y, LENGTH), .58 if side < 0.0 else .38, OXIDE)
			for z in [4.0, 17.65, 31.25, 43.80]:
				geo.tube(Vector3(x, y, z - .13), Vector3(x, y, z + .13), .68 if side < 0.0 else .49, STEEL)
				geo.box(Vector3(side * 14.12, y, z), Vector3(2.45, .36, .56), DARK)


static func _cable(geo: G, a: Vector3, b: Vector3, sag: float, radius: float) -> void:
	var prior := a
	for i in range(1, 9):
		var t := float(i) / 8.0
		var step := a.lerp(b, t) - Vector3.UP * (4.0 * t * (1.0 - t) * sag)
		geo.tube(prior, step, radius, SHADOW)
		prior = step
