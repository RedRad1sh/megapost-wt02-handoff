extends RefCounted
## Сборка «сот» (CityWarren) в проходимом слое: обвязка выемки, вложенный балкон, дверь, лабиринт комнат.
## Тупиковые комнаты-ячейки жилых сот — квартиры: стальная дверь (DoorField -> ResidentialDoor), за ней
## планировка старого форка (ResidentialInterior: кровать, кухня, стол, шкаф, полки с хламом, свет).
## Прочие комнаты — по темам PropLib (сортировка, архив, пневмо, сервис, общая жилая) плотно, с лампой.
## Геометрия интерьера — во внутреннем подпакете (слой 2: солнце не светит внутрь).

const W := preload("res://world/city/CityWarren.gd")
const Parts := preload("res://world/city/CityParts.gd")
const Lib := preload("res://world/city/PropLib.gd")
const R := preload("res://world/city/CityResidential.gd")
const Staff := preload("res://world/interior_staff/StaffSites.gd")

const WALL := 0.4
const DOOR_W := 1.7
const DOOR_H := 2.6
const APT_W := 1.08     # проём квартирной двери (створка 1.05)
const APT_H := 2.14
const APT_DEPTH := 4.0  # планировка старого форка рассчитана на ~3.9 м; глубже — глухая кладовая
const CONC := Color("#6f6a64")
const STEEL := Color("#44474b")
const LAMP := Color("#ffb46a")
const COLD := Color("#b8d0d8")
const FLOORS := [Color("#4d4b47"), Color("#3f4446"), Color("#504840"), Color("#45423d")]
const LINING := [Color("#5b5f5c"), Color("#6b625a"), Color("#4f5458"), Color("#6a6862")]


