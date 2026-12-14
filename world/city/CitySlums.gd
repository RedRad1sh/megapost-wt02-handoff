extends RefCounted
## Дно города: бетонное основание на FLOOR_Y и трущобы между основаниями башен.
## Свалка-рельеф из обломков, лабиринт хибар разного размера (самострой из бетона и листа, крыши
## на разных высотах, вторые этажи), проходы, бочки с огнём, кабели. Только near-масса участка.
## Пустые участки-каньоны — сплошные трущобы; у башен — кольцо хибар вплотную к стене.

const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const Parts := preload("res://world/city/CityParts.gd")
const Giga := preload("res://world/city/CityGiga.gd")

const FLOOR_Y := -700.0
const SLAB := 6.0
const CELL := 7.0

const MUD := Color("#24221f")
const RUBBLE := Color("#3a3631")
const SHEET := Color("#3d3730")
const RUST := Color("#5a4232")
const SOOT := Color("#2a2826")
const FIRE := Color("#ff8a3a")
const DIM := Color("#c88a50")


static func r3(x: int, z: int, s: int) -> float:
	return P.r(x, z, s, 700)


## Основание участка (плита и грунт) — для far и near одинаково, видно сверху как тёмное дно.
static func ground(parts: Parts, solids: Array, key: Vector2i, near: bool) -> void:
	var c := Vector2(key) * C.LOT
	var half := C.LOT * 0.5
	var mix := P.urban_biome(key)
	var city_w := mix.x
	var slum_w := mix.y
	var ghetto_w := mix.z

	# Гетто темнее и однороднее (копоть, ровные промышленные крыши), трущобы — рыжее (ржавчина, самострой).
	var ground_tint: Color = MUD.lerp(Color("#1c1a17"), ghetto_w * 0.55).lerp(RUST, slum_w * 0.22)
	parts.box(Vector3(c.x, FLOOR_Y - SLAB * 0.5, c.y), Vector3(C.LOT, SLAB, C.LOT), ground_tint, Parts.CONCRETE, 0.0, 0.0, 0.7)
	if near:
		solids.append([Vector3(C.LOT, SLAB, C.LOT), Transform3D(Basis.IDENTITY, Vector3(c.x, FLOOR_Y - SLAB * 0.5, c.y))])
	if not near or true:
		# Издалека — тёмные пятна крыш, чтобы дно не было гладкой плитой.
		# Плотность и размер пятен читают биом: трущобы — много мелких, гетто — мало, но крупных.
		var count := roundi(lerp(18.0, 30.0, slum_w) - 6.0 * ghetto_w)
		count = clampi(count, 10, 26)
		var size_lo := lerpf(10.0, 7.0, slum_w) + 6.0 * ghetto_w
		var size_hi := lerpf(40.0, 26.0, slum_w) + 24.0 * ghetto_w
		var roof_tint: Color = SOOT.lerp(DIM, slum_w * 0.3).lerp(Color("#15130f"), ghetto_w * 0.4)
		for i in count:
			var p := c + Vector2(r3(key.x, key.y, i * 3) - 0.5, r3(key.x, key.y, i * 3 + 1) - 0.5) * C.LOT * 0.9
			var s := size_lo + (size_hi - size_lo) * r3(key.x, key.y, i * 3 + 2)
			var aspect := 0.7 if city_w >= slum_w and city_w >= ghetto_w else lerpf(0.55, 0.95, r3(key.x, key.y, i * 3 + 777))
			parts.box(Vector3(p.x, FLOOR_Y + 2.5, p.y), Vector3(s, 5.0, s * aspect), roof_tint, Parts.DARK)
			# Кромки частично наложенных покрытий различаются по высоте, низ утоплен.
			var rise := 0.035*(i+1)
			var extent := Vector3(s,5.0+rise*1.5,s*aspect)
			var mid := Vector3(p.x,FLOOR_Y+2.5+rise*0.25,p.y)
			(parts.boxes.back() as Array).append(Transform3D(Basis.from_scale(extent),mid))
		return


