extends RefCounted
## Геометрия самостроя: неровные бетонные коробки (разные плиты, сколы, заплаты из листа, ржавые потёки
## через тон), козырьки из гофры, подпорки, кабели, мусор у порогов. Двери — помятые створки
## в стальной раме (DoorField подменяет на ResidentialDoor рядом с курьером). Мировые координаты.

const Parts := preload("res://world/city/CityParts.gd")
const R := preload("res://world/city/CityResidential.gd")

const STEEL := Color("#3a3c3e")
const RUST := Color("#5e4535")
const SHEET := Color("#4f4a43")
const GLASS := Color("#1a1e21")
const WARM := Color("#b98a5a")
const JUNK := [Color("#35322e"), Color("#43382e"), Color("#2e3134"), Color("#4a4036"), Color("#2a2826")]


static func build(parts: Parts, solids: Array, nest: Dictionary) -> void:
	var tint: Color = (nest.tint as Color).darkened(0.12)
	var n: Vector3 = nest.n
	for i in (nest.huts as Array).size():
		var h: Dictionary = nest.huts[i]
		_hut(parts, solids, nest, h, tint, i)
	if nest.awning:
		_awning(parts, nest, tint)
	_clutter(parts, solids, nest)
	_cables(parts, nest)


## Одна хижина: плиты стен разной толщины, проёмы двери и окна, крыша с перепадом, заплаты, потёки.
static func _hut(parts: Parts, solids: Array, nest: Dictionary, h: Dictionary, tint: Color, idx: int) -> void:
	var n: Vector3 = nest.n
	var a := Vector3(0, 0, 1) if nest.along_z else Vector3(1, 0, 0)
	var rot := Basis(Vector3.UP, float(h.yaw))
	a = rot * a
	var nn := rot * n
	var c: Vector3 = h.c
	var w := float(h.w)
	var d := float(h.d)
	var hh := float(h.h)
	var rv := float(h.rot)
	var mats := [[tint.lerp(Color("#6a645c"), 0.4), Parts.CONCRETE], [Color("#5c4a3c"), Parts.METAL], [Color("#56605a").lerp(Color("#6b5a48"), rv), Parts.PANEL], [Color("#6e6257"), Parts.CONCRETE]]
	var mat: Array = mats[int(h.seed) % mats.size()]
	var tone: Color = (mat[0] as Color).darkened(0.05 + 0.15 * rv)
	var wall_kind: float = mat[1]
	var bas := Basis(a, Vector3.UP, nn)  # x — вдоль фасада, z — наружу
	var t := 0.35 + rv * 0.25
	# Цоколь (если хижина поднята) и копоть/сырость по низу фасада.
	var pl := float(h.get("plinth", 0.0))
	if pl > 0.05:
		_b(parts, solids, c, bas, Vector3(0, -pl * 0.5, 0), Vector3(w + 0.3, pl, d + 0.3), tone.darkened(0.3), Parts.CONCRETE, true)
	_b(parts, solids, c, bas, Vector3(0, 0.3, d * 0.5 + 0.01), Vector3(w, 0.6, 0.02), tone.darkened(0.28), Parts.CONCRETE, false)
	# Пол-плита (выше галереи на 0.1, с выносом за стены — грубый бетон).
	_b(parts, solids, c, bas, Vector3(0, 0.05, 0), Vector3(w + 0.2, 0.18, d + 0.2), tone.darkened(0.25), Parts.CONCRETE, true)
	# Задняя стена (к башне) и боковые.
	_b(parts, solids, c, bas, Vector3(0, hh * 0.5, -d * 0.5 + t * 0.5), Vector3(w, hh, t), tone, wall_kind, true)
	for sg in [-1.0, 1.0]:
		var ext: float = 0.15 * rv * float(sg)
		_b(parts, solids, c, bas, Vector3(sg * (w * 0.5 - t * 0.5), hh * 0.5 + ext * 0.5, 0), Vector3(t, hh + ext, d), tone.darkened(0.06 * (sg + 1.0)), wall_kind, true)
	# Фасад: простенки вокруг двери (1.0 x 2.05) и окна.
	var du := float(h.door_u) * (w * 0.5 - 0.9)
	var holes: Array = [[du - 0.52, du + 0.52, 0.0, 2.05]]
	if h.win:
		var wu := du + (1.6 if du < 0.0 else -1.6)
		var ww := minf(1.3, w * 0.5 - absf(wu) - 0.3) * 2.0 * 0.5
		if ww > 0.45:
			holes.append([wu - ww, wu + ww, 1.0, 2.1])
	holes.sort_custom(func(p, q): return p[0] < q[0])
	var cur := -w * 0.5
	var fz := d * 0.5 - t * 0.5
	for hl in holes:
		_b(parts, solids, c, bas, Vector3((cur + hl[0]) * 0.5, hh * 0.5, fz), Vector3(hl[0] - cur, hh, t), tone, wall_kind, true)
		_b(parts, solids, c, bas, Vector3((hl[0] + hl[1]) * 0.5, (hl[3] + hh) * 0.5, fz), Vector3(hl[1] - hl[0], hh - hl[3], t), tone, wall_kind, true)
		if hl[2] > 0.0:
			_b(parts, solids, c, bas, Vector3((hl[0] + hl[1]) * 0.5, hl[2] * 0.5, fz), Vector3(hl[1] - hl[0], hl[2], t), tone, wall_kind, true)
			_window(parts, solids, c, bas, (hl[0] + hl[1]) * 0.5, (hl[2] + hl[3]) * 0.5, hl[1] - hl[0], hl[3] - hl[2], fz, bool(h.lit), rv)
		cur = hl[1]
	_b(parts, solids, c, bas, Vector3((cur + w * 0.5) * 0.5, hh * 0.5, fz), Vector3(w * 0.5 - cur, hh, t), tone, wall_kind, true)
	if wall_kind == Parts.METAL:
		var xx := -w * 0.5 + 0.2
		while xx < w * 0.5 - 0.1:
			if absf(xx - du) > 0.6:
				_b(parts, null, c, bas, Vector3(xx, hh * 0.5, fz + t * 0.5 + 0.02), Vector3(0.05, hh, 0.04), tone.darkened(0.25), Parts.METAL, false)
			xx += 0.45
	# Дверь: стальная рама + помятая створка (чуть перекошена), козырёк-уголок, тусклая лампа (не у всех).
	_door(parts, nest, c, bas, du, fz + t * 0.5, rv, idx, h)
	# Крыша: плита с перекосом, бортик, иногда заплата из листа и бочка/бак.
	var tilt := Basis(Vector3(1, 0, 0), (rv - 0.5) * 0.06)
	_b(parts, solids, c, bas * tilt, Vector3(0, hh + 0.12, 0.1), Vector3(w + 0.35, 0.24, d + 0.5), tone.darkened(0.18), Parts.CONCRETE, true)
	if rv > 0.55:
		_b(parts, solids, c, bas, Vector3(w * (rv - 0.7) * 0.6, hh + 0.3, -0.2), Vector3(w * (0.3 + 0.3 * rv), 0.05, d * (0.35 + 0.3 * rv)), SHEET.lerp(RUST, rv - 0.55).darkened(0.3), Parts.METAL, false, Basis(Vector3(0, 0, 1), (rv - 0.75) * 0.5))
	if rv > 0.7 and int(h.level) == 0:
		parts.tube(c + bas * Vector3(w * 0.3, hh + 0.25, -d * 0.25), c + bas * Vector3(w * 0.3, hh + 1.35, -d * 0.25), 0.45, RUST.darkened(0.35), Parts.METAL)
	# Потёки и пятна сырости: тёмные вертикальные полосы на фасаде.
	for k in 2 + int(rv * 3.0):
		var x := -w * 0.45 + w * 0.9 * fposmod(rv * 3.7 + float(k) * 0.37, 1.0)
		var len := hh * (0.3 + 0.5 * fposmod(rv * 5.1 + float(k) * 0.61, 1.0))
		_b(parts, solids, c, bas, Vector3(x, hh - len * 0.5, d * 0.5 + 0.01), Vector3(0.12 + 0.25 * fposmod(rv * 2.3 + float(k) * 0.29, 1.0), len, 0.02), tone.darkened(0.18 + 0.1 * float(k % 2)).lerp(RUST, 0.25 * float(k % 3 == 0)), Parts.CONCRETE, false)
	# Заплата из листа на боковой стене (у половины).
	if rv < 0.5:
		var sg := -1.0 if rv < 0.25 else 1.0
		_b(parts, solids, c, bas, Vector3(sg * (w * 0.5 + 0.02), hh * 0.45, -d * 0.1), Vector3(0.04, hh * 0.55, d * 0.6), SHEET, Parts.METAL, false)
	# Крепление к башне: верхние ярусы держатся на подкосах и тяжах в стену, с трубами-стояками.
	if int(h.level) >= 1:
		var back := c + bas * Vector3(0, 0.0, -d * 0.5)
		for sg in [-0.35, 0.35]:
			var a0 := c + bas * Vector3(sg * w, -0.1, d * 0.3)
			var a1 := back + bas * Vector3(sg * w, -1.6, -0.25)
			parts.beam(a0, a1, 0.22, 0.22, STEEL, Parts.METAL)
		if int(h.level) >= 2:
			parts.tube(c + bas * Vector3(w * 0.5 + 0.3, -float(h.level) * 3.0, -d * 0.5 + 0.3), c + bas * Vector3(w * 0.5 + 0.3, hh, -d * 0.5 + 0.3), 0.14, RUST.darkened(0.2), Parts.METAL)
	# Подпорки под надстройкой, нависающей над галереей.
	if h.stilt:
		for sg in [-1.0, 1.0]:
			var top := c + bas * Vector3(sg * (w * 0.5 - 0.3), 0.0, d * 0.5 - 0.3)
			var ground_y := float(nest.y)
			var pillar := Vector3(top.x, (ground_y + top.y) * 0.5, top.z) + nn * 0.1
			parts.box(pillar, Vector3(0.7, top.y - ground_y, 0.7), tone.darkened(0.2), Parts.CONCRETE, 0.0, 0.0, rv)
			solids.append([Vector3(0.7, top.y - ground_y, 0.7), Transform3D(Basis.IDENTITY, pillar)])
	# Мусор у порога нижних хижин: ящики, мешки, баллон.
	if int(h.level) == 0:
		for k in 2 + int(rv * 4.0):
			var p := Vector3(du + (1.0 if k % 2 == 0 else -1.0) * (0.9 + 0.4 * float(k)), 0.0, d * 0.5 + 0.45)
			var s := 0.35 + 0.3 * fposmod(rv * 9.1 + float(k), 1.0)
			_b(parts, solids, c, bas, p + Vector3(0, s * 0.5 + 0.14, 0), Vector3(s * 1.2, s, s), JUNK[(k + idx) % JUNK.size()], Parts.PANEL, false)


