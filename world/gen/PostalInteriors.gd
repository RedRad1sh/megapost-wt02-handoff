class_name PostalInteriors
extends RefCounted
## Помещения с входом с площадки, встроенные в зарезервированные секции фасада.

const G := preload("res://world/gen/PostalGeometry.gd")
const B := preload("res://world/gen/PostalBiome.gd")
const F = G.Finish
const KRAFT := G.INTERIOR_FINISH_BASE
const PAPER := G.INTERIOR_FINISH_BASE + 1
const ENAMEL := G.INTERIOR_FINISH_BASE + 2
const FABRIC := G.INTERIOR_FINISH_BASE + 3

const ENTRY_WIDTH := 3.05
const ENTRY_HEIGHT := 3.16
const WALL := 0.32
const DECK_CLEARANCE := 6.65
const SITES := {
	Vector3i(0, 330, 0): {"id": "CourierQuarters", "caption": "ЖИЛОЙ ОТСЕК 884", "size": Vector2(10.0, 8.2),
		"side": -1.0, "height": 3.46, "biome": B.Kind.LIVING},
	Vector3i(-1, 330, 0): {"id": "SortingHall", "caption": "ГРУЗОВАЯ СОРТИРОВКА", "size": Vector2(19.0, 15.5),
		"side": -1.0, "height": 6.10, "biome": B.Kind.SORTING},
	Vector3i(1, 494, 0): {"id": "UndeliveredLettersBureau", "caption": "БЮРО НЕДОСТАВЛЕННЫХ ПИСЕМ", "size": Vector2(17.0, 13.5),
		"side": 1.0, "height": 5.33, "biome": B.Kind.ARCHIVE},
	Vector3i(-1, 678, 3): {"id": "MachineHall", "caption": "МАШИННЫЙ ЗАЛ", "size": Vector2(19.0, 14.4),
		"side": -1.0, "height": 5.93, "biome": B.Kind.MACHINE},
}


static func site(plot: Vector2i, level: float) -> Dictionary:
	return SITES.get(Vector3i(plot.x, int(level), plot.y), {})


static func footprint(room: Dictionary) -> Rect2:
	var size: Vector2 = room["size"]
	var x := DECK_CLEARANCE if room["side"] > 0.0 else -DECK_CLEARANCE - size.x
	return Rect2(Vector2(x, DECK_CLEARANCE), size)


static func build(deck: Node3D, room: Dictionary, seed_value: int) -> Dictionary:
	var area := footprint(room)
	var branch := Node3D.new()
	branch.name = room["id"]
	# +Z комнаты направлен к поперечному коридору площадки, внутрь вход ведёт по -Z.
	branch.position = Vector3(area.get_center().x, 0.0, area.position.y)
	branch.rotation.y = PI
	branch.set_meta("postal_caption", room["caption"])
	deck.add_child(branch)
	var geo := G.new()
	var size: Vector2 = room["size"]
	var high: float = room["height"]
	var signal_id := G.BIOME_SIGNAL_BASE + int(room["biome"])
	var tint: Color = B.SIGNALS[room["biome"]]
	if room.id == "UndeliveredLettersBureau":
		tint = Color("#e0b88c")
	_shell(geo, branch, size, high, signal_id, room["caption"])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	match room["id"]:
		"CourierQuarters":
			_quarters(geo, branch, size, high, signal_id)
		"SortingHall":
			_sorting(geo, branch, size, high, signal_id, rng)
		"UndeliveredLettersBureau":
			_bureau(geo, branch, size, high, signal_id, rng)
		"MachineHall":
			_machine(geo, branch, size, high, signal_id)
	_ceiling_lights(geo, branch, size, high, signal_id, tint.lerp(Color.WHITE, 0.63))
	_marker(branch, "Entrance", Vector3(0.0, 0.02, 2.75))
	_marker(branch, "Threshold", Vector3(0.0, 0.02, -0.20))
	_marker(branch, "Inside", Vector3(0.0, 0.02, -size.y * 0.68))
	return {"node": branch, "stats": geo.commit(branch)}