## Трущобы на участке: сетка CELL с выбросами, хибары пропускают основания башни и колоссов.
static func slums(parts: Parts, solids: Array, key: Vector2i, row: int, dock: Dictionary = {}) -> void:
	var c := Vector2(key) * C.LOT
	if Giga.blocks(Rect2(c - Vector2(20, 20), Vector2(40, 40))):
		return
	var feet: Array[Rect2] = []
	if dock.get("lot") == key:
		feet.append_array(dock.get("feet",[]))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var o := P.lot(key + Vector2i(dx, dz))
			if not o.is_empty() and (dx == 0 and dz == 0 or bool(o.get("colossus", false))):
				feet.append((o.vols[0].rect as Rect2).grow(0.5))
	var drum := P.drum(key)
	var n := int(C.LOT / CELL)
	var g0 := row * n / C.SLUM_ROWS
	var g1 := (row + 1) * n / C.SLUM_ROWS
	if row == 0:
		solids.append([Vector3(C.LOT, SLAB, C.LOT), Transform3D(Basis.IDENTITY, Vector3(c.x, FLOOR_Y - SLAB * 0.5, c.y))])
	# Людей на дне почти нет: 0–2 стоянки на участок, по 3–9 хибар вокруг костра, чаще у подножия башни
	# (укрытие от капели сверху). Остальное — пустая земля с редким хламом.
	var camps: Array = []
	var roll := r3(key.x, key.y, 40)
	var ncamp := 0 if roll < 0.5 else (1 if roll < 0.88 else 2)
	for ci in ncamp:
		var cc: Vector2
		if not feet.is_empty() and r3(key.x, key.y, 41 + ci) < 0.7:
			# У стены башни: точка на периметре подножия, отступ 6–10 м наружу.
			var f: Rect2 = feet[0]
			var side := int(r3(key.x, key.y, 43 + ci) * 4.0)
			var t := r3(key.x, key.y, 45 + ci)
			var off := lerpf(6.0, 10.0, r3(key.x, key.y, 47 + ci))
			cc = [Vector2(f.end.x + off, lerpf(f.position.y, f.end.y, t)), Vector2(f.position.x - off, lerpf(f.position.y, f.end.y, t)),
				Vector2(lerpf(f.position.x, f.end.x, t), f.end.y + off), Vector2(lerpf(f.position.x, f.end.x, t), f.position.y - off)][side]
		else:
			cc = c + Vector2(r3(key.x, key.y, 49 + ci) - 0.5, r3(key.x, key.y, 51 + ci) - 0.5) * C.LOT * 0.8
		camps.append([cc, lerpf(9.0, 20.0, r3(key.x, key.y, 53 + ci))])
	for gz in range(g0, g1):
		for gx in n:
			var rr := r3(key.x * 97 + gx, key.y * 89 + gz, 11)
			var cell_c := c + (Vector2(gx, gz) + Vector2(0.5, 0.5)) / float(n) * C.LOT - Vector2(C.LOT, C.LOT) * 0.5
			var k := 2.0
			for cm in camps:
				k = minf(k, cell_c.distance_to(cm[0]) / float(cm[1]))
			if k > 1.0:
				if rr < 0.018:
					_junk(parts, solids, key, c, gx, gz, n, rr)
				continue
			# Внутри стоянки: занятость падает к краю, центр — пустой «двор» с костром.
			if k < 0.22 or r3(key.x * 97 + gx, key.y * 89 + gz, 23) > lerpf(0.75, 0.15, k):
				if rr < 0.25:
					_junk(parts, solids, key, c, gx, gz, n, rr)
				continue
			var sx := 1 + int(r3(key.x * 97 + gx, key.y * 89 + gz, 21) * 1.6)
			var sz := 1 + int(r3(key.x * 97 + gx, key.y * 89 + gz, 22) * 1.6)
			var p := cell_c + (Vector2(sx, sz) - Vector2.ONE) * CELL * 0.5
			var w := CELL * float(sx) * lerpf(0.5, 0.9, r3(key.x * 97 + gx, key.y * 89 + gz, 12))
			var d := CELL * float(sz) * lerpf(0.5, 0.9, r3(key.x * 97 + gx, key.y * 89 + gz, 13))
			var rect := Rect2(p - Vector2(w, d) * 0.5, Vector2(w, d))
			var hit := false
			for f in feet:
				if f.intersects(rect):
					hit = true
			if hit:
				continue
			if not drum.is_empty() and Vector2((drum.center as Vector3).x, (drum.center as Vector3).z).distance_to(p) < float(drum.radius) + 4.0:
				continue
			var near_wall := false
			for f in feet:
				if f.grow(CELL * 1.5).intersects(rect):
					near_wall = true
			_hovel(parts, solids, key, gx, gz, p, w, d, rr, 1 if near_wall else 0)
	# Костры стоянок (строятся в ряду, где центр стоянки).
	for cm in camps:
		var gz_c := int((float(cm[0].y) - c.y + C.LOT * 0.5) / C.LOT * float(n))
		if gz_c >= g0 and gz_c < g1:
			var fb := Vector3(cm[0].x, FLOOR_Y, cm[0].y)
			parts.tube(fb, fb + Vector3.UP * 0.9, 0.32, RUST.darkened(0.4), Parts.METAL)
			parts.box(fb + Vector3.UP * 0.95, Vector3(0.45, 0.2, 0.45), FIRE, Parts.LAMP)
			parts.box(fb + Vector3.UP * 0.03, Vector3(6.0, 0.02, 6.0), Color("#4a2c16"), Parts.LAMP)


