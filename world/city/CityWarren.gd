extends RefCounted
## Жилые «соты» внутри башен (как в Blame!): у галереи в фасаде — двухэтажная выемка с вложенным балконом,
## в глубине выемки — дверь в мини-лабиринт комнат (сетка ячеек CELL, комнаты 1–2 ячейки) с обстановкой
## из PropLib. Мосты, приходящие на сторону, упираются прямо в выемку — переход кончается проходом.
## Геометрия комнат строится в проходимом слое (WarrenBuild), полость вырезается из массы башни.

const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const Tower := preload("res://world/city/CityTower.gd")
const Interiors := preload("res://world/city/CityInteriors.gd")

const CELL := 6.0
const H := 4.4            # высота комнат
const SKIN := 3.0         # бетон между полостью и соседней гранью
const CHANCE := 0.34
const CHANCE_RES := 0.62
## Доля участков с залом ASSIGNMENT HUB (scene_manifest.json -> city_embed.chance), не жилой биом.
const HUB_CHANCE := 0.12
const HUB_W := Vector2(24.0, 34.0)
const HUB_D := Vector2(16.0, 24.0)
const HUB_H := Vector2(7.5, 9.5)

static var _cache: Dictionary = {}


static func plan(key: Vector2i) -> Array:
	if not _cache.has(key):
		if _cache.size() > 20000:
			_cache.clear()
		_cache[key] = _plan(key)
	return _cache[key]


static func at(key: Vector2i, t: int) -> Array:
	var out := []
	for w in plan(key):
		if int(w.t) == t:
			out.append(w)
	return out


## Вырезы в массе: выемки всегда (силуэт), комнаты — только near (вблизи нужен проход и коллизия).
static func cavities(key: Vector2i, near: bool) -> Array[AABB]:
	var out: Array[AABB] = []
	for w in plan(key):
		out.append(w.niche)
		if near:
			out.append(w.rooms)
			if w.has("tunnel"):
				out.append(w.tunnel)
	return out


## Точка в системе выемки: u — вдоль грани (абсолютная координата), v — вглубь от фасада, h — от пола галереи.
static func pt(w: Dictionary, u: float, v: float, h: float) -> Vector3:
	var s: Vector2i = w.s
	var f := float(w.face)
	var y := float(w.y)
	if s.x != 0:
		return Vector3(f - float(s.x) * v, y + h, u)
	return Vector3(u, y + h, f - float(s.y) * v)


static func box(w: Dictionary, u0: float, u1: float, v0: float, v1: float, h0: float, h1: float) -> AABB:
	var a := pt(w, u0, v0, h0)
	var b := pt(w, u1, v1, h1)
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	return AABB(lo, hi - lo)


## Порог сот на ярусе умножается на CityTower.cavity_scale(key, t): плотность полостей —
## признак слоя плотности (ядро заселено плотно, пневмо/монолитный верх и дно пусты).
## Salt 700 не меняется: раскладка тех же ярусов та же, меняется только вероятность.
static func _plan(key: Vector2i) -> Array:
	var out := []
	var l := P.lot(key)
	if l.is_empty() or bool(l.get("colossus", false)):
		return out
	var res := Tower.biome(key) == 0
	var inside := Interiors.plan(key)
	for t in P.deck_tiers(key):
		var p := (CHANCE_RES if res else CHANCE) * Tower.cavity_scale(key, t)
		if P.r(key.x, key.y, t, 700) > p:
			continue
		var d := P.deck(key, t)
		# Стороны, куда приходит мост, — первыми.
		var order: Array = []
		for pair in P.bridges_at(key, t):
			if not order.has(pair[0]):
				order.append(pair[0])
		var s0 := P.h(key.x, key.y, t, 701)
		for i in 4:
			var s: Vector2i = P.SIDES[(s0 + i) % 4]
			if not order.has(s):
				order.append(s)
		var made := 0
		if not res and P.r(key.x, key.y, 0, 760) < HUB_CHANCE and not _has_hub(out):
			for s in order:
				var hw := _try_hub(key, l, t, s, d, inside, out)
				if not hw.is_empty():
					out.append(hw)
					made = 1
					break
		for s in order:
			if made >= (2 if res else 1):
				break
			var w := _try(key, l, t, s, d, inside, out, res)
			if not w.is_empty():
				out.append(w)
				made += 1
	return out


