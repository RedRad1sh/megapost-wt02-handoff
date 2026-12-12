extends RefCounted
## Служебные локации Центральной почты (MegaPost Game V3: world/postal_interiors) внутри башен города.
## Логика размещения (не случайно): у каждой локации своя «роль» башни и яруса.
##   archive  — архив недоставленных: глубоко внизу (ярусы -8..-3), в широких башнях-хранилищах;
##   bureau   — бюро маршрутизации: средние ярусы (-2..3), башни с мостами (узлы маршрутов);
##   living   — жилой ярус: в жилом биоме, любые ярусы с галереей;
##   shaft    — шахта переходов: высокие ярусы (2..8), только узкие высотные башни (шахта вверх-вниз);
##   courier  — курьерская станция: верхний открытый ярус башни (балкон над городом).
## Локация — целая готовая сцена: в массе башни вырезается полость по её габариту, вход — с галереи
## через короткий проём (как у сот). Не больше одной на участок; соседние участки не повторяют тип.

const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const Tower := preload("res://world/city/CityTower.gd")
const Interiors := preload("res://world/city/CityInteriors.gd")

const SKIN := 3.0
## Габариты из InteriorData (bbox коллайдеров): x — ширина, z — глубина (вход на z≈+2, вглубь к -z), y — высота.
const SIZE := {
	"archive": {"lo": Vector3(-5.5, -0.4, -41.8), "hi": Vector3(5.5, 11.3, 2.9)},
	"bureau": {"lo": Vector3(-11.7, -0.4, -32.3), "hi": Vector3(11.7, 12.0, 2.0)},
	"living": {"lo": Vector3(-2.8, -0.4, -28.1), "hi": Vector3(2.8, 6.0, 2.0)},
	"shaft": {"lo": Vector3(-5.5, -1.3, -49.3), "hi": Vector3(49.1, 4.0, 3.9)},
	"courier": {"lo": Vector3(-10.3, -0.7, -24.5), "hi": Vector3(5.6, 13.7, 3.5)},
}
const CHANCE := 0.14
const ORDER := ["archive", "bureau", "living", "shaft", "courier"]

static var _cache: Dictionary = {}



static func plan(key: Vector2i) -> Dictionary:
	if not _cache.has(key):
		if _cache.size() > 20000:
			_cache.clear()
		_cache[key] = _plan(key)
	return _cache[key]


## Подходит ли участок под роль локации (детерминировано, без RNG).
static func _role_ok(id: String, key: Vector2i, l: Dictionary, t: int) -> bool:
	var r: Rect2 = P.rect_at(l, P.tier_y(t))
	var span := minf(r.size.x, r.size.y)
	match id:
		"archive":
			return t <= -3 and span >= 60.0
		"bureau":
			return t >= -2 and t <= 3 and not P.bridges_at(key, t).is_empty()
		"living":
			return Tower.biome(key) == 0
		"shaft":
			return t >= 2 and float(l.top) > 1400.0
		"courier":
			var tiers := P.deck_tiers(key)
			return not tiers.is_empty() and t == tiers[-1]
	return false


static func _plan(key: Vector2i) -> Dictionary:
	var l := P.lot(key)
	if l.is_empty() or bool(l.get("colossus", false)) or P.r(key.x, key.y, 0, 900) > CHANCE:
		return {}
	var id: String = ORDER[P.h(key.x, key.y, 0, 901) % ORDER.size()]
	# Соседи не повторяют тип (иначе два одинаковых бюро рядом).
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if (dx != 0 or dz != 0) and _peek_id(key + Vector2i(dx, dz)) == id:
				return {}
	var inside := Interiors.plan(key)
	var tiers := P.deck_tiers(key)
	var t0 := P.h(key.x, key.y, 0, 902)
	for ti in tiers.size():
		var t: int = tiers[(t0 + ti) % tiers.size()]
		if not _role_ok(id, key, l, t):
			continue
		var s0 := P.h(key.x, key.y, t, 903)
		for si in 4:
			var s: Vector2i = P.SIDES[(s0 + si) % 4]
			var w := _try(id, key, l, t, s, inside)
			if not w.is_empty():
				return w
	return {}


## Тип локации участка без полной проверки (для правила «соседи не повторяют»).
static func _peek_id(key: Vector2i) -> String:
	var l := P.lot(key)
	if l.is_empty() or bool(l.get("colossus", false)) or P.r(key.x, key.y, 0, 900) > CHANCE:
		return ""
	return ORDER[P.h(key.x, key.y, 0, 901) % ORDER.size()]


