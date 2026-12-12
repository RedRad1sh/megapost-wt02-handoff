extends RefCounted
## Жилые пристройки (самострой). Вместо ровных рядов — разрозненные бетонные коробки-«гнёзда»,
## прилепленные к башне у галереи: разные размеры, этажность, поворот на 0–7°, сдвиг от стены,
## навесы, стоят на консолях и подкосах. Каждое гнездо — кластер 1–4 «хижин» вплотную и друг на друге.
## Дверь у каждой хижины открывается на галерею/мостки (ResidentialDoor из старого форка, мебель).
## План детерминирован; геометрия — ShackBuild. Всё в near-массе (коллизия — DetailCollision + явные боксы).

const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const Tower := preload("res://world/city/CityTower.gd")
const Interiors := preload("res://world/city/CityInteriors.gd")

const H := 3.0
const RES_BIOME := 0
const DOOR_COLORS := [Color(0.24, 0.36, 0.28), Color(0.43, 0.22, 0.16), Color(0.20, 0.29, 0.40), Color(0.48, 0.39, 0.21), Color(0.32, 0.30, 0.28)]

static var _cache: Dictionary = {}


static func is_residential(key: Vector2i) -> bool:
	return Tower.biome(key) == RES_BIOME


## Гнёзда на ярусе t участка key: [{"key","t","s","n","along_z","face","y","huts":[...],"bounds":AABB}].
## Хижина: {"c": Vector3 (центр низа), "w","d","h","yaw","door_u" (-1..1 вдоль фасада),"win","lit","stilt","level"}.
static func nests(key: Vector2i, t: int) -> Array:
	var k := Vector3i(key.x, key.y, t)
	if not _cache.has(k):
		if _cache.size() > 40000:
			_cache.clear()
		_cache[k] = _nests(key, t)
	return _cache[k]


## Самострой на галереях высоток отключён: жильё уходит внутрь зданий (CityWarren). Трущобы — только на дне.
const GALLERY_SHACKS := false


static func _nests(key: Vector2i, t: int) -> Array:
	var out := []
	if not GALLERY_SHACKS:
		return out
	var l := P.lot(key)
	if l.is_empty() or bool(l.get("colossus", false)):
		return out
	var d := P.deck(key, t)
	if d.is_empty() or float(d.depth) < 8.0:
		return out
	var res := is_residential(key)
	var y := float(d.y)
	var w: Rect2 = d.wall
	if P.rect_at(l, y + 9.0) != w:
		return out
	var inside := Interiors.plan(key)
	for s in P.SIDES:
		if s == l.lift_side or s == -(l.lift_side as Vector2i):
			continue
		var si := P.SIDES.find(s)
		if P.r(key.x, key.y, t * 4 + si, 600) > (0.85 if res else 0.07):
			continue
		var blocked := false
		for band in P.side_clear(key, s):
			if band.x < y + 9.0 and band.y > y - 1.0:
				blocked = true
		for band in P.side_clear(key, s):
			if band.x < y + 26.0 and band.y > y + 9.0 and res:
				blocked = true
		var drum := P.drum(key)
		if blocked or (not drum.is_empty() and drum.side == s):
			continue
		var along_z := s.x != 0
		var face := P._edge(w, s)
		var lo := (w.position.y if along_z else w.position.x) + 8.0
		var hi := (w.end.y if along_z else w.end.x) - 8.0
		# Свободные интервалы стороны (мосты/площадка этого яруса — мимо).
		var gaps: Array = P.gallery_gaps(key, t)[s]
		var free: Array[Vector2] = P.subtract_bands(Vector2(lo, hi), _grow(gaps, 4.0))
		# 1–4 гнезда со случайными промежутками; гнездо 5–16 м.
		var count := 1 + P.h(key.x, key.y, t * 4 + si, 601) % (4 if res else 2)
		var salt := t * 64 + si * 16
		for ni in count:
			var len := lerpf(5.0, 16.0, P.r(key.x, key.y, salt + ni, 602))
			var iv := _pick(free, len, P.r(key.x, key.y, salt + ni, 603))
			if iv.x == INF:
				continue
			free = _cut_free(free, Vector2(iv.x - 2.5, iv.y + 2.5))
			var nest := _nest(key, t, s, along_z, face, y, float(d.depth), iv, salt + ni * 3, res)
			if inside.is_empty() or not ((inside.cavity as AABB).grow(2.0).intersects(nest.bounds) or (inside.door as AABB).grow(2.0).intersects(nest.bounds)):
				out.append(nest)
	return out