static func _shell(geo: G, room: Node3D, size: Vector2, high: float, signal_id: int, caption: String) -> void:
	var inner := size.x * 0.5
	var side_span := (size.x - ENTRY_WIDTH) * 0.5
	# Несущий настил принадлежит площадке. Настилка заподлицо с мостовыми подходами.
	geo.box(Vector3(0, -0.020, -size.y * 0.5), Vector3(size.x, 0.064, size.y), F.DECK)
	for side: float in [-1.0, 1.0]:
		var edge_x := side * (inner - WALL * 0.5)
		var door_side := side * ((size.x + ENTRY_WIDTH) * 0.25)
		geo.box(Vector3(edge_x, high * 0.5, -size.y * 0.5), Vector3(WALL, high, size.y), F.CONCRETE, Basis.IDENTITY, true)
		geo.box(Vector3(door_side, high * 0.5, -WALL * 0.5), Vector3(side_span, high, WALL), F.CONCRETE, Basis.IDENTITY, true)
		geo.box(Vector3(side * (ENTRY_WIDTH * 0.5 + 0.13), ENTRY_HEIGHT * 0.50, 0.031),
			Vector3(0.24, ENTRY_HEIGHT, 0.26), F.METAL)
		geo.box(Vector3(edge_x - side * 0.18, 0.21, -size.y * 0.5), Vector3(0.10, 0.42, size.y - 0.5), F.DARK)
		geo.box(Vector3(side * 1.52, 0.013, 1.0), Vector3(0.12, 0.023, 1.54), F.PAINT)
	var lintel := high - ENTRY_HEIGHT
	geo.box(Vector3(0, ENTRY_HEIGHT + lintel * 0.5, -WALL * 0.5), Vector3(ENTRY_WIDTH, lintel, WALL), F.CONCRETE, Basis.IDENTITY, true)
	geo.box(Vector3(0, high * 0.5, -size.y + WALL * 0.5), Vector3(size.x, high, WALL), F.CONCRETE, Basis.IDENTITY, true)
	geo.box(Vector3(0, high - 0.125, -size.y * 0.5), Vector3(size.x, 0.25, size.y), F.PANEL, Basis.IDENTITY, true)
	geo.box(Vector3(0, 3.195, 0.087), Vector3(3.28, 0.084, 0.12), F.METAL)
	var plate_y := high - 0.17 if high < 3.7 else 3.73
	var plate_w := maxf(2.65, caption.length() * 0.133)
	geo.box(Vector3(0, plate_y, 0.067), Vector3(plate_w, 0.30, 0.126), F.DARK)
	geo.box(Vector3(-plate_w * 0.5 + 0.13, plate_y, 0.140), Vector3(0.070, 0.145, 0.027), signal_id)
	_label(room, caption, Vector3(0.04, plate_y, 0.142), 0.0044)
	var count := maxi(1, floori(size.y / 3.5))
	for index in range(1, count + 1):
		var z := -float(index) * size.y / float(count + 1)
		geo.box(Vector3(0, high - 0.353, z), Vector3(size.x - 0.52, 0.31, 0.31), F.PANEL)