static func _try(id: String, key: Vector2i, l: Dictionary, t: int, s: Vector2i, inside: Dictionary) -> Dictionary:
	if s == l.lift_side:
		return {}
	var dr := P.drum(key)
	if not dr.is_empty() and dr.side == s:
		return {}
	var d := P.deck(key, t)
	if d.is_empty():
		return {}
	var y := float(d.y)
	var sz: Dictionary = SIZE[id]
	var lo: Vector3 = sz.lo
	var hi: Vector3 = sz.hi
	for band in P.side_clear(key, s):
		if band.x < y + hi.y + 2.0 and band.y > y + lo.y - 1.0:
			return {}
	var wall: Rect2 = d.wall
	for yy in [y + 0.2, y + hi.y * 0.5, y + hi.y + SKIN]:
		if P.rect_at(l, yy) != wall:
			return {}
	# Сцена: вход на локальном z≈+2 смотрит наружу (по нормали n), вглубь — по -z. Вход у грани с отступом 2 м.
	var n := Vector3(s.x, 0, s.y)
	var face := P._edge(wall, s)
	var c := wall.get_center()
	var along_z := s.x != 0
	var depth := wall.size.x if along_z else wall.size.y
	if (hi.z - lo.z) + SKIN * 2.0 > depth:
		return {}
	# Локальная x сцены смотрит вдоль грани: знак зависит от стороны (basis = looking_at(n) повёрнутый на PI).
	var bx := Basis.looking_at(n, Vector3.UP).rotated(Vector3.UP, PI).x
	var ax := bx.z if along_z else bx.x                 # +1 или -1: локальный +x вдоль мировой оси грани
	var xa := minf(lo.x * ax, hi.x * ax)
	var xb := maxf(lo.x * ax, hi.x * ax)
	var span_lo := (wall.position.y if along_z else wall.position.x) + SKIN - xa
	var span_hi := (wall.end.y if along_z else wall.end.x) - SKIN - xb
	if span_hi < span_lo:
		return {}
	var u := lerpf(span_lo, span_hi, P.r(key.x, key.y, t, 904))
	var entry := Vector3(face, y, u) if along_z else Vector3(u, y, face)
	var origin := entry - n * 2.4
	var basis := Basis.looking_at(n, Vector3.UP).rotated(Vector3.UP, PI)   # локальный -z -> внутрь башни, +z (вход) -> наружу
	var xf := Transform3D(basis, origin)
	var cav := (xf * AABB(lo, hi - lo)).grow(0.6)
	# Проверка «внутри тела башни»: глубинная часть (без передних 3 м у входа — там сам фасад).
	var deep := (xf * AABB(lo, Vector3(hi.x - lo.x, hi.y - lo.y, minf(hi.z - 1.0, 1.4) - lo.z))).grow(0.6)
	var foot := Rect2(deep.position.x, deep.position.z, deep.size.x, deep.size.z)
	var inner := wall.grow(-SKIN)
	# Вдоль нормали грань фасада — сама граница стены: расширяем «inner» к фасаду на SKIN.
	if s.x > 0:
		inner = inner.grow_side(SIDE_RIGHT, SKIN)
	elif s.x < 0:
		inner = inner.grow_side(SIDE_LEFT, SKIN)
	elif s.y > 0:
		inner = inner.grow_side(SIDE_BOTTOM, SKIN)
	else:
		inner = inner.grow_side(SIDE_TOP, SKIN)
	if not inner.encloses(foot):
		if OS.has_environment("POSTAL_DEBUG"):
			print("ENCFAIL %s s=%s inner=%s foot=%s" % [id, s, inner, foot])
		return {}
	if not inside.is_empty() and ((inside.cavity as AABB).intersects(cav) or (inside.door as AABB).intersects(cav)):
		return {}
	# Проём от грани до входа сцены: 3 x 3.2 м.
	var mouth_lo := entry - n * 1.3
	var across := Vector3(absf(n.z), 0, absf(n.x)) * 1.2
	var a := Vector3(minf(entry.x, mouth_lo.x), y, minf(entry.z, mouth_lo.z)) - across - n.abs() * 0.4
	var b := Vector3(maxf(entry.x, mouth_lo.x), y + 2.9, maxf(entry.z, mouth_lo.z)) + across + n.abs() * 0.4
	return {"id": id, "key": key, "t": t, "s": s, "n": n, "y": y, "xf": xf, "cavity": cav, "mouth": AABB(a, b - a),
		"entry": entry, "wall_pt": entry}


static func cavities(key: Vector2i) -> Array[AABB]:
	var out: Array[AABB] = []
	var w := plan(key)
	if not w.is_empty():
		out.append(w.cavity)
		out.append(w.mouth)
	return out


static func at(key: Vector2i, t: int) -> Dictionary:
	var w := plan(key)
	return w if not w.is_empty() and int(w.t) == t else {}