static func _window(parts: Parts, solids: Array, c: Vector3, bas: Basis, x: float, y: float, w: float, h: float, z: float, lit: bool, rv: float) -> void:
	_b(parts, solids, c, bas, Vector3(x, y, z - 0.05), Vector3(w, h, 0.04), WARM.darkened(0.55) if lit else GLASS, Parts.LAMP if lit else Parts.DARK, true)
	# Решётка или доски (часть окон заколочена).
	if rv > 0.6:
		for k in 3:
			_b(parts, solids, c, bas, Vector3(x, y - h * 0.3 + float(k) * h * 0.3, z + 0.14), Vector3(w + 0.1, 0.12, 0.04), Color("#4a3e33"), Parts.PANEL, false, Basis(Vector3(0, 0, 1), (float(k) - 1.0) * 0.08))
	else:
		for k in 4:
			_b(parts, solids, c, bas, Vector3(x - w * 0.5 + w * (float(k) + 0.5) / 4.0, y, z + 0.1), Vector3(0.035, h, 0.035), STEEL, Parts.METAL, false)
	_b(parts, solids, c, bas, Vector3(x, y - h * 0.5 - 0.06, z + 0.15), Vector3(w + 0.2, 0.1, 0.3), Color("#5a5650"), Parts.CONCRETE, false)