static func _hovel(parts: Parts, solids: Array, key: Vector2i, gx: int, gz: int, p: Vector2, w: float, d: float, rr: float, extra: int = 0) -> void:
	var s := key.x * 131 + gx * 7
	var t := key.y * 137 + gz * 5
	var floors := 1 + (1 if r3(s, t, 14) < 0.45 else 0) + (1 if r3(s, t, 15) < 0.18 else 0) + (1 if r3(s, t, 16) < 0.06 else 0) + (int(r3(s, t, 17) * float(extra + 1)) if extra > 0 else 0)
	var h1 := lerpf(2.6, 3.6, r3(s, t, 16))
	var yaw := (r3(s, t, 17) - 0.5) * 0.45
	var bas := Basis(Vector3.UP, yaw)
	var tone := RUBBLE.lerp(SHEET, r3(s, t, 18)).darkened(0.15 * r3(s, t, 19))
	var y := FLOOR_Y
	var ww := w
	var dd := d
	for f in floors:
		var kind := Parts.CONCRETE if (f == 0 or r3(s, t, 20 + f) < 0.4) else Parts.METAL
		var col := tone if kind == Parts.CONCRETE else SHEET.lerp(RUST, r3(s, t, 30 + f))
		var c := Vector3(p.x, y + h1 * 0.5, p.y) + bas * Vector3((r3(s, t, 40 + f) - 0.5) * (w - ww), 0, (r3(s, t, 50 + f) - 0.5) * (d - dd))
		parts.beam_xf(Transform3D(bas, c), Vector3(ww, h1, dd), col, kind)
		solids.append([Vector3(ww, h1, dd), Transform3D(bas, c)])
		# Тёмный проём (дверь/окно) и редкий тёплый свет.
		var side := 1.0 if r3(s, t, 60 + f) < 0.5 else -1.0
		var hole := c + bas * Vector3((r3(s, t, 70 + f) - 0.5) * ww * 0.5, -h1 * 0.5 + 1.0, side * (dd * 0.5 + 0.02))
		var lit := r3(s, t, 80 + f) < 0.22
		parts.beam_xf(Transform3D(bas, hole), Vector3(0.9, 1.9 if f == 0 else 1.0, 0.04), DIM.darkened(0.5) if lit else SOOT, Parts.LAMP if lit else Parts.DARK)
		# Крыша: лист с выносом и наклоном; иногда бочка/бак, хлам.
		var roof := Vector3(c.x, y + h1 + 0.05, c.z)
		parts.beam_xf(Transform3D(bas * Basis(Vector3(1, 0, 0), (r3(s, t, 90 + f) - 0.5) * 0.18), roof), Vector3(ww + 0.6, 0.06, dd + 0.6), RUST.darkened(0.2 * r3(s, t, 95)), Parts.METAL)
		y += h1 + 0.1
		ww *= lerpf(0.55, 0.9, r3(s, t, 100 + f))
		dd *= lerpf(0.55, 0.9, r3(s, t, 110 + f))
		h1 = lerpf(2.4, 3.0, r3(s, t, 120 + f))
	if floors > 1 and r3(s, t, 130) < 0.5:
		# Наружная лесенка на второй этаж.
		var a := Vector3(p.x, FLOOR_Y, p.y) + bas * Vector3(w * 0.5 + 0.4, 0, 0)
		parts.collide = false
		parts.beam(a, a + Vector3.UP * (h1 + 0.6), 0.08, 0.08, RUST, Parts.METAL)
		parts.collide = true


