extends RefCounted
## Гигаструктуры из старого форка (PostalSkyline._landmark): «Улей-Бездна» и «Рассечённый монолит-врата».
## Стоят на местах колоссов (сетка 3x3, вокруг — кольцо пустых участков). Масштаб: план x1,
## сечения x1.45, высота x3 — главная вершина ~4,3 км, в полтора раза выше колоссов.
## Главный стек — объёмы участка (vols): фасадная грамматика CityTower, окна шейдера и коллизия как у башен.
## Вторичные стеки, перемычки, шпили, розетки, стрела — build() в чанке массы, теми же деталями CityParts.

const LandmarkSkin := preload("res://world/city/LandmarkSkin.gd")
const C := preload("res://world/city/CityConfig.gd")
const Parts := preload("res://world/city/CityParts.gd")

## Участки (кратны 3, вне стартового радиуса) — примерно там, где стояли ориентиры старого горизонта.
const SITES := {Vector2i(-6, -9): "hive", Vector2i(9, -6): "gate"}
const XZ := 1.6
const FP := 2.2
const HY := 4.4

const STONE := Color("#5a5d5f")
const SLATE := Color("#474b50")
const DARK := Color("#2e3337")
const PALE := Color("#858279")
const IRON := Color("#46403b")
const COPPER := Color("#7a5b40")
const AMBER := Color("#c89060")
const BEACON := Color("#b85a40")


static func is_site(key: Vector2i) -> bool:
	return SITES.has(key)


static var _feet: Array[Rect2] = []


## Пересекает ли прямоугольник участка основания стеков или «море шпилей» гигаструктур.
static func blocks(rect: Rect2) -> bool:
	if _feet.is_empty():
		for key in SITES:
			for i in _stacks(SITES[key]).size():
				_feet.append((_stack_of(key, i)[0].rect as Rect2).grow(260.0))
			if SITES[key] == "hive":
				_feet.append(Rect2(Vector2(key) * C.LOT - Vector2(640, 640), Vector2(1280, 1280)))
	for f in _feet:
		if f.intersects(rect):
			return true
	return false


## [смещение центра, сечение, высота над 0, ярусов, тон]; первый — главный (vols участка).
static func _stacks(kind: String) -> Array:
	if kind == "gate":
		return [[Vector2(-235, 5), Vector2(250, 315), 1390.0, 4, SLATE], [Vector2(205, -32), Vector2(215, 287), 1120.0, 3, STONE],
			[Vector2(-402, -58), Vector2(92, 204), 780.0, 3, DARK], [Vector2(357, -76), Vector2(115, 210), 640.0, 2, SLATE]]
	return [[Vector2(-144, -30), Vector2(268, 302), 1420.0, 4, STONE], [Vector2(120, -92), Vector2(198, 271), 1140.0, 3, SLATE],
		[Vector2(-355, -95), Vector2(156, 216), 810.0, 3, DARK], [Vector2(293, -135), Vector2(150, 195), 695.0, 3, STONE]]