static func _door(parts: Parts, nest: Dictionary, c: Vector3, bas: Basis, du: float, z: float, rv: float, idx: int, h: Dictionary) -> void:
	for sg in [-1.0, 1.0]:
		_b(parts, null, c, bas, Vector3(du + sg * 0.55, 1.06, z), Vector3(0.1, 2.12, 0.12), STEEL, Parts.METAL, false)
	_b(parts, null, c, bas, Vector3(du, 2.12, z), Vector3(1.2, 0.1, 0.12), STEEL, Parts.METAL, false)
	# Козырёк — уголок, у части накренён.
	var hood := int(h.kind)
	if hood == 0:
		_b(parts, null, c, bas, Vector3(du + (rv - 0.5) * 0.6, 2.5, z + 0.35 + rv * 0.3), Vector3(1.2 + rv * 1.4, 0.18, 0.6 + rv * 0.6), Color("#4e4a45"), Parts.CONCRETE, false, Basis(Vector3(0, 0, 1), (rv - 0.5) * 0.12))
	elif hood == 1:
		_b(parts, null, c, bas, Vector3(du, 2.45, z + 0.35), Vector3(1.5, 0.05, 0.7), RUST.darkened(0.3), Parts.METAL, false, Basis(Vector3(1, 0, 0), -0.12 - rv * 0.15))
	if rv < 0.35:
		_b(parts, null, c, bas, Vector3(du + 0.35, 2.3, z + 0.15), Vector3(0.18, 0.1, 0.12), WARM.darkened(0.3), Parts.LAMP, false)
	var col: Color = R.DOOR_COLORS[(idx + int(h.seed)) % R.DOOR_COLORS.size()]
	col = col.darkened(0.4 + rv * 0.2).lerp(RUST.darkened(0.3), 0.35 + rv * 0.35)
	var dxf := Transform3D(bas, c + bas * Vector3(du, 0.0, z - 0.05))
	var skew := Basis(Vector3(0, 0, 1), (rv - 0.5) * 0.03)
	parts.leaves.append([Transform3D(dxf.basis * skew * Basis.from_scale(Vector3(1.0, 2.04, 0.1)), dxf * Vector3(0, 1.02, -0.02)), col, Color(Parts.PANEL, 0, 0, rv)])
	# Вмятины/заплаты на створке: тёмные пятна-накладки.
	_b(parts, null, c, bas, Vector3(du + (rv - 0.5) * 0.4, 0.6 + rv * 0.9, z + 0.02), Vector3(0.35, 0.3, 0.015), col.darkened(0.35), Parts.PANEL, false)
	if float(h.d) < 4.9 or float(h.w) < 3.3:
		return
	parts.door_specs.append([dxf, {"left": -float(h.w) * 0.5 + 0.35 - du, "right": float(h.w) * 0.5 - 0.35 - du,
		"back": -(float(h.d) - 0.6), "front": -0.25, "height": float(h.h) - 0.1, "seed": int(h.seed)},
		R.DOOR_COLORS[(idx + int(h.seed)) % R.DOOR_COLORS.size()].darkened(0.2), "%d-%02d" % [int(nest.t) + 50, idx + 1], parts.leaves.size() - 1])