static func _try(key: Vector2i, l: Dictionary, t: int, s: Vector2i, d: Dictionary, inside: Dictionary, taken: Array, res: bool) -> Dictionary:
	if s == l.lift_side:
		return {}
	var dr := P.drum(key)
	if not dr.is_empty() and dr.side == s:
		return {}
	var y := float(d.y)
	var salt := t * 8 + P.SIDES.find(s)
	var nh := lerpf(9.5, 13.0, P.r(key.x, key.y, salt, 710))
	for band in P.side_clear(key, s):
		if band.x < y + nh + 2.0 and band.y > y + 0.5:
			return {}
	var wall: Rect2 = d.wall
	# Грань без уступов на высоте выемки.
	for yy in [y + 0.2, y + nh * 0.5, y + nh + SKIN]:
		if P.rect_at(l, yy) != wall:
			return {}
	var along_z := s.x != 0
	var lo := (wall.position.y if along_z else wall.position.x) + SKIN + 3.0
	var hi := (wall.end.y if along_z else wall.end.x) - SKIN - 3.0
	var bridge := {}
	for pair in P.bridges_at(key, t):
		if pair[0] == s:
			bridge = pair[1]
	var cu: float
	var nw: float
	if not bridge.is_empty():
		cu = float(bridge.lateral)
		nw = float(bridge.width) + lerpf(3.0, 6.0, P.r(key.x, key.y, salt, 711))
	else:
		nw = lerpf(9.0, 16.0, P.r(key.x, key.y, salt, 711))
		cu = lerpf(lo + nw * 0.5, hi - nw * 0.5, P.r(key.x, key.y, salt, 712))
	if cu - nw * 0.5 < lo or cu + nw * 0.5 > hi:
		return {}
	var wc := 2 + P.h(key.x, key.y, salt, 713) % 4
	var dc := 2 + P.h(key.x, key.y, salt, 714) % 3
	if res:
		wc = 2
		dc = 2 + P.h(key.x, key.y, salt, 714) % 4
	var rw := float(wc) * CELL
	var rd := float(dc) * CELL
	var nd := lerpf(5.5, 8.5, P.r(key.x, key.y, salt, 715))
	var ru0 := INF
	var c0 := P.h(key.x, key.y, salt, 716) % wc
	if res:
		ru0 = cu - rw * 0.5
		if ru0 < lo or ru0 + rw > hi:
			return {}
		c0 = -1
	for ci in (0 if c0 < 0 else wc):
		var col := (c0 + ci) % wc
		var cand := cu - (float(col) + 0.5) * CELL
		if cand >= lo and cand + rw <= hi:
			ru0 = cand
			break
	if ru0 == INF:
		return {}
	var w := {"key": key, "t": t, "s": s, "n": Vector3(s.x, 0, s.y), "along_z": along_z, "face": P._edge(wall, s), "y": y,
		"cu": cu, "nw": nw, "nd": nd, "nh": nh, "ru0": ru0, "rw": rw, "rd": rd, "wc": wc, "dc": dc,
		"seed": P.h(key.x, key.y, salt, 717), "res": res, "bridge": not bridge.is_empty()}
	w["niche"] = box(w, cu - nw * 0.5, cu + nw * 0.5, -1.0, nd, -0.3, nh)
	w["rooms"] = box(w, ru0, ru0 + rw, nd - 0.01, nd + rd, -0.3, H + 0.3)
	# Комнаты целиком в теле башни, с бетоном SKIN до соседних граней.
	var rr: AABB = w.rooms
	if not wall.grow(-SKIN).encloses(Rect2(rr.position.x, rr.position.z, rr.size.x, rr.size.z)):
		return {}
	var both: AABB = (w.niche as AABB).merge(rr).grow(3.0)
	if not inside.is_empty() and ((inside.cavity as AABB).intersects(both) or (inside.door as AABB).intersects(both)):
		return {}
	for o in taken:
		if (o.niche as AABB).merge(o.rooms).intersects(both):
			return {}
	return w



static func _has_hub(arr: Array) -> bool:
	for w in arr:
		if String(w.get("kind", "")) == "hub":
			return true
	return false