static func _quarters(geo: G, room: Node3D, size: Vector2, high: float, signal_id: int) -> void:
	var wall_x := -size.x * 0.5 + 0.39
	for z: float in [-2.13, -5.62]:
		var at := Vector3(wall_x + 0.83, 0, z)
		geo.collider(at + Vector3(0, 1.21, 0), Vector3(1.69, 2.43, 2.72))
		geo.box(at + Vector3(-0.80, 1.21, 0), Vector3(0.13, 2.42, 2.72), F.DARK)
		for end: float in [-1.0, 1.0]:
			geo.box(at + Vector3(0, 1.21, end * 1.28), Vector3(1.65, 2.42, 0.14), F.DARK)
		geo.box(at + Vector3(0, 2.37, 0), Vector3(1.69, 0.13, 2.72), F.PANEL)
		for deck_y: float in [0.62, 1.72]:
			geo.box(at + Vector3(0, deck_y - 0.14, 0), Vector3(1.64, 0.19, 2.69), ENAMEL)
			geo.box(at + Vector3(0.06, deck_y + 0.008, 0.01), Vector3(1.32, 0.14, 2.33), FABRIC)
			geo.box(at + Vector3(0.08, deck_y + 0.10, 0.85), Vector3(0.76, 0.13, 0.34), F.PANEL)
			geo.box(at + Vector3(0.84, deck_y, 0.09), Vector3(0.056, 0.20, 2.25), F.METAL)
			geo.box(at + Vector3(0.91, deck_y + 0.04, 0.85), Vector3(0.026, 0.061, 0.18), signal_id)
		geo.box(at + Vector3(0.89, 1.17, -1.03), Vector3(0.089, 2.32, 0.09), F.METAL)
		for rung in 5:
			geo.box(at + Vector3(0.89, 0.29 + float(rung) * 0.36, -0.93), Vector3(0.14, 0.06, 0.29), F.RUST)
	_desk(geo, Vector3(3.23, 0, -4.57), Vector2(1.64, 1.08), ENAMEL)
	geo.box(Vector3(3.45, 0.966, -4.32), Vector3(0.29, 0.049, 0.36), PAPER)
	geo.box(Vector3(3.38, 1.02, -4.49), Vector3(0.16, 0.05, 0.11), KRAFT)
	_furniture(geo, Vector3(3.70, 0, -6.88), Vector3(1.67, 2.3, 1.08), ENAMEL)
	for i in 3:
		geo.box(Vector3(3.14 + 0.54 * float(i), 1.22, -6.32), Vector3(0.42, 1.85, 0.13), F.PANEL)
		geo.box(Vector3(3.14 + 0.54 * float(i), 1.44, -6.22), Vector3(0.11, 0.12, 0.06), F.METAL)
	var mount := Vector3(4.59, 0, -2.02)
	var face := Basis(Vector3.UP, -PI * 0.5)
	var surfaces := [F.PANEL, F.METAL, F.DARK, signal_id]
	for piece: Array in B.wall(B.Kind.LIVING):
		geo.box(mount + face * (piece[0] as Vector3), piece[1], surfaces[piece[2]], face)
	geo.box(Vector3(-2.94, high - 0.53, -4.13), Vector3(0.24, 0.105, 5.3), F.METAL)
	geo.box(Vector3(-2.94, high - 0.594, -4.13), Vector3(0.10, 0.034, 4.7), signal_id)
	geo.box(Vector3(-1.79, 0.021, -5.26), Vector3(1.33, 0.031, 3.6), FABRIC)
	geo.box(Vector3(3.33, 1.53, -4.67), Vector3(0.45, 0.17, 0.23), ENAMEL)
	geo.tube(Vector3(3.65, 0.98, -4.89), Vector3(3.51, 1.53, -4.67), 0.032, F.METAL)
	geo.box(Vector3(3.33, 1.439, -4.67), Vector3(0.38, 0.03, 0.15), signal_id)
	_light(room, Vector3(3.33, 1.42, -4.67), Color("#ffd29a"), 1.16, 3.2, 65.0)
	geo.box(Vector3(0, 1.53, -size.y + 0.349), Vector3(2.16, 1.19, 0.051), ENAMEL)
	geo.box(Vector3(0, 1.43, -size.y + 0.378), Vector3(1.91, 0.84, 0.045), F.DARK)
	for rib in 9:
		geo.box(Vector3(0, 1.10 + 0.083 * float(rib), -size.y + 0.407), Vector3(1.83, 0.034, 0.026), F.METAL)
	_label(room, "884", Vector3(0, 2.67, -size.y + 0.35), 0.009)