## Проход: грязь, лужи, кабели над головой, редкие бочки с огнём.
static func _lane(parts: Parts, key: Vector2i, c: Vector2, gx: int, gz: int, n: int) -> void:
	var p := c + (Vector2(gx, gz) + Vector2(0.5, 0.5)) / float(n) * C.LOT - Vector2(C.LOT, C.LOT) * 0.5
	var s := key.x * 131 + gx * 7
	var t := key.y * 137 + gz * 5
	if r3(s, t, 206) < 0.05:
		# Фонарь на столбе: тусклый тёплый свет над проулком.
		var lp := Vector3(p.x + 2.6, FLOOR_Y, p.y + 2.6)
		parts.beam(lp, lp + Vector3.UP * 5.5, 0.14, 0.14, RUST.darkened(0.3), Parts.METAL)
		parts.box(lp + Vector3(-0.4, 5.4, 0), Vector3(0.6, 0.18, 0.3), DIM, Parts.LAMP)
		parts.box(Vector3(lp.x - 0.4, FLOOR_Y + 0.025, lp.z), Vector3(3.5, 0.02, 3.5), Color("#3d2a18"), Parts.LAMP)
	if r3(s, t, 200) < 0.03:
		var b := Vector3(p.x + (r3(s, t, 201) - 0.5) * 3.0, FLOOR_Y + 0.5, p.y)
		parts.tube(b + Vector3.DOWN * 0.5, b + Vector3.UP * 0.5, 0.35, RUST, Parts.METAL)
		parts.box(b + Vector3.UP * 0.6, Vector3(0.5, 0.25, 0.5), FIRE, Parts.LAMP)
		# Отсвет на земле вокруг костра.
		parts.box(Vector3(b.x, FLOOR_Y + 0.03, b.z), Vector3(4.5, 0.02, 4.5), Color("#5a3218"), Parts.LAMP)
	if r3(s, t, 202) < 0.15:
		parts.box(Vector3(p.x, FLOOR_Y + 0.02, p.y), Vector3(CELL * 0.8, 0.02, CELL * 0.5), Color("#1c1d1e"), Parts.DARK)
	if r3(s, t, 203) < 0.25:
		parts.collide = false
		var a := Vector3(p.x - CELL, FLOOR_Y + 4.5 + r3(s, t, 204) * 2.0, p.y - 1.0)
		var b2 := Vector3(p.x + CELL, FLOOR_Y + 4.0 + r3(s, t, 205) * 2.0, p.y + 1.0)
		parts.tube(a, (a + b2) * 0.5 + Vector3.DOWN * 0.8, 0.03, SOOT)
		parts.tube((a + b2) * 0.5 + Vector3.DOWN * 0.8, b2, 0.03, SOOT)
		parts.collide = true


## Куча хлама/обломков: наклонённые плиты, балки, ящики.
static func _junk(parts: Parts, solids: Array, key: Vector2i, c: Vector2, gx: int, gz: int, n: int, rr: float) -> void:
	var p := c + (Vector2(gx, gz) + Vector2(0.5, 0.5)) / float(n) * C.LOT - Vector2(C.LOT, C.LOT) * 0.5
	var s := key.x * 131 + gx * 7
	var t := key.y * 137 + gz * 5
	for k in 3 + int(r3(s, t, 300) * 4.0):
		var sz := Vector3(lerpf(0.8, 4.5, r3(s, t, 310 + k)), lerpf(0.4, 1.8, r3(s, t, 320 + k)), lerpf(0.8, 3.5, r3(s, t, 330 + k)))
		var b := Basis(Vector3(r3(s, t, 340 + k) - 0.5, 1.0, r3(s, t, 350 + k) - 0.5).normalized(), r3(s, t, 360 + k) * TAU)
		b = Basis(Vector3.UP, r3(s, t, 370 + k) * TAU) * Basis(Vector3(1, 0, 0), (r3(s, t, 380 + k) - 0.5) * 0.9)
		var pos := Vector3(p.x + (r3(s, t, 390 + k) - 0.5) * CELL, FLOOR_Y + sz.y * 0.35, p.y + (r3(s, t, 395 + k) - 0.5) * CELL)
		parts.beam_xf(Transform3D(b, pos), sz, RUBBLE.lerp(RUST, r3(s, t, 398 + k) * 0.5), Parts.CONCRETE)
		solids.append([sz, Transform3D(b, pos)])