static func build(parts: Parts, solids: Array, w: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(w.seed)
	var ip: Parts = parts.inner()
	_niche(ip, solids, w, rng)
	if bool(w.res):
		_corridor(parts, ip, solids, w, rng)
	else:
		_rooms(parts, ip, solids, w, rng)


## Бокс в системе выемки (u, v, h — диапазоны). solid — с коллизией (явной, в solids).
static func _b(ip: Parts, solids: Array, w: Dictionary, u0: float, u1: float, v0: float, v1: float, h0: float, h1: float, col: Color, kind: float, solid: bool) -> void:
	var ab := W.box(w, u0, u1, v0, v1, h0, h1)
	ip.collide = false
	ip.box(ab.get_center(), ab.size, col, kind)
	ip.collide = true
	if solid:
		solids.append([ab.size, Transform3D(Basis.IDENTITY, ab.get_center())])


## Направление (du, dv) системы выемки в мире.
static func _dir(w: Dictionary, d: Vector2) -> Vector3:
	var s: Vector2i = w.s
	var du := Vector3(0, 0, 1) if s.x != 0 else Vector3(1, 0, 0)
	var dv := -Vector3(s.x, 0, s.y)
	return (du * d.x + dv * d.y).normalized()


static func _light(ip: Parts, w: Dictionary, p: Vector2, h: float, col: Color, rng_m: float, energy: float) -> void:
	ip.lights.append([W.pt(w, p.x, p.y, h), col, rng_m, energy])


static func _niche(ip: Parts, solids: Array, w: Dictionary, rng: RandomNumberGenerator) -> void:
	var cu := float(w.cu)
	var nw := float(w.nw)
	var nd := float(w.nd)
	var nh := float(w.nh)
	var l := cu - nw * 0.5
	var r := cu + nw * 0.5
	_b(ip, solids, w, l, r, 0.0, nd, -0.3, 0.0, Color("#55534e"), Parts.DECK, true)
	var ru0 := float(w.ru0)
	var ru1 := ru0 + float(w.rw)
	_wall_u(ip, solids, w, ru0, ru1, nd, nd + WALL, [cu], 2.2, 3.0, CONC.darkened(0.15), Parts.CONCRETE)
	_b(ip, solids, w, cu - 1.5, cu + 1.5, nd - 0.35, nd, 3.0, 3.45, STEEL, Parts.METAL, true)
	for sg in [-1.0, 1.0]:
		_b(ip, solids, w, cu + sg * 1.1 - 0.2, cu + sg * 1.1 + 0.2, nd - 0.35, nd, 0.0, 3.0, STEEL, Parts.METAL, true)
	_b(ip, solids, w, cu - 0.6, cu + 0.6, nd - 0.5, nd - 0.35, 3.55, 3.7, LAMP, Parts.LAMP, false)
	_light(ip, w, Vector2(cu, nd - 2.0), 3.4, LAMP, 9.0, 0.9)
	# Вложенный балкон второго этажа: плита на консолях, парапет, тёмный проём, бельё.
	var bh := W.H + 0.9
	var bd := lerpf(2.2, minf(3.6, nd - 1.5), rng.randf())
	var bl := l + rng.randf_range(0.6, 2.0)
	var br := r - rng.randf_range(0.6, 2.0)
	_b(ip, solids, w, bl, br, nd - bd, nd, bh - 0.45, bh, CONC.darkened(0.1), Parts.CONCRETE, true)
	_b(ip, solids, w, bl, br, nd - bd, nd - bd + 0.3, bh, bh + 1.1, CONC.darkened(0.2), Parts.CONCRETE, true)
	var k := bl + 1.0
	while k < br - 0.5:
		_b(ip, solids, w, k - 0.25, k + 0.25, nd - 0.9, nd, bh - 1.4, bh - 0.45, CONC.darkened(0.3), Parts.CONCRETE, true)
		k += rng.randf_range(2.5, 4.0)
	var du := rng.randf_range(bl + 1.2, maxf(bl + 1.3, br - 1.2))
	_b(ip, solids, w, du - 0.8, du + 0.8, nd - 0.06, nd, bh, bh + 2.4, Color("#1c1d1f"), Parts.DARK, false)
	if rng.randf() < 0.6:
		_b(ip, solids, w, du - 0.3, du + 0.3, nd - 0.25, nd - 0.1, bh + 2.55, bh + 2.68, LAMP.darkened(0.25), Parts.LAMP, false)
	if bool(w.res) and rng.randf() < 0.7:
		var y0 := bh + 1.9
		ip.collide = false
		ip.tube(W.pt(w, bl + 0.3, nd - bd + 0.5, y0), W.pt(w, br - 0.3, nd - bd + 0.5, y0), 0.015, STEEL)
		var x := bl + 0.8
		while x < br - 0.8:
			var cloth: Color = [Color("#7a6a58"), Color("#5c6670"), Color("#8a7d6a"), Color("#6b4d45")][rng.randi() % 4]
			var cw := rng.randf_range(0.4, 0.9)
			_b(ip, solids, w, x, x + cw, nd - bd + 0.48, nd - bd + 0.52, y0 - rng.randf_range(0.5, 0.9), y0, cloth, Parts.PANEL, false)
			x += cw + rng.randf_range(0.2, 0.7)
		ip.collide = true
	ip.collide = false
	for i in 1 + rng.randi() % 2:
		var vv := rng.randf_range(1.0, nd - 1.0)
		ip.tube(W.pt(w, l + 0.1, vv, nh - 0.6 - float(i) * 0.6), W.pt(w, r - 0.1, vv, nh - 0.6 - float(i) * 0.6), rng.randf_range(0.12, 0.25), STEEL.darkened(0.2))
	ip.tube(W.pt(w, l + 0.35, 0.5, 0.0), W.pt(w, l + 0.35, 0.5, nh), 0.15, Color("#6b5443"))
	ip.collide = true
	# Вход обжит: почтовые ящики (жильё) или решётка вентиляции, скамья, хлам у стен выемки.
	var box_u := cu + 3.7 if cu + 6.0 < r else cu - 3.7
	if absf(box_u - cu) > 3.0 and box_u - 2.2 > l and box_u + 2.2 < r:
		_prop(ip, solids, w, "numbered_mailbox_wall" if bool(w.res) else "vent_louver", Vector2(box_u, nd - 0.32), Vector2(0, -1), true)
	if rng.randf() < 0.8:
		_prop(ip, solids, w, "gallery_bench", Vector2(l + 0.35, rng.randf_range(1.5, maxf(1.6, nd - 1.5))), Vector2(1, 0), true)
	for j in 1 + rng.randi() % 3:
		_prop(ip, solids, w, ["parcel_stack", "mailbag_cart", "receiving_pallet", "dispatch_trolley"][rng.randi() % 4], Vector2(r - 0.8, lerpf(1.0, nd - 1.0, (float(j) + 0.5) / 3.0)), Vector2(-1, 0), true)


## Стена поперёк глубины (плоскость v) от u0 до u1 с проёмами dw x dh в точках doors.
static func _wall_u(ip: Parts, solids: Array, w: Dictionary, u0: float, u1: float, v0: float, v1: float, doors: Array, dw: float, dh: float, col: Color, kind: float) -> void:
	var cur := u0
	var ds := doors.duplicate()
	ds.sort()
	for dc in ds:
		var a := float(dc) - dw * 0.5
		if a > cur + 0.05:
			_b(ip, solids, w, cur, a, v0, v1, 0.0, W.H, col, kind, true)
		_b(ip, solids, w, a, a + dw, v0, v1, dh, W.H, col, kind, true)
		cur = a + dw
	if u1 > cur + 0.05:
		_b(ip, solids, w, cur, u1, v0, v1, 0.0, W.H, col, kind, true)


## Стена вдоль глубины (плоскость u) от v0 до v1 с проёмами dw x dh.
static func _wall_v(ip: Parts, solids: Array, w: Dictionary, u0: float, u1: float, v0: float, v1: float, doors: Array, dw: float, dh: float, col: Color, kind: float) -> void:
	var cur := v0
	var ds := doors.duplicate()
	ds.sort()
	for dc in ds:
		var a := float(dc) - dw * 0.5
		if a > cur + 0.05:
			_b(ip, solids, w, u0, u1, cur, a, 0.0, W.H, col, kind, true)
		_b(ip, solids, w, u0, u1, a, a + dw, dh, W.H, col, kind, true)
		cur = a + dw
	if v1 > cur + 0.05:
		_b(ip, solids, w, u0, u1, cur, v1, 0.0, W.H, col, kind, true)


## Модель из PropLib: p — (u, v) центра основания, m — направление «лицом» в координатах (u, v).
static func _prop(ip: Parts, solids: Array, w: Dictionary, id: String, p: Vector2, m: Vector2, solid: bool, h: float = 0.0) -> void:
	var sz := Lib.size(id)
	var face := _dir(w, m)
	var origin := W.pt(w, p.x, p.y, h)
	var basis := Basis.looking_at(-face, Vector3.UP)
	ip.prop(id, Transform3D(basis, origin))
	if not solid:
		return
	var ab := Lib.bounds(id)
	if ab.size == Vector3.ZERO:
		ab = AABB(Vector3(-sz.x * 0.5, 0, -sz.z * 0.5), sz)
	if minf(ab.size.x, ab.size.z) < 0.3 or ab.size.y < 0.3:
		return
	solids.append([ab.size, Transform3D(basis, origin + basis * ab.get_center())])


# ---------------------------------------------------------------- лабиринт

static func _rooms(parts: Parts, ip: Parts, solids: Array, w: Dictionary, rng: RandomNumberGenerator) -> void:
	var wc := int(w.wc)
	var dc := int(w.dc)
	var ru0 := float(w.ru0)
	var v0 := float(w.nd)
	var rw := float(w.rw)
	var rd := float(w.rd)
	var res := bool(w.res)
	var C := W.CELL
	# 1) Ячейки -> комнаты. В жилых сотах больше одиночных ячеек (из них выходят квартиры).
	var p4 := 0.08 if res else 0.15
	var p2 := 0.25 if res else 0.45
	var p3 := 0.38 if res else 0.7
	var room := {}
	var rooms: Array = []
	for j in dc:
		for i in wc:
			var c := Vector2i(i, j)
			if room.has(c):
				continue
			var cells := [c]
			var roll := rng.randf()
			var right := Vector2i(i + 1, j)
			var back := Vector2i(i, j + 1)
			var diag := Vector2i(i + 1, j + 1)
			if roll < p4 and i + 1 < wc and j + 1 < dc and not room.has(right) and not room.has(back) and not room.has(diag):
				cells = [c, right, back, diag]
			elif roll < p2 and i + 1 < wc and not room.has(right):
				cells = [c, right]
			elif roll < p3 and j + 1 < dc and not room.has(back):
				cells = [c, back]
			for cc in cells:
				room[cc] = rooms.size()
			rooms.append(cells)
	# 2) Смежность: пара комнат -> общие границы [ячейка, соседняя ячейка (+x или +z)].
	var adj := {}
	for c in room:
		for dd in [Vector2i(1, 0), Vector2i(0, 1)]:
			var o: Vector2i = c + dd
			if not room.has(o) or room[o] == room[c]:
				continue
			var k := Vector2i(mini(room[c], room[o]), maxi(room[c], room[o]))
			if not adj.has(k):
				adj[k] = []
			adj[k].append([c, o])
	# 3) Остовное дерево от входной комнаты + редкие петли.
	var entry := Vector2i(clampi(int(floor((float(w.cu) - ru0) / C)), 0, wc - 1), 0)
	var doors := {}
	var degree := {}
	var seen := {room[entry]: true}
	var frontier: Array = [room[entry]]
	var keys := adj.keys()
	while not frontier.is_empty():
		var cur: int = frontier[rng.randi() % frontier.size()]
		var opts := []
		for k in keys:
			if (k.x == cur and not seen.has(k.y)) or (k.y == cur and not seen.has(k.x)):
				opts.append(k)
		if opts.is_empty():
			frontier.erase(cur)
			continue
		var pick: Vector2i = opts[rng.randi() % opts.size()]
		var seg: Array = adj[pick][rng.randi() % adj[pick].size()]
		doors["%s|%s" % [seg[0], seg[1]]] = true
		degree[pick.x] = int(degree.get(pick.x, 0)) + 1
		degree[pick.y] = int(degree.get(pick.y, 0)) + 1
		var nxt := pick.y if pick.x == cur else pick.x
		seen[nxt] = true
		frontier.append(nxt)
	for k in keys:
		if rng.randf() < 0.12:
			var seg2: Array = adj[k][rng.randi() % adj[k].size()]
			var dk := "%s|%s" % [seg2[0], seg2[1]]
			if not doors.has(dk):
				doors[dk] = true
				degree[k.x] = int(degree.get(k.x, 0)) + 1
				degree[k.y] = int(degree.get(k.y, 0)) + 1
	# 4) Квартиры: тупиковые одиночные ячейки жилых сот (не входная).
	var apt := {}
	if res:
		for ri in rooms.size():
			if ri != room[entry] and (rooms[ri] as Array).size() == 1 and int(degree.get(ri, 0)) == 1 and rng.randf() < 0.85:
				apt[ri] = true
	# 5) Пол, потолок, облицовка периметра.
	var fl: Color = FLOORS[rng.randi() % FLOORS.size()]
	_b(ip, solids, w, ru0, ru0 + rw, v0, v0 + rd, -0.3, 0.0, fl, Parts.DECK, true)
	_b(ip, solids, w, ru0, ru0 + rw, v0, v0 + rd, W.H, W.H + 0.3, CONC.darkened(0.35), Parts.CONCRETE, false)
	var lin: Color = LINING[rng.randi() % LINING.size()]
	_b(ip, solids, w, ru0, ru0 + rw, v0 + rd - 0.3, v0 + rd, 0.0, W.H, lin, Parts.PANEL, true)
	_b(ip, solids, w, ru0, ru0 + 0.3, v0, v0 + rd, 0.0, W.H, lin, Parts.PANEL, true)
	_b(ip, solids, w, ru0 + rw - 0.3, ru0 + rw, v0, v0 + rd, 0.0, W.H, lin, Parts.PANEL, true)
	# 6) Внутренние стены с проёмами; квартирные — узкая дверь со створкой и планировкой старого форка.
	var wall_col := lin.darkened(0.12)
	var door_at := {}
	var apt_n := 0
	for c in room:
		for dd in [Vector2i(1, 0), Vector2i(0, 1)]:
			var o: Vector2i = c + dd
			if not room.has(o) or room[o] == room[c]:
				continue
			var has_door := doors.has("%s|%s" % [c, o])
			var a_cell := Vector2i(-1, -1)
			if has_door and apt.has(room[c]):
				a_cell = c
			elif has_door and apt.has(room[o]):
				a_cell = o
			var is_apt := a_cell.x >= 0
			var dw := APT_W if is_apt else DOOR_W
			var dh := APT_H if is_apt else DOOR_H
			var mid: float
			var dp: Vector2
			if dd.x == 1:
				var u := ru0 + float(o.x) * C
				mid = v0 + (float(c.y) + 0.5) * C + rng.randf_range(-1.5, 1.5)
				_wall_v(ip, solids, w, u - WALL * 0.5, u + WALL * 0.5, v0 + float(c.y) * C, v0 + float(c.y + 1) * C, [mid] if has_door else [], dw, dh, wall_col, Parts.PANEL)
				dp = Vector2(u, mid)
			else:
				var v := v0 + float(o.y) * C
				mid = ru0 + (float(c.x) + 0.5) * C + rng.randf_range(-1.5, 1.5)
				_wall_u(ip, solids, w, ru0 + float(c.x) * C, ru0 + float(c.x + 1) * C, v - WALL * 0.5, v + WALL * 0.5, [mid] if has_door else [], dw, dh, wall_col, Parts.PANEL)
				dp = Vector2(mid, v)
			if not has_door:
				continue
			for x in [c, o]:
				door_at[x] = door_at.get(x, []) + [dp]
			if is_apt:
				apt_n += 1
				var out := Vector2(dd) * (1.0 if a_cell == c else -1.0)
				_apartment(parts, ip, solids, w, a_cell, dp, out, apt_n, rng)
	door_at[entry] = door_at.get(entry, []) + [Vector2(float(w.cu), v0)]
	# 7) Обстановка прочих комнат по темам.
	for ri in rooms.size():
		if apt.has(ri):
			continue
		var cells: Array = rooms[ri]
		var theme: String
		if ri == room[entry]:
			theme = "living" if res else "service"
		elif res and rng.randf() < 0.5:
			theme = "living"
		else:
			theme = Lib.THEME_ORDER[rng.randi() % Lib.THEME_ORDER.size()]
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		var keep: Array = []
		for c in cells:
			lo = lo.min(Vector2(ru0 + float(c.x) * C, v0 + float(c.y) * C))
			hi = hi.max(Vector2(ru0 + float(c.x + 1) * C, v0 + float(c.y + 1) * C))
			for dpp in door_at.get(c, []):
				keep.append(Rect2(dpp - Vector2(1.5, 1.5), Vector2(3.0, 3.0)))
		var fr := Rect2(lo, hi - lo).grow(-WALL * 0.5 - 0.05)
		if lo.y <= v0 + 0.01:
			fr.position.y += WALL * 0.5 + 0.05
			fr.size.y -= WALL * 0.5 + 0.05
		_furnish(ip, solids, w, fr, theme, keep, rng, ri == room[entry])


## Квартира в ячейке a: дверь в точке dp стены, out — из квартиры в коридор (u, v).
static func _apartment(parts: Parts, ip: Parts, solids: Array, w: Dictionary, a: Vector2i, dp: Vector2, out: Vector2, n: int, rng: RandomNumberGenerator) -> void:
	var C := W.CELL
	var ru0 := float(w.ru0)
	var v0 := float(w.nd)
	var z := _dir(w, out)
	var basis := Basis(Vector3.UP.cross(z), Vector3.UP, z)
	var dxf := Transform3D(basis, W.pt(w, dp.x, dp.y, 0.0))
	# Края комнаты вдоль стены двери — в локальном x двери.
	var along := Vector2(0, 1) if absf(out.x) > 0.5 else Vector2(1, 0)
	var q0: float
	var q1: float
	var qm: float
	if absf(out.x) > 0.5:
		q0 = v0 + float(a.y) * C + WALL * 0.5
		q1 = v0 + float(a.y + 1) * C - WALL * 0.5
		qm = dp.y
	else:
		q0 = ru0 + float(a.x) * C + WALL * 0.5
		q1 = ru0 + float(a.x + 1) * C - WALL * 0.5
		qm = dp.x
	var sgn := signf(basis.x.dot(_dir(w, along)))
	var e0 := (q0 - qm) * sgn
	var e1 := (q1 - qm) * sgn
	# Глухая перегородка-кладовая на глубине APT_DEPTH (планировка старого форка — ~3.9 м).
	var back := dp - out * APT_DEPTH
	if absf(out.x) > 0.5:
		_wall_v(ip, solids, w, back.x - 0.15, back.x + 0.15, q0, q1, [], 0.0, 0.0, Color("#5e5a54"), Parts.PANEL)
	else:
		_wall_u(ip, solids, w, q0, q1, back.y - 0.15, back.y + 0.15, [], 0.0, 0.0, Color("#5e5a54"), Parts.PANEL)
	var seed := int(w.seed) * 31 + n * 7919
	var rv := rng.randf()
	var col: Color = R.DOOR_COLORS[(n + seed) % R.DOOR_COLORS.size()].darkened(0.15 + 0.2 * rv)
	parts.leaves.append([Transform3D(dxf.basis * Basis.from_scale(Vector3(1.0, 2.04, 0.1)), dxf * Vector3(0, 1.02, -0.02)), col, Color(Parts.PANEL, 0, 0, rv)])
	parts.door_specs.append([dxf, {"left": minf(e0, e1), "right": maxf(e0, e1), "back": -(APT_DEPTH - 0.1), "front": -0.2,
		"height": W.H - 0.05, "seed": seed}, col, "%d%s-%02d" % [int(w.t) + 50, "ABCDEFGH"[int(w.seed) % 8], n], parts.leaves.size() - 1])
	# Над дверью — номерной фонарь со стороны коридора (часть погашена).
	if rv < 0.6:
		var lp := dp + out * 0.3
		_b(ip, solids, w, lp.x - 0.15, lp.x + 0.15, lp.y - 0.15, lp.y + 0.15, 2.35, 2.47, LAMP.darkened(0.3), Parts.LAMP, false)


## Мебель: у стен по периметру, стенные модели, центр комнаты, мелкий хлам, трубы, свет.
static func _furnish(ip: Parts, solids: Array, w: Dictionary, r: Rect2, theme: String, keep: Array, rng: RandomNumberGenerator, at_entry: bool) -> void:
	var th: Dictionary = Lib.THEMES[theme]
	# Do not consume layout RNG or rearrange furniture to make space for an NPC.
	var staffable := at_entry and theme == "service" and int(w.seed) % 3 != 1
	var first_fixture := Staff.fixture_counts(ip) if staffable else Vector2i.ZERO
	var lights_before := ip.lights.size()
	var used: Array = keep.duplicate()
	var sides := [
		[r.position, Vector2(1, 0), Vector2(0, 1), r.size.x],
		[Vector2(r.end.x, r.position.y), Vector2(0, 1), Vector2(-1, 0), r.size.y],
		[r.end, Vector2(-1, 0), Vector2(0, -1), r.size.x],
		[Vector2(r.position.x, r.end.y), Vector2(0, -1), Vector2(1, 0), r.size.y]]
	var start := rng.randi() % 4
	var placed := 0
	var area := r.size.x * r.size.y
	var want := int(clampf(area / 5.0, 5.0, 14.0)) + rng.randi() % 3
	var pool: Array = th.floor + th.floor + th.floor
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	for si in 4:
		var sd: Array = sides[(start + si) % 4]
		var t := rng.randf_range(0.05, 0.5)
		var stuck := 0
		while t < float(sd[3]) - 0.4 and placed < want and stuck < pool.size():
			var id: String = pool[stuck]
			var sz := Lib.size(id)
			if t + sz.x > float(sd[3]) - 0.05 or sz.z > minf(r.size.x, r.size.y) * 0.45:
				stuck += 1
				continue
			var p: Vector2 = sd[0] + sd[1] * (t + sz.x * 0.5) + sd[2] * (sz.z * 0.5 + 0.05)
			var fp := _foot(p, sd[1], sd[2], sz)
			if _hit(fp, used):
				t += 0.4
				stuck = 0
				continue
			used.append(fp)
			_prop(ip, solids, w, id, p, sd[2], true)
			placed += 1
			pool.remove_at(stuck)
			pool.append(id)
			stuck = 0
			t += sz.x + rng.randf_range(0.05, 0.35)
	for k in 2 + rng.randi() % 2:
		var sd2: Array = sides[rng.randi() % 4]
		var wid: String = th.wall[rng.randi() % th.wall.size()]
		var wsz := Lib.size(wid)
		if wsz.x > float(sd2[3]) - 0.8:
			continue
		var wp: Vector2 = sd2[0] + sd2[1] * rng.randf_range(wsz.x * 0.5 + 0.3, float(sd2[3]) - wsz.x * 0.5 - 0.3) + sd2[2] * (wsz.z * 0.5 + 0.02)
		var wfp := _foot(wp, sd2[1], sd2[2], wsz)
		if _hit(wfp, used):
			continue
		used.append(wfp)
		_prop(ip, solids, w, wid, wp, sd2[2], wsz.y > 1.5, 0.0 if wsz.y > 1.5 else 1.3)
	# Центр: ряды по назначению комнаты с проходами; если не влезли — одиночный предмет темы.
	var rows := _rows(ip, solids, w, r, theme, used, rng)
	for k in (0 if rows > 0 else (2 if maxf(r.size.x, r.size.y) > 8.0 else 1)):
		var cid: String = th.center[rng.randi() % th.center.size()]
		var csz := Lib.size(cid)
		var dir := Vector2(1, 0) if rng.randf() < 0.5 else Vector2(0, 1)
		var cp := r.get_center() + (Vector2(dir.y, dir.x) * (float(k) - 0.5) * 3.2 if maxf(r.size.x, r.size.y) > 8.0 else Vector2.ZERO)
		var cfp := _foot(cp, Vector2(dir.y, -dir.x), dir, csz).grow(0.5)
		if r.encloses(cfp) and not _hit(cfp, used):
			used.append(cfp)
			_prop(ip, solids, w, cid, cp, dir, true)
	# Трубы по стене в технических комнатах.
	if theme in ["pneumatic", "service", "sorting"] and rng.randf() < 0.8:
		var sd3: Array = sides[rng.randi() % 4]
		var x := 0.4
		while x < float(sd3[3]) - 2.2:
			var pid: String = ["flanged_pipe_run", "gate_valve", "pneumatic_elbow"][rng.randi() % 3]
			var psz := Lib.size(pid)
			if x + psz.x > float(sd3[3]) - 0.2:
				break
			_prop(ip, solids, w, pid, sd3[0] + sd3[1] * (x + psz.x * 0.5) + sd3[2] * (psz.z * 0.5 + 0.05), sd3[2], false, 3.0)
			x += psz.x + 0.05
	if theme == "sorting" and rng.randf() < 0.6:
		var al := Vector2(1, 0) if r.size.x > r.size.y else Vector2(0, 1)
		_prop(ip, solids, w, "envelope_carrier_rail", r.get_center() + Vector2(al.y, al.x) * 1.4, Vector2(al.y, al.x), false, W.H - 1.2)
	# Свет: плафон, светящаяся полоса и настоящая лампа; часть комнат — без света.
	var c := r.get_center()
	_prop(ip, solids, w, "caged_ceiling_light", c, Vector2(1, 0), false, W.H - 0.26)
	if rng.randf() < 0.85:
		var col := LAMP if rng.randf() < 0.7 else COLD
		_b(ip, solids, w, c.x - 0.6, c.x + 0.6, c.y - 0.1, c.y + 0.1, W.H - 0.2, W.H - 0.12, col, Parts.LAMP, false)
		_light(ip, w, c, W.H - 0.6, col, maxf(r.size.x, r.size.y) * 0.85 + 2.0, rng.randf_range(0.6, 1.1))
	if maxf(r.size.x, r.size.y) > 8.0 and rng.randf() < 0.6:
		var al2 := Vector2(1, 0) if r.size.x > r.size.y else Vector2(0, 1)
		_prop(ip, solids, w, "suspended_cable_tray", c + Vector2(al2.y, al2.x) * 1.2, Vector2(al2.y, al2.x), false, W.H - 0.75)
	if staffable and ip.lights.size() > lights_before:
		Staff.place_mechanic(ip, w, r, used, first_fixture, keep.size())


static func _foot(p: Vector2, a: Vector2, n: Vector2, sz: Vector3) -> Rect2:
	var ext := (a * sz.x * 0.5).abs() + (n * sz.z * 0.5).abs()
	return Rect2(p - ext, ext * 2.0)


static func _hit(r: Rect2, used: Array) -> bool:
	for o in used:
		if (o as Rect2).intersects(r):
			return true
	return false


# ---------------------------------------------------------------- жилые соты: коридор с квартирами

const AD := 3.9      # глубина квартиры (планировка старого форка)
const CW := 0.2      # стена коридора/перегородка
const CORR := 1.2    # полуширина коридора


## Коридор от входа вглубь; по обе стороны — квартиры 2.8–5 м шириной со старой планировкой за дверью.
static func _corridor(parts: Parts, ip: Parts, solids: Array, w: Dictionary, rng: RandomNumberGenerator) -> void:
	var ru0 := float(w.ru0)
	var rw := float(w.rw)
	var v0 := float(w.nd)
	var rd := float(w.rd)
	var cu := float(w.cu)
	var fl: Color = FLOORS[rng.randi() % FLOORS.size()]
	var lin: Color = LINING[rng.randi() % LINING.size()]
	var wall := lin.darkened(0.1)
	_b(ip, solids, w, ru0, ru0 + rw, v0, v0 + rd, -0.3, 0.0, fl, Parts.DECK, true)
	_b(ip, solids, w, ru0, ru0 + rw, v0, v0 + rd, W.H, W.H + 0.3, CONC.darkened(0.35), Parts.CONCRETE, false)
	# Торец коридора и глухие края блока.
	_b(ip, solids, w, cu - CORR, cu + CORR, v0 + rd - 0.3, v0 + rd, 0.0, W.H, lin, Parts.PANEL, true)
	var n := 0
	for side in [-1.0, 1.0]:
		var face: float = cu + side * CORR                       # поверхность стены со стороны коридора
		var mid: float = face + side * CW * 0.5                  # ось стены
		var back: float = face + side * (CW + AD)                # внутренняя поверхность задней стены квартир
		var edge := ru0 + 0.3 if side < 0.0 else ru0 + rw - 0.3
		var fits: bool = (back - edge) * side <= -CW
		# Раскладка квартир вдоль коридора.
		var spans: Array = []
		if fits:
			var a := v0 + 0.3
			while v0 + rd - 0.3 - a >= 2.8:
				var aw := minf(rng.randf_range(2.8, 5.0), v0 + rd - 0.3 - a)
				if v0 + rd - 0.3 - (a + aw) < 2.8:
					aw = v0 + rd - 0.3 - a
				spans.append(Vector2(a, a + aw))
				a += aw
		# Стена коридора с проёмами дверей (или глухая).
		var door_v: Array = []
		for sp in spans:
			door_v.append(sp.x + 1.0 + CW if rng.randf() < 0.5 else sp.y - 1.0 - CW)
		_wall_v(ip, solids, w, minf(face, face + side * CW), maxf(face, face + side * CW), v0, v0 + rd, door_v, APT_W, APT_H, wall, Parts.PANEL)
		if not fits:
			continue
		# Задняя стена блока и перегородки между квартирами.
		_b(ip, solids, w, minf(back, back + side * CW), maxf(back, back + side * CW), v0, v0 + rd, 0.0, W.H, wall, Parts.PANEL, true)
		for i in range(1, spans.size()):
			var pv: float = spans[i].x
			_b(ip, solids, w, minf(face + side * CW, back), maxf(face + side * CW, back), pv - CW * 0.5, pv + CW * 0.5, 0.0, W.H, wall, Parts.PANEL, true)
		for i in spans.size():
			n += 1
			var sp: Vector2 = spans[i]
			var dv: float = door_v[i]
			_apt_door(parts, ip, solids, w, Vector2(mid, dv), Vector2(-side, 0), sp.x + CW * 0.5, sp.y - CW * 0.5, n, rng)
			# Домофон у двери (со стороны коридора).
			_prop(ip, solids, w, "wall_intercom", Vector2(face - side * 0.1, dv + (0.95 if dv < (sp.x + sp.y) * 0.5 else -0.95)), Vector2(-side, 0), false, 1.25)
	# Коридор: свет через 6 м, трубы под потолком, лоток кабелей, у входа — ящики и тележки.
	var v := v0 + 2.5
	var k := 0
	while v < v0 + rd - 1.0:
		_prop(ip, solids, w, "caged_ceiling_light", Vector2(cu, v), Vector2(0, 1), false, W.H - 0.26)
		if rng.randf() < 0.8:
			_b(ip, solids, w, cu - 0.08, cu + 0.08, v - 0.5, v + 0.5, W.H - 0.2, W.H - 0.12, LAMP if k % 3 != 2 else COLD, Parts.LAMP, false)
			_light(ip, w, Vector2(cu, v), W.H - 0.5, LAMP, 6.5, 0.7)
		v += 6.0
		k += 1
	ip.collide = false
	var py := W.H - 0.35
	ip.tube(W.pt(w, cu - CORR + 0.25, v0, py), W.pt(w, cu - CORR + 0.25, v0 + rd - 0.3, py), 0.11, STEEL.darkened(0.2))
	ip.tube(W.pt(w, cu - CORR + 0.55, v0, py - 0.05), W.pt(w, cu - CORR + 0.55, v0 + rd - 0.3, py - 0.05), 0.07, Color("#6b5443"))
	ip.collide = true
	if rd > 10.0:
		_prop(ip, solids, w, "suspended_cable_tray", Vector2(cu + CORR - 0.45, v0 + rd * 0.5), Vector2(1, 0), false, W.H - 0.7)


## Дверь квартиры: dp — точка на оси стены (u, v), out — из квартиры в коридор, q0..q1 — края квартиры вдоль стены.
static func _apt_door(parts: Parts, ip: Parts, solids: Array, w: Dictionary, dp: Vector2, out: Vector2, q0: float, q1: float, n: int, rng: RandomNumberGenerator) -> void:
	var z := _dir(w, out)
	var basis := Basis(Vector3.UP.cross(z), Vector3.UP, z)
	var dxf := Transform3D(basis, W.pt(w, dp.x, dp.y, 0.0))
	var along := Vector2(0, 1) if absf(out.x) > 0.5 else Vector2(1, 0)
	var qm := dp.y if absf(out.x) > 0.5 else dp.x
	var sgn := signf(basis.x.dot(_dir(w, along)))
	var e0 := (q0 - qm) * sgn
	var e1 := (q1 - qm) * sgn
	var seed := int(w.seed) * 31 + n * 7919
	var rv := rng.randf()
	var col: Color = R.DOOR_COLORS[(n + seed) % R.DOOR_COLORS.size()].darkened(0.1 + 0.2 * rv)
	parts.leaves.append([Transform3D(dxf.basis * Basis.from_scale(Vector3(1.0, 2.04, 0.1)), dxf * Vector3(0, 1.02, -0.02)), col, Color(Parts.PANEL, 0, 0, rv)])
	parts.door_specs.append([dxf, {"left": minf(e0, e1) + 0.12, "right": maxf(e0, e1) - 0.12, "back": -(AD - 0.05), "front": -0.22,
		"height": W.H - 0.1, "seed": seed}, col, "%d%s-%02d" % [int(w.t) + 50, "ABCDEFGH"[int(w.seed) % 8], n], parts.leaves.size() - 1])
	# Стальная рама и лампа над дверью со стороны коридора.
	var f := dp + out * (CW * 0.5 + 0.04)
	var a := Vector2(along.x, along.y)
	for sg in [-1.0, 1.0]:
		var j: Vector2 = f + a * sg * 0.58
		_b(ip, solids, w, j.x - 0.05, j.x + 0.05, j.y - 0.05, j.y + 0.05, 0.0, 2.2, STEEL, Parts.METAL, false)
	var l0 := f - a * 0.64
	var l1 := f + a * 0.64
	_b(ip, solids, w, minf(l0.x, l1.x) - 0.04, maxf(l0.x, l1.x) + 0.04, minf(l0.y, l1.y) - 0.04, maxf(l0.y, l1.y) + 0.04, 2.16, 2.3, STEEL, Parts.METAL, false)
	if rv < 0.7:
		var lp := dp + out * 0.25
		_b(ip, solids, w, lp.x - 0.12, lp.x + 0.12, lp.y - 0.12, lp.y + 0.12, 2.45, 2.55, LAMP.darkened(0.2), Parts.LAMP, false)


## Ряды по теме: pair — спина к спине (стеллажи, койки), aisle — проход между рядами, gap — между предметами.
const ROWS := {
	"living": {"ids": ["courier_double_bunk", "courier_double_bunk", "sleeping_pod"], "pair": true, "aisle": 1.4, "gap": 0.35},
	"sorting": {"ids": ["stamping_station", "parcel_floor_scale", "sorting_tray_wall", "parcel_stack"], "pair": true, "aisle": 1.6, "gap": 0.25},
	"archive": {"ids": ["letter_shelves", "letter_shelves", "unclaimed_archive_cage"], "pair": true, "aisle": 1.3, "gap": 0.05},
	"pneumatic": {"ids": ["pressure_receiver", "piston_compressor", "pneumatic_relay_console"], "pair": false, "aisle": 1.6, "gap": 0.6},
	"service": {"ids": ["repair_workbench", "breaker_cabinet", "repair_workbench"], "pair": true, "aisle": 1.5, "gap": 0.4},
}


static func _rows(ip: Parts, solids: Array, w: Dictionary, r: Rect2, theme: String, used: Array, rng: RandomNumberGenerator) -> int:
	var spec: Dictionary = ROWS[theme]
	var inner := r.grow(-1.5)
	if inner.size.x < 1.2 or inner.size.y < 1.2:
		return 0
	var along_x := inner.size.x >= inner.size.y
	var a := Vector2(1, 0) if along_x else Vector2(0, 1)
	var n := Vector2(0, 1) if along_x else Vector2(1, 0)
	var length := inner.size.x if along_x else inner.size.y
	var depth := inner.size.y if along_x else inner.size.x
	var ids: Array = spec.ids
	var dep := 0.0
	for id in ids:
		dep = maxf(dep, Lib.size(id).z)
	var pair := bool(spec.pair)
	var aisle := float(spec.aisle)
	var band := dep * (2.0 if pair else 1.0)
	if band > depth:
		return 0
	var pitch := band + aisle
	var nrows := maxi(1, int((depth + aisle) / pitch))
	var span := float(nrows) * pitch - aisle
	var start := (inner.position.y if along_x else inner.position.x) + (depth - span) * 0.5
	var a0 := inner.position.x if along_x else inner.position.y
	var placed := 0
	for ri in nrows:
		var o := start + float(ri) * pitch + band * 0.5
		var faces: Array = [-1.0, 1.0] if pair else [1.0 if ri % 2 == 0 else -1.0]
		for f in faces:
			var t := rng.randf_range(0.0, 0.4)
			while t < length:
				var id: String = ids[rng.randi() % ids.size()]
				var sz := Lib.size(id)
				if t + sz.x > length:
					break
				var cross := o + (float(f) * sz.z * 0.5 if pair else 0.0)
				var al := a0 + t + sz.x * 0.5
				var p := Vector2(al, cross) if along_x else Vector2(cross, al)
				var fp := _foot(p, a, n, sz)
				if not _hit(fp, used):
					used.append(fp)
					_prop(ip, solids, w, id, p, n * float(f), true)
					placed += 1
				t += sz.x + float(spec.gap)
	return placed


## Декаль из locations/assignment_hub/decals: плоскость size_w x size_h, центр (p.u, p.v, h), лицом по m (в u, v).
## m == (0, 0) — лежит на полу. Собирается в CityParts.decals (отдельные MeshInstance3D с альфой).
static func _decal(ip: Parts, w: Dictionary, file: String, p: Vector2, h: float, m: Vector2, size_w: float, size_h: float) -> void:
	var origin := W.pt(w, p.x, p.y, h)
	var basis: Basis
	if m == Vector2.ZERO:
		basis = Basis(Vector3.RIGHT, -PI * 0.5)
	else:
		var n := _dir(w, m)
		origin += n * 0.02
		basis = Basis.looking_at(-n, Vector3.UP)
	ip.decals.append([file, Transform3D(basis, origin), Vector2(size_w, size_h)])