static func _sorting(geo: G, room: Node3D, size: Vector2, high: float, signal_id: int, rng: RandomNumberGenerator) -> void:
	# Две линии оставляют продольный проход и поперечный предбанник у двери.
	for side: float in [-1.0, 1.0]:
		var at_x := 3.89 * side
		var start := -2.92 if side > 0.0 else -3.90
		var belt := size.y - 5.75
		geo.collider(Vector3(at_x, 0.55, start - belt * 0.5), Vector3(2.04, 1.10, belt))
		geo.box(Vector3(at_x, 0.94, start - belt * 0.5), Vector3(1.93, 0.20, belt), F.METAL)
		for support in 6:
			var z := start - 0.38 - float(support) * (belt - 0.76) / 5.0
			for edge: float in [-1.0, 1.0]:
				geo.box(Vector3(at_x + edge * 0.76, 0.47, z), Vector3(0.12, 0.91, 0.13), F.RUST)
				geo.box(Vector3(at_x + edge * 0.76, 0.053, z), Vector3(0.25, 0.10, 0.24), F.METAL)
			geo.box(Vector3(at_x, 0.52, z), Vector3(1.62, 0.12, 0.14), F.METAL)
		geo.box(Vector3(at_x + side * 0.87, 0.46, start - belt * 0.50), Vector3(0.20, 0.25, belt - 0.65), ENAMEL)
		for edge in [-1.0, 1.0]:
			geo.box(Vector3(at_x + 1.02 * float(edge), 1.16, start - belt * 0.5),
				Vector3(0.10, 0.27, belt + 0.12), F.PANEL)
		for roller in floori(belt / 0.28):
			var z := start - 0.18 - float(roller) * 0.28
			geo.tube(Vector3(at_x - 0.917, 1.044, z), Vector3(at_x + 0.917, 1.044, z), 0.046, F.DARK)
			if roller % 9 == 2:
				var sz := Vector3(rng.randf_range(0.37, 0.64), rng.randf_range(0.29, 0.50), rng.randf_range(0.42, 0.67))
				_parcel(geo, Vector3(at_x + rng.randf_range(-0.36, 0.36), 1.10, z), sz, rng.randf_range(-0.16, 0.16))
		var cradle := Vector3(at_x, 0, start - belt + 0.62)
		_furniture(geo, cradle + Vector3(side * 1.75, 0, 0), Vector3(0.75, 2.32, 1.52), ENAMEL)
		geo.box(cradle + Vector3(side * 1.33, 1.93, 0.31), Vector3(0.10, 0.16, 0.47), signal_id)
		var hanger := cradle + Vector3(side * 3.05, 4.83, 0)
		geo.beam(cradle + Vector3(side * 0.85, 2.33, 0), hanger, 0.45, 0.80, F.RUST)
		geo.box(hanger + Vector3.UP * (high - 4.83) * 0.5, Vector3(0.52, high - 4.83, 0.6), F.METAL)
		geo.box(Vector3(at_x + 2.90 * side, 0.13, start - 0.23), Vector3(1.45, 0.25, 1.54), F.METAL, Basis.IDENTITY, true)
		geo.collider(Vector3(at_x + 2.90 * side, 0.73, start - 0.23), Vector3(0.87, 0.94, 0.94))
		for carton in 3:
			_parcel(geo, Vector3(at_x + 2.90 * side, 0.26 + carton * 0.32, start - 0.23),
				Vector3(0.79, 0.31, 0.83), sin(carton * 1.9) * 0.11)
		for index in 3:
			var z := -4.15 - float(index) * 3.29
			geo.box(Vector3(side * 1.89, 0.026, z), Vector3(0.065, 0.020, 2.75), F.PAINT)
	geo.box(Vector3(0, high - 0.78, -10.62), Vector3(size.x - 0.62, 0.41, 0.33), F.METAL)
	for x in [-4.02, 4.02]:
		geo.box(Vector3(x, high - 1.83, -10.62), Vector3(0.12, 1.91, 0.13), F.METAL)
		geo.box(Vector3(x, high - 2.82, -10.62), Vector3(0.54, 0.25, 0.43), F.RUST)
	_label(room, "ПЕРЕГРУЗКА  ·  ЛИНИИ 01 / 02", Vector3(0, 4.18, -size.y + 0.35), 0.006)


static func _bureau(geo: G, room: Node3D, size: Vector2, high: float, signal_id: int, rng: RandomNumberGenerator) -> void:
	for side: float in [-1.0, 1.0]:
		var x := side * (size.x * 0.5 - 1.29)
		for step in 3:
			var z := -2.86 - float(step) * 3.54
			_rack(geo, Vector3(x, 0, z), side, rng)
	var desk := Vector3(-2.82, 0, -5.99)
	_desk(geo, desk, Vector2(2.45, 1.28), F.PANEL)
	for index in 11:
		var pos := desk + Vector3(rng.randf_range(-1.08, 1.08), 0.951, rng.randf_range(-0.52, 0.51))
		_letters(geo, pos, rng)
	geo.tube(desk + Vector3(0.72, 0.98, -0.40), desk + Vector3(0.68, 1.52, -0.40), 0.027, F.METAL)
	geo.box(desk + Vector3(0.57, 1.55, -0.38), Vector3(0.39, 0.16, 0.24), ENAMEL)
	geo.box(desk + Vector3(0.57, 1.459, -0.38), Vector3(0.25, 0.026, 0.14), signal_id)
	_light(room, desk + Vector3(0.56, 1.45, -0.38), Color("#ffc990"), 1.09, 3.05, 55.0)
	_desk(geo, Vector3(3.23, 0, -8.51), Vector2(2.19, 1.03), F.PANEL)
	for i in 6:
		_letters(geo, Vector3(2.27 + 0.36 * float(i), 0.95, -8.42), rng)
	for side: float in [-1.0, 1.0]:
		var x := side * 4.83
		geo.box(Vector3(x, 1.56, -size.y + 0.416), Vector3(3.43, 3.1, 0.26), ENAMEL, Basis.IDENTITY, true)
		for row in 4:
			for column in 5:
				var at := Vector3(x + (float(column) - 2.0) * 0.64, 0.53 + float(row) * 0.67, -size.y + 0.56)
				geo.box(at, Vector3(0.56, 0.56, 0.055), F.DARK)
				geo.box(at + Vector3(0, 0.15, 0.054), Vector3(0.21, 0.044, 0.042), PAPER)
				geo.box(at + Vector3(0, -0.08, 0.058), Vector3(0.23, 0.029, 0.052), F.METAL)
	geo.box(Vector3(0, high - 1.62, -size.y + 0.436), Vector3(3.18, 1.58, 0.28), F.METAL)
	for column in 7:
		var x := (float(column) - 3.0) * 0.40
		geo.box(Vector3(x, high - 1.62, -size.y + 0.591), Vector3(0.294, 1.32, 0.031), F.WARM_GLASS)
	_label(room, "ПИСЬМА БЕЗ АДРЕСА", Vector3(0, 2.54, -size.y + 0.347), 0.006)