## Общий навес из гофры над гнездом, на стойках от галереи.
static func _awning(parts: Parts, nest: Dictionary, tint: Color) -> void:
	var b: AABB = nest.bounds
	var n: Vector3 = nest.n
	var top := b.end.y + 0.4
	var y0 := float(nest.y)
	if top - y0 > 7.5:
		return
	var depth := 2.2
	var center := b.get_center()
	var face := center + n * (b.size.x if n.x != 0 else b.size.z) * 0.5
	var along := Vector3(0, 0, 1) if nest.along_z else Vector3(1, 0, 0)
	var length := (b.size.z if nest.along_z else b.size.x) * 0.8
	var p := Vector3(face.x, top, face.z) + n * depth * 0.5
	var tilt := Basis(along, 0.12 * (n.x + n.z))
	parts.box(p, (Vector3(depth, 0.05, length) if nest.along_z else Vector3(length, 0.05, depth)), SHEET.darkened(0.1), Parts.METAL)
	for sg in [-0.45, 0.45]:
		var foot: Vector3 = Vector3(face.x, y0, face.z) + n * (depth - 0.2) + along * length * float(sg)
		parts.beam(foot, foot + Vector3.UP * (top - y0 - 0.1), 0.12, 0.12, STEEL, Parts.METAL)