static func _nest(key: Vector2i, t: int, s: Vector2i, along_z: bool, face: float, y: float, depth: float, iv: Vector2, salt: int, res: bool) -> Dictionary:
	var n := Vector3(s.x, 0, s.y)
	var huts := []
	var u := iv.x
	var i := 0
	var bounds := AABB()
	# Нижний ряд: хижины прилеплены к стене башни, глубина 3–5.5 м — заходят на галерею не дальше половины.
	while iv.y - u >= 3.4 and i < 5:
		var w := minf(lerpf(3.4, 6.2, P.r(key.x, key.y, salt * 8 + i, 610)), iv.y - u)
		var dd := minf(lerpf(2.8, 6.5, pow(P.r(key.x, key.y, salt * 8 + i, 611), 0.6)), maxf(depth * 0.6, 5.0))
		var hh := lerpf(2.6, 4.6, P.r(key.x, key.y, salt * 8 + i, 612))
		if P.r(key.x, key.y, salt * 8 + i, 634) < 0.3 and dd > 3.4 and w > 3.4:
			var sw := w
			w = minf(dd, iv.y - u)
			dd = minf(sw, depth * 0.55)
		var off := lerpf(0.0, 2.6, P.r(key.x, key.y, salt * 8 + i, 630))
		var lift := lerpf(0.0, 0.9, P.r(key.x, key.y, salt * 8 + i, 632)) if P.r(key.x, key.y, salt * 8 + i, 633) < 0.3 else 0.0
		var hut := _hut(key, salt * 8 + i, along_z, face, n, u + w * 0.5, dd * 0.5 + 0.05 + off, y + lift, w, dd, hh, 0)
		hut["plinth"] = lift
		huts.append(hut)
		u += w + (0.0 if P.r(key.x, key.y, salt * 8 + i, 613) < 0.4 else lerpf(0.8, 3.0, P.r(key.x, key.y, salt * 8 + i, 614)))
		i += 1
	# Надстройки: 0–2 хижины этажом выше, сдвинуты и иначе развёрнуты, иногда нависают над галереей.
	# Тип гнезда: 0 — низкое (1–2 яруса), 1 — «стопка» (растёт вверх по стене до 4–6 ярусов).
	var tall := res and P.r(key.x, key.y, salt, 636) < 0.45
	var ups := 0 if huts.is_empty() else (P.h(key.x, key.y, salt, 615) % 4 + (4 if tall else 0) if res else P.h(key.x, key.y, salt, 615) % 2)
	for k in ups:
		var base: Dictionary = huts[-1] if tall and k >= 2 else huts[P.h(key.x, key.y, salt + k, 616) % huts.size()]
		var w := lerpf(3.2, 5.4, P.r(key.x, key.y, salt * 8 + 20 + k, 610))
		var over := lerpf(-0.6, 2.2, P.r(key.x, key.y, salt * 8 + 20 + k, 617))
		var dd := clampf(float(base.d) + over * (0.4 if tall else 1.0), 2.8, depth * 0.55 + 2.5)
		var uu := float(base.u) + lerpf(-1.2, 1.2, P.r(key.x, key.y, salt * 8 + 20 + k, 618))
		var hut := _hut(key, salt * 8 + 20 + k, along_z, face, n, uu, dd * 0.5 + 0.05, float((base.c as Vector3).y) + float(base.h) + 0.25, w, dd, lerpf(2.5, 3.4, P.r(key.x, key.y, salt * 8 + 20 + k, 635)), int(base.level) + 1)
		hut["stilt"] = dd > float(base.d) + 0.5
		huts.append(hut)
	for h in huts:
		var hb: AABB = h.aabb
		bounds = hb if bounds.size == Vector3.ZERO else bounds.merge(hb)
	return {"key": key, "t": t, "s": s, "n": n, "along_z": along_z, "face": face, "y": y, "huts": huts, "bounds": bounds,
		"tint": (P.lot(key).tint as Color), "awning": P.r(key.x, key.y, salt, 619) < 0.6, "res": res}