static func _machine(geo: G, room: Node3D, size: Vector2, high: float, signal_id: int) -> void:
	for side: float in [-1.0, 1.0]:
		var x := side * 4.85
		for index in 2:
			var z := -4.35 - float(index) * 5.43
			_furniture(geo, Vector3(x, 0, z), Vector3(3.11, 0.39, 4.15), F.DARK)
			geo.collider(Vector3(x, 1.62, z), Vector3(2.40, 2.67, 3.69))
			geo.tube(Vector3(x, 1.92, z + 1.59), Vector3(x, 1.92, z - 1.68), 1.10, F.METAL)
			for y in [1.06, 1.33, 1.60, 1.87, 2.14, 2.41, 2.68]:
				geo.box(Vector3(x, y, z + 1.69), Vector3(1.42, 0.073, 0.12), F.RUST)
			geo.tube(Vector3(x, 1.92, z + 1.13), Vector3(x, 1.92, z + 1.49), 1.26, F.DARK)
			geo.tube(Vector3(x + side * 0.30, 2.84, z - 0.93),
				Vector3(x + side * 0.30, high - 0.82, z - 0.93), 0.23, F.RUST)
			var control := Vector3(x - side * 2.05, 0, z - 0.77)
			_furniture(geo, control, Vector3(0.95, 1.39, 1.53), ENAMEL)
			geo.box(control + Vector3(-side * 0.49, 0.89, 0.0), Vector3(0.057, 0.72, 1.35), F.METAL)
			geo.box(control + Vector3(-side * 0.531, 1.17, 0.0), Vector3(0.027, 0.118, 0.68), signal_id)
			for button in 5:
				var p := control + Vector3(-side * 0.543, 0.79, 0.196 * (float(button) - 2.0))
				geo.tube(p, p - Vector3.RIGHT * side * 0.075, 0.049, signal_id if button == 1 else F.RUST)
			for wheel in [-0.46, 0.44]:
				var hub := Vector3(x + float(wheel), 2.11, z + 1.73)
				geo.tube(hub, hub + Vector3.BACK * 0.17, 0.21, F.METAL)
				geo.tube(hub + Vector3.BACK * 0.17, hub + Vector3.BACK * 0.19, 0.146, F.GLASS)
				geo.beam(hub + Vector3.BACK * 0.20, hub + Vector3(0.035, 0.092, 0.20), 0.028, 0.012, F.PAINT)
			for stripe in 9:
				var edging := Vector3(x - side * 1.74, 0.018, z + 0.35 * (float(stripe) - 4.0))
				geo.box(edging, Vector3(0.25, 0.024, 0.105), F.PAINT, Basis(Vector3.UP, side * PI * 0.25))
		geo.tube(Vector3(x + side * 0.30, high - 0.82, -1.13),
			Vector3(x + side * 0.30, high - 0.82, -size.y + 0.51), 0.26, F.RUST)
	for y in [3.74, 4.26]:
		geo.tube(Vector3(-size.x * 0.5 + 0.33, y, -size.y + 0.72),
			Vector3(size.x * 0.5 - 0.33, y, -size.y + 0.72), 0.19, F.METAL)
	_label(room, "ПНЕВМОПРИВОД  ·  ПОСТ 03", Vector3(0, 2.63, -size.y + 0.35), 0.0059)