## Провисающие кабели от гнезда к стене башни (без коллизии).
static func _cables(parts: Parts, nest: Dictionary) -> void:
	var b: AABB = nest.bounds
	var n: Vector3 = nest.n
	parts.collide = false
	var hs: Array = nest.huts
	for i in hs.size() - 1:
		var a: Vector3 = (hs[i].c as Vector3) + Vector3.UP * (float(hs[i].h) + 0.3)
		var c: Vector3 = (hs[i + 1].c as Vector3) + Vector3.UP * (float(hs[i + 1].h) + 0.5)
		var mid := (a + c) * 0.5 + Vector3.DOWN * 0.6 + n * 0.4
		parts.tube(a, mid, 0.03, Color("#1e1f20"))
		parts.tube(mid, c, 0.03, Color("#1e1f20"))
	parts.collide = true


## Бокс в локальной системе хижины (bas, c). solids == null или collide == false — без явной коллизии
## (DetailCollision всё равно даст её толстым деталям).
static func _b(parts: Parts, solids, c: Vector3, bas: Basis, p: Vector3, size: Vector3, col: Color, kind: float, collide: bool, local := Basis.IDENTITY) -> void:
	var xf := Transform3D(bas * local, c + bas * p)
	parts.beam_xf(xf, size, col, kind)
	if collide and solids != null and minf(size.x, minf(size.y, size.z)) >= 0.04:
		solids.append([size, Transform3D(bas * local, c + bas * p)])


## Хлам на галерее у гнезда: мешки, ящики, бочки, прислонённые листы — разбросан, не по линейке.
static func _clutter(parts: Parts, solids: Array, nest: Dictionary) -> void:
	var b: AABB = nest.bounds
	var n: Vector3 = nest.n
	var along := Vector3(0, 0, 1) if nest.along_z else Vector3(1, 0, 0)
	var y := float(nest.y)
	var seed := int((nest.huts[0] as Dictionary).seed)
	var len := b.size.z if nest.along_z else b.size.x
	var dep := b.size.x if nest.along_z else b.size.z
	var c := b.get_center()
	for k in 6 + seed % 6:
		var f := fposmod(float(seed) * 0.000731 + float(k) * 0.371, 1.0)
		var g := fposmod(float(seed) * 0.000517 + float(k) * 0.613, 1.0)
		var p := Vector3(c.x, y, c.z) + along * (f - 0.5) * (len + 3.0) + n * (dep * 0.5 + 0.4 + g * 1.6)
		var kind := (seed + k) % 4
		var col: Color = JUNK[(seed + k) % JUNK.size()]
		var yaw := Basis(Vector3.UP, g * TAU)
		if kind == 0:
			parts.tube(p, p + Vector3.UP * 0.9, 0.3, RUST.darkened(0.3 + 0.3 * g), Parts.METAL)
		elif kind == 1:
			var s := Vector3(0.6 + g, 0.4 + 0.4 * f, 0.5 + 0.5 * g)
			parts.beam_xf(Transform3D(yaw, p + Vector3.UP * s.y * 0.5), s, col, Parts.PANEL)
			solids.append([s, Transform3D(yaw, p + Vector3.UP * s.y * 0.5)])
		elif kind == 2:
			parts.beam_xf(Transform3D(yaw * Basis(Vector3(1, 0, 0), 0.3), p + Vector3.UP * 0.25), Vector3(0.9, 0.45, 0.6), Color("#2c2a27"), Parts.DARK)
		else:
			var lean := p - n * (0.1 + g * 0.4)
			parts.beam_xf(Transform3D(Basis(along, 0.25) , lean + Vector3.UP * 0.9), Vector3(0.05, 1.8, 1.2) if nest.along_z else Vector3(1.2, 1.8, 0.05), SHEET.darkened(0.2 * f), Parts.METAL)