## Хижина: центр низа c (на галерее/на крыше соседа), повёрнута на yaw вокруг вертикали.
static func _hut(key: Vector2i, salt: int, along_z: bool, face: float, n: Vector3, u: float, v: float, y: float, w: float, d: float, h: float, level: int) -> Dictionary:
	var f := face + (n.x + n.z) * v
	var c := Vector3(f, y, u) if along_z else Vector3(u, y, f)
	var yaw := deg_to_rad(lerpf(-18.0, 18.0, P.r(key.x, key.y, salt, 620)))
	var ab := AABB(c - Vector3(maxf(w, d), 0, maxf(w, d)) * 0.6, Vector3(maxf(w, d) * 1.2, h + 0.6, maxf(w, d) * 1.2))
	return {"c": c, "u": u, "w": w, "d": d, "h": h, "yaw": yaw, "level": level, "aabb": ab,
		"door_u": lerpf(-0.6, 0.6, P.r(key.x, key.y, salt, 622)) if w > 3.8 else 0.0,
		"win": P.r(key.x, key.y, salt, 623) < 0.75 and w > 3.6, "lit": P.r(key.x, key.y, salt, 624) < 0.35,
		"stilt": false, "seed": int(P.h(key.x, key.y, salt, 625)), "rot": P.r(key.x, key.y, salt, 626),
		"kind": P.h(key.x, key.y, salt, 627) % 3}


static func _grow(gaps: Array, m: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for g in gaps:
		out.append(Vector2(g.x - m, g.y + m))
	return out


static func _pick(free: Array[Vector2], len: float, r: float) -> Vector2:
	var fits: Array[Vector2] = []
	for iv in free:
		if iv.y - iv.x >= len:
			fits.append(iv)
	if fits.is_empty():
		return Vector2(INF, INF)
	var iv: Vector2 = fits[int(r * fits.size()) % fits.size()]
	var a := lerpf(iv.x, iv.y - len, fposmod(r * 7.31, 1.0))
	return Vector2(a, a + len)


static func _cut_free(free: Array[Vector2], cut: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for iv in free:
		out.append_array(P.subtract_bands(iv, [cut]))
	return out


static func _taken(_out: Array, _s: Vector2i) -> Array[Vector2]:
	return []


## Пристройки стоят на галерее — тело башни не вырезается.
static func cavities(_key: Vector2i) -> Array[AABB]:
	return []


## Галерейные лампы не мешают пристройкам — оставляем.
static func has_row(_key: Vector2i, _t: int, _s: Vector2i) -> bool:
	return false


## Для QA-меток: [центр, подпись] гнёзд участка.
static func markers(key: Vector2i) -> Array:
	var out := []
	for wr in load("res://world/city/CityWarren.gd").plan(key):
		out.append([(wr.niche as AABB).get_center(), "соты %dx%d%s" % [wr.wc, wr.dc, " · мост" if wr.bridge else ""]])
	for t in P.deck_tiers(key):
		for ns in nests(key, t):
			out.append([(ns.bounds as AABB).get_center(), "самострой · %d хиж." % (ns.huts as Array).size()])
	return out