static func _rack(geo: G, at: Vector3, side: float, rng: RandomNumberGenerator) -> void:
	_furniture(geo, at + Vector3(side * 0.41, 0, 0), Vector3(0.18, 3.10, 3.22), F.DARK)
	geo.collider(at + Vector3(0, 1.57, 0), Vector3(0.91, 3.10, 3.19))
	for post_z: float in [-1.58, 0.0, 1.58]:
		geo.box(at + Vector3(-0.39 * side, 1.48, post_z), Vector3(0.078, 2.84, 0.076), F.PANEL)
	for row in 7:
		var y := 0.19 + float(row) * 0.43
		geo.box(at + Vector3(0, y, 0), Vector3(0.93, 0.068, 3.24), F.METAL)
		if row == 6:
			continue
		for col in 6:
			var z := (float(col) - 2.5) * 0.51
			if row == 0 or row == 5 or rng.randf() > 0.19:
				_letters(geo, at + Vector3(-0.12 * side, y + 0.052, z), rng)


static func _letters(geo: G, at: Vector3, rng: RandomNumberGenerator) -> void:
	var pile := rng.randi_range(3, 8)
	for index in pile:
		var position := at + Vector3(float(index % 3) * 0.016, float(index) * 0.014, -float(index % 2) * 0.02)
		geo.box(position, Vector3(0.27, 0.012, 0.34), PAPER if index % 3 else KRAFT, Basis(Vector3.UP, rng.randf_range(-0.29, 0.29)))


static func _parcel(geo: G, at: Vector3, size: Vector3, yaw: float) -> void:
	var basis := Basis(Vector3.UP, yaw)
	geo.box(at + Vector3.UP * size.y * 0.5, size, KRAFT, basis)
	geo.box(at + Vector3.UP * (size.y + 0.006), Vector3(0.078, 0.012, size.z - 0.01), F.PAINT, basis)
	geo.box(at + basis * Vector3(0.16, size.y + 0.009, 0.04), Vector3(0.121, 0.012, 0.159), PAPER, basis)


static func _desk(geo: G, at: Vector3, size: Vector2, material: int) -> void:
	geo.box(at + Vector3.UP * 0.878, Vector3(size.x, 0.12, size.y), material, Basis.IDENTITY, true)
	for x in [-0.42, 0.42]:
		_furniture(geo, at + Vector3(float(x) * size.x, 0, 0), Vector3(0.25, 0.82, size.y * 0.85), F.DARK)


static func _furniture(geo: G, at: Vector3, shape: Vector3, material: int) -> void:
	geo.box(at + Vector3.UP * shape.y * 0.5, shape, material, Basis.IDENTITY, true)


static func _ceiling_lights(geo: G, room: Node3D, size: Vector2, high: float, material: int, tint: Color) -> void:
	var count := maxi(2, roundi(size.y / 3.6))
	for index in count:
		var z := -(float(index) + 0.65) * size.y / float(count)
		var at := Vector3(0, high - 0.44, z)
		geo.box(at, Vector3(0.28, 0.14, 1.60), F.METAL)
		for x in [-0.069, 0.069]:
			geo.box(at + Vector3(x, -0.082, 0), Vector3(0.076, 0.036, 1.46), material)
		_light(room, at + Vector3.DOWN * 0.19, tint, 1.95, high + 4.0, 63.0)


static func _light(room: Node3D, at: Vector3, tint: Color, energy: float, reach: float, angle: float) -> void:
	var fixture := SpotLight3D.new()
	fixture.position = at
	fixture.rotation_degrees.x = -90.0
	fixture.light_color = tint
	fixture.light_energy = energy
	fixture.spot_range = reach
	fixture.spot_angle = angle
	room.add_child(fixture)


static func _marker(room: Node3D, id: String, at: Vector3) -> void:
	var marker := Marker3D.new()
	marker.name = id
	marker.position = at
	room.add_child(marker)


static func _label(room: Node3D, text: String, at: Vector3, scale: float) -> void:
	var title := Label3D.new()
	title.text = text
	title.position = at
	title.font_size = 42
	title.pixel_size = scale
	title.modulate = Color("#d9d2a4")
	title.outline_size = 2
	title.outline_modulate = Color("#3b3731")
	title.double_sided = false
	room.add_child(title)