static func _rng(key: Vector2i, salt: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([C.SEED, key.x, key.y, salt])
	return r


## Ступенчатый стек: [{rect: Rect2, lo, hi}], от дна мира до вершины. Как PostalSkyline._stack.
static func _tiers(center: Vector2, fp: Vector2, h: float, tiers: int, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var deck := fp
	var c := center
	var bottom := C.TOWER_BOTTOM
	var total := h - C.TOWER_BOTTOM
	for t in tiers:
		var fraction := 0.59 if t == 0 else 0.41 / float(tiers - 1)
		var rise := fraction * total if t < tiers - 1 else h - bottom
		out.append({"rect": Rect2(c - deck * 0.5, deck), "lo": bottom, "hi": bottom + rise})
		bottom += rise
		if t < tiers - 1:
			var next := deck * rng.randf_range(0.72, 0.86)
			var inset := (deck - next) * 0.5
			c += Vector2(inset.x * rng.randf_range(-0.95, 0.95), inset.y * rng.randf_range(-0.8, 0.8))
			deck = next
	return out


static func _stack_of(key: Vector2i, i: int) -> Array[Dictionary]:
	var s: Array = _stacks(SITES[key])[i]
	var center := Vector2(key) * C.LOT + (s[0] as Vector2) * XZ
	return _tiers(center, (s[1] as Vector2) * FP, float(s[2]) * HY, int(s[3]), _rng(key, 700 + i))


## Участок-гигаструктура для CityPlan.lot(): главный стек как объёмы башни.
static func plan(key: Vector2i) -> Dictionary:
	var vols := _stack_of(key, 0)
	return {"key": key, "center": Vector2(key) * C.LOT, "top": float(vols[-1].hi), "vols": vols, "colossus": true,
		"giga": SITES[key], "tint": (_stacks(SITES[key])[0][4] as Color), "lift_side": Vector2i(7, 7), "lift_shift": 0.0}


# ---------------------------------------------------------------- ориентир (визуал целиком)

const LANDMARK_FOG := 0.00017


static func components(key: Vector2i) -> Parts:
	var Tower = load("res://world/city/CityTower.gd")
	var parts := Parts.new()
	var l := plan(key)
	var vi := 0
	for v in l.vols:
		vi += 1
		_mass(parts, v, l.tint)
		for s in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			Tower.face(parts, key, vi, v, s, false, l)
	build(parts, key, true)
	return parts


## Узел со всеми гигаструктурами: стеки с фасадной грамматикой башен + надстройки. Без коллизии.
static func build_landmarks(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Gigastructures"
	parent.add_child(root)
	var mat: ShaderMaterial = Parts.material().duplicate()
	mat.set_shader_parameter("fog_density", LANDMARK_FOG)
	mat.set_shader_parameter("horizon_end", 6000.0)
	for key in SITES:
		var parts := components(key)
		var node := Node3D.new()
		node.name = "Giga_%s" % SITES[key]
		root.add_child(node)
		LandmarkSkin.mount(node, parts, mat)
		parts.commit(node, Vector3.ZERO)
		for c in node.get_children():
			if c is GeometryInstance3D:
				(c as GeometryInstance3D).material_override = mat
				(c as GeometryInstance3D).extra_cull_margin = 200.0
	return root


## Коллизия гигаструктуры (только near-чанк): объёмы всех стеков и перемычки — боксы.
static func solids(key: Vector2i, out: Array) -> void:
	for i in _stacks(SITES[key]).size():
		for v in _stack_of(key, i):
			var r: Rect2 = v.rect
			var lo := maxf(float(v.lo), -400.0)
			var hi := float(v.hi)
			out.append([Vector3(r.size.x, hi - lo, r.size.y), Transform3D(Basis.IDENTITY, Vector3(r.get_center().x, (lo + hi) * 0.5, r.get_center().y))])


# ---------------------------------------------------------------- геометрия

static func build(parts: Parts, key: Vector2i, near: bool) -> void:
	var kind: String = SITES[key]
	var c := Vector2(key) * C.LOT
	var stacks := _stacks(kind)
	var tops: Array[Vector3] = []
	for i in stacks.size():
		var tiers := _stack_of(key, i)
		var tone: Color = stacks[i][4]
		if i > 0:
			for v in tiers:
				_mass(parts, v, tone)
		_tier_dress(parts, tiers, tone, near)
		var last: Dictionary = tiers[-1]
		tops.append(Vector3((last.rect as Rect2).get_center().x, float(last.hi), (last.rect as Rect2).get_center().y))
	if kind == "hive":
		_hive(parts, key, c, tops, near)
	else:
		_gate(parts, key, c, tops, near)
	# Мачта над главной вершиной с тусклым маяком.
	var t0: Vector3 = tops[0]
	parts.box(t0 + Vector3.UP * 500.0, Vector3(30, 1000, 30), IRON, Parts.METAL)
	parts.box(t0 + Vector3.UP * 1000.0, Vector3(60, 24, 60), BEACON, Parts.LAMP)


static func _mass(parts: Parts, v: Dictionary, tone: Color) -> void:
	var r: Rect2 = v.rect
	var lo := float(v.lo)
	var hi := float(v.hi)
	parts.box(Vector3(r.get_center().x, (lo + hi) * 0.5, r.get_center().y), Vector3(r.size.x, hi - lo, r.size.y), tone, Parts.CONCRETE, 0.08, 0.1, 0.3)


## Карнизы уступов, контрфорсы и ленточные проёмы на всех стеках (язык старых ориентиров).
static func _tier_dress(parts: Parts, tiers: Array[Dictionary], tone: Color, near: bool) -> void:
	for v in tiers:
		var r: Rect2 = v.rect
		var lo := float(v.lo)
		var hi := float(v.hi)
		var rise := hi - lo
		var cx := r.get_center().x
		var cz := r.get_center().y
		parts.box(Vector3(cx, hi - 2.4, cz), Vector3(r.size.x + 10.0, 6.0, r.size.y + 10.0), DARK, Parts.CONCRETE)
		var vis_lo := maxf(lo, -300.0)
		var vh := hi - vis_lo
		for side in [-1.0, 1.0]:
			# Контрфорсы на длинных гранях (±z) и ленточные тёмные проёмы.
			for fx in [-0.32, 0.30]:
				parts.box(Vector3(cx + fx * r.size.x, vis_lo + vh * 0.48, cz + side * (r.size.y * 0.5 + 6.0)), Vector3(r.size.x * 0.062, vh * 0.9, 12.0), tone.darkened(0.1), Parts.CONCRETE)
			for fy in [0.22, 0.40, 0.64, 0.82]:
				var bh := clampf(rise * 0.02, 2.0, 9.0)
				parts.box(Vector3(cx, vis_lo + vh * fy, cz + side * (r.size.y * 0.5 + 2.5)), Vector3(r.size.x * 0.53, bh, 5.0), DARK, Parts.DARK)
				if fy == 0.40 or fy == 0.82:
					parts.box(Vector3(cx, vis_lo + vh * fy, cz + side * (r.size.y * 0.5 + 5.2)), Vector3(r.size.x * 0.45, maxf(bh, 14.0), 0.6), AMBER.darkened(0.15), Parts.LAMP)
			if near:
				for fz in [-0.3, 0.3]:
					parts.box(Vector3(cx + side * (r.size.x * 0.5 + 5.0), vis_lo + vh * 0.5, cz + fz * r.size.y), Vector3(10.0, vh * 0.88, r.size.y * 0.05), tone.darkened(0.12), Parts.CONCRETE)


# ---------------------------------------------------------------- Улей-Бездна

static func _hive(parts: Parts, key: Vector2i, c: Vector2, tops: Array[Vector3], near: bool) -> void:
	var rng := _rng(key, 801)
	# Вторая корона: тёмный блок с поясом над главной вершиной (два пика разной высоты).
	var t0: Vector3 = tops[0]
	parts.box(t0 + Vector3(-60, 90, 0), Vector3(140, 180, 140), DARK, Parts.CONCRETE, 0.05, 0.1, 0.5)
	parts.box(t0 + Vector3(-70, 10, 0), Vector3(110, 20, 132), IRON, Parts.METAL)
	# Световая шахта: железная щель с тусклыми проёмами на всю высоту.
	var sx := c.x + 3.0 * XZ
	var sz := c.y - 153.0 * XZ
	parts.box(Vector3(sx, 845, sz), Vector3(40, 1540, 30), IRON, Parts.METAL)
	for y in [400.0, 850.0, 1320.0]:
		parts.box(Vector3(sx, y, sz + 16.0), Vector3(10, 340, 3), AMBER, Parts.LAMP)
	# Три эстакады-перемычки между стеками.
	for layer in 3:
		var y := (360.0 + float(layer) * 198.0) * HY
		var w := (490.0 - float(layer) * 52.0) * XZ
		parts.box(Vector3(c.x - 30.0 * XZ, y, c.y + 66.0 * XZ), Vector3(w, 60, 100), DARK, Parts.CONCRETE, 0.04, 0.1, 0.2)
		parts.box(Vector3(c.x - 30.0 * XZ, y + 34.0, c.y + 66.0 * XZ), Vector3(w * 0.87, 10, 94), PALE, Parts.CONCRETE)
		parts.box(Vector3(c.x - 20.0 * XZ, y - 8.0, c.y + 66.0 * XZ + 51.0), Vector3(w * 0.78, 14.0, 3.0), AMBER, Parts.LAMP)
		for i in 6:
			var x := c.x + ((float(i) - 2.5) * w * 0.14 - 30.0 * XZ)
			parts.box(Vector3(x, y - 50.0, c.y + 66.0 * XZ + 30.0), Vector3(w * 0.045, 70, 24), SLATE, Parts.CONCRETE)
	# Медные «розетки» на южной грани главного стека: диски с тёмной сердцевиной и спицами.
	var main := _stack_of(key, 0)
	var v1: Dictionary = main[1]
	var face_z := (v1.rect as Rect2).end.y
	for i in 3:
		var p := Vector3((v1.rect as Rect2).get_center().x + (float(i) - 1.0) * 200.0, float(v1.lo) + 420.0 + float(i % 2) * 330.0, face_z)
		var rad := rng.randf_range(60.0, 90.0)
		parts.tube(p, p + Vector3(0, 0, 4.0), rad, COPPER, Parts.METAL)
		parts.tube(p + Vector3(0, 0, 1.0), p + Vector3(0, 0, 6.0), rad * 0.45, DARK, Parts.DARK)
		if near:
			for k in 8:
				var a := TAU * float(k) / 8.0
				var d := Vector3(cos(a), sin(a), 0.0)
				parts.beam(p + d * rad * 0.45 + Vector3(0, 0, 5.0), p + d * rad * 0.95 + Vector3(0, 0, 5.0), 2.0, 2.0, COPPER.darkened(0.2), Parts.METAL)
	# Стрела-кран: диагональная ферма от второй короны наружу, с висящими тросами.
	var t1: Vector3 = tops[1]
	var a0 := t1 + Vector3(60, -120, 0)
	var a1 := a0 + Vector3(1100, 520, 240)
	parts.beam(a0, a1, 40.0, 30.0, IRON, Parts.METAL)
	parts.beam(a0 + Vector3(0, -90, 0), a1, 14.0, 14.0, IRON.darkened(0.2), Parts.METAL)
	parts.box(a0 - Vector3(40, 0, 10), Vector3(50, 60, 50), DARK, Parts.CONCRETE)
	if near or true:
		parts.collide = false
		for k in 5:
			var f := 0.35 + float(k) * 0.14
			var top := a0.lerp(a1, f)
			parts.tube(top, top + Vector3(0, -rng.randf_range(400.0, 1100.0), 0), 2.0, DARK, Parts.METAL)
		parts.collide = true
	# Море шпилей у подножия: узкие ступенчатые башни в кольце вокруг, не заходя в стеки.
	var blocked: Array[Rect2] = []
	for i in _stacks("hive").size():
		blocked.append((_stack_of(key, i)[0].rect as Rect2).grow(14.0))
	var placed := 0
	var tries := 0
	while placed < (46 if near else 30) and tries < 400:
		tries += 1
		var p := c + Vector2(rng.randf_range(-620.0, 620.0), rng.randf_range(-620.0, 620.0))
		var w := rng.randf_range(26.0, 60.0)
		var foot := Rect2(p - Vector2(w, w) * 0.5, Vector2(w, w))
		var ok := true
		for b in blocked:
			if b.intersects(foot):
				ok = false
				break
		if not ok:
			continue
		blocked.append(foot.grow(6.0))
		placed += 1
		var h := rng.randf_range(600.0, 2200.0)
		var y := C.TOWER_BOTTOM
		var ww := w
		for step in 3:
			var top := lerpf(y, h, 0.55 if step == 0 else (0.7 if step == 1 else 1.0))
			parts.box(Vector3(p.x, (y + top) * 0.5, p.y), Vector3(ww, top - y, ww), STONE.lerp(SLATE, rng.randf()), Parts.CONCRETE, 0.1, 0.12, rng.randf())
			parts.box(Vector3(p.x, top - 1.5, p.y), Vector3(ww + 3.0, 3.0, ww + 3.0), DARK, Parts.CONCRETE)
			y = top
			ww *= 0.72
		parts.tube(Vector3(p.x, h, p.y), Vector3(p.x, h + rng.randf_range(40.0, 110.0), p.y), ww * 0.25, IRON, Parts.METAL)


# ---------------------------------------------------------------- Рассечённый монолит-врата

static func _gate(parts: Parts, key: Vector2i, c: Vector2, tops: Array[Vector3], near: bool) -> void:
	var rng := _rng(key, 802)
	var cc := Vector3(c.x, 0, c.y)
	# Арка-перемычка над рассечением между двумя главными стеками (просвет — «врата»).
	parts.box(cc + Vector3(-10 * XZ, 945 * HY, -35 * XZ), Vector3(460 * XZ, 105 * HY, 142 * FP), DARK, Parts.CONCRETE, 0.06, 0.1, 0.4)
	parts.box(cc + Vector3(-22 * XZ, 1015 * HY, -35 * XZ), Vector3(360 * XZ, 38 * HY, 110 * FP), PALE, Parts.CONCRETE)
	parts.box(cc + Vector3(-22 * XZ, 965 * HY, -35 * XZ + 71 * FP + 1.0), Vector3(388 * XZ, 16, 3), AMBER, Parts.LAMP)
	for x in [-182.0, -128.0, 128.0, 182.0]:
		parts.box(cc + Vector3(x * XZ, 925 * HY - 120.0, 37 * XZ), Vector3(10, 160, 22), PALE, Parts.CONCRETE)
	# Нижняя перемычка-эстакада и опоры под ней.
	parts.box(cc + Vector3(12 * XZ, 478 * HY, -22 * XZ), Vector3(395 * XZ, 22, 39), IRON, Parts.METAL)
	parts.box(cc + Vector3(12 * XZ, 478 * HY + 12.0, -22 * XZ + 21.0), Vector3(366 * XZ, 3, 3), AMBER, Parts.LAMP)
	for x in range(-140, 161, 75):
		parts.box(cc + Vector3(float(x) * XZ, 478 * HY - 30.0, -22 * XZ), Vector3(10, 44, 39), DARK, Parts.CONCRETE)
	# Челюсти рассечения: рёбра-зубцы на внутренних гранях щели.
	var a := _stack_of(key, 0)
	var b := _stack_of(key, 1)
	var ra: Rect2 = a[0].rect
	var rb: Rect2 = b[0].rect
	var gap_l := ra.end.x
	var gap_r := rb.position.x
	if gap_r > gap_l + 10.0:
		var n := 14 if near else 7
		for i in n:
			var y := 80.0 + float(i) * (900.0 * HY - 80.0) / float(n)
			var dz := rng.randf_range(-60.0, 60.0)
			parts.box(Vector3(gap_l + 7.0, y, rb.get_center().y + dz), Vector3(14, 18, 40), DARK, Parts.CONCRETE)
			parts.box(Vector3(gap_r - 7.0, y + 40.0, ra.get_center().y - dz), Vector3(14, 18, 40), DARK, Parts.CONCRETE)
	# Корона: ступенчатые зубцы и шпили на вершине главного стека.
	var t0: Vector3 = tops[0]
	for i in 5:
		var off := Vector3(rng.randf_range(-80.0, 80.0), 0, rng.randf_range(-90.0, 90.0))
		var h := rng.randf_range(60.0, 200.0)
		parts.box(t0 + off + Vector3.UP * h * 0.5, Vector3(rng.randf_range(24.0, 60.0), h, rng.randf_range(24.0, 60.0)), SLATE.darkened(0.1), Parts.CONCRETE, 0.05, 0.1, rng.randf())
		parts.tube(t0 + off + Vector3.UP * h, t0 + off + Vector3.UP * (h + rng.randf_range(60.0, 160.0)), 2.5, IRON, Parts.METAL)
	# Ряд светлых окон под вершиной (узнаваемая деталь силуэта).
	parts.box(t0 + Vector3(0, -60, (a[-1].rect as Rect2).size.y * 0.5 + 1.5), Vector3((a[-1].rect as Rect2).size.x * 0.7, 8, 2), Color("#b8b0a0"), Parts.LAMP)