## Зал хаба: выемка у галереи как у сот, за ней зал w x d x h в теле башни; туннель вглубь — вдоль грани
## (в сторону, где больше бетона), на полу зала.
static func _try_hub(key: Vector2i, l: Dictionary, t: int, s: Vector2i, d: Dictionary, inside: Dictionary, taken: Array) -> Dictionary:
	if s == l.lift_side:
		return {}
	var dr := P.drum(key)
	if not dr.is_empty() and dr.side == s:
		return {}
	var y := float(d.y)
	var salt := t * 8 + P.SIDES.find(s) + 900
	var hw := lerpf(HUB_W.x, HUB_W.y, P.r(key.x, key.y, salt, 761))
	var hd := lerpf(HUB_D.x, HUB_D.y, P.r(key.x, key.y, salt, 762))
	var hh := lerpf(HUB_H.x, HUB_H.y, P.r(key.x, key.y, salt, 763))
	var nh := maxf(hh + 1.0, 9.5)
	for band in P.side_clear(key, s):
		if band.x < y + nh + 3.0 and band.y > y + 0.5:
			return {}
	var wall: Rect2 = d.wall
	for yy in [y + 0.2, y + hh * 0.5, y + hh + SKIN]:
		if P.rect_at(l, yy) != wall:
			return {}
	var along_z := s.x != 0
	var lo := (wall.position.y if along_z else wall.position.x) + SKIN + 3.0
	var hi := (wall.end.y if along_z else wall.end.x) - SKIN - 3.0
	if hi - lo < hw + 2.0:
		return {}
	var bridge := {}
	for pair in P.bridges_at(key, t):
		if pair[0] == s:
			bridge = pair[1]
	var nw := 6.0
	var cu: float
	if not bridge.is_empty():
		cu = clampf(float(bridge.lateral), lo + hw * 0.5, hi - hw * 0.5)
		if absf(cu - float(bridge.lateral)) > 0.5:
			return {}
	else:
		cu = lerpf(lo + hw * 0.5, hi - hw * 0.5, P.r(key.x, key.y, salt, 764))
	var nd := 4.0
	var w := {"key": key, "t": t, "s": s, "n": Vector3(s.x, 0, s.y), "along_z": along_z, "face": P._edge(wall, s), "y": y,
		"cu": cu, "nw": nw, "nd": nd, "nh": nh, "ru0": cu - hw * 0.5, "rw": hw, "rd": hd, "wc": 0, "dc": 0, "hh": hh,
		"seed": P.h(key.x, key.y, salt, 765), "res": false, "bridge": not bridge.is_empty(), "kind": "hub"}
	w["niche"] = box(w, cu - nw * 0.5, cu + nw * 0.5, -1.0, nd, -0.3, nh)
	w["rooms"] = box(w, cu - hw * 0.5, cu + hw * 0.5, nd - 0.01, nd + hd, -0.3, hh + 0.3)
	var right := P.r(key.x, key.y, salt, 766) < 0.5
	var tw := lerpf(5.0, 6.5, P.r(key.x, key.y, salt, 767))
	var tv := nd + hd * lerpf(0.45, 0.65, P.r(key.x, key.y, salt, 768))
	w["t_right"] = right
	w["t_w"] = tw
	w["t_v"] = tv
	var tu := cu + hw * 0.5 if right else cu - hw * 0.5
	var tu_end := tu + (17.0 if right else -17.0)
	w["tunnel"] = box(w, minf(tu, tu_end) - 0.5, maxf(tu, tu_end) + 0.5, tv - tw * 0.5 - 0.6, tv + tw * 0.5 + 0.6, -3.2, tw * 1.1)
	var tt: AABB = w.tunnel
	if not wall.grow(-SKIN).encloses(Rect2(tt.position.x, tt.position.z, tt.size.x, tt.size.z)):
		return {}
	var rr: AABB = w.rooms
	if not wall.grow(-SKIN).encloses(Rect2(rr.position.x, rr.position.z, rr.size.x, rr.size.z)):
		return {}
	var both: AABB = (w.niche as AABB).merge(rr).grow(3.0)
	if not inside.is_empty() and ((inside.cavity as AABB).intersects(both) or (inside.door as AABB).intersects(both)):
		return {}
	for o in taken:
		if (o.niche as AABB).merge(o.rooms).intersects(both):
			return {}
	return w
