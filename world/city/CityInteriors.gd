extends RefCounted
## Интерьеры из патчей внутри башен v4 — бесшовно, без дверей-переходов и загрузок.
## Комната стоит в теле башни: из объёмов башни вырезается полость (визуал + коллизия),
## в фасаде у галереи — проём, от проёма до точки входа маршрута — мост-настил.
## План детерминирован и не генерирует комнату (сторону входа повторяем по RNG модуля).

const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")

## Resolve room builders with the city, before the first streamed doorway.
## id -> [Works.gd, соль RNG, |x| входа, z входа, X, Ylo, Yhi, Zlo, Zhi]  (габариты из README)
const KINDS := {
	"slit": [preload("res://world/districts/return_spurs/Works.gd"), "ReturnSlit", 2.48, 30.6, 8.0, -38.0, 41.0, -51.0, 45.0],
	"balance": [preload("res://world/districts/return_spurs/Works.gd"), "Balance", 11.35, 30.8, 25.0, -36.0, 40.0, -48.0, 48.0],
	"ribwell": [preload("res://world/districts/arched_works/Works.gd"), "Ribwell", 11.5, 18.0, 18.0, -56.0, 37.0, -29.0, 29.0],
	"relay": [preload("res://world/districts/relay_core/Works.gd"), "RelayCore", 18.8, 29.6, 33.0, -32.0, 43.0, -52.0, 52.0],
	"transfer": [preload("res://world/districts/arched_works/Works.gd"), "Transfer", 24.3, 39.0, 38.0, -43.0, 57.0, -57.0, 57.0],
}
const ORDER := ["slit", "balance", "ribwell", "relay", "transfer"]
const SKIN := 3.0        # бетон фасада между полостью и улицей
const DOOR_W := 6.0
const DOOR_H := 5.0
const MARGIN := 2.0

static var _cache: Dictionary = {}


## {} или {"id","seed","tier","side","xf","cavity":AABB,"door":AABB,"wall_pt","entry_w","y"}
static func plan(key: Vector2i) -> Dictionary:
	if not _cache.has(key):
		if _cache.size() > 20000:
			_cache.clear()
		_cache[key] = _plan(key)
	return _cache[key]


static func _plan(key: Vector2i) -> Dictionary:
	var l := P.lot(key)
	if l.is_empty() or bool(l.get("colossus", false)) or P.r(key.x, key.y, 0, 500) > C.INTERIOR_CHANCE:
		return {}
	var tiers := P.deck_tiers(key)
	if tiers.size() < 3:
		return {}
	var seed_value := int(P.h(key.x, key.y, 0, 504)) % 1000000
	var k0 := P.h(key.x, key.y, 0, 502)
	var t0 := P.h(key.x, key.y, 0, 501)
	var s0 := P.h(key.x, key.y, 0, 503)
	for ko in ORDER.size():
		for to in tiers.size() - 2:
			for so in 4:
				var info := _try(key, l, ORDER[(k0 + ko) % ORDER.size()], tiers[1 + (t0 + to) % (tiers.size() - 2)], P.SIDES[(s0 + so) % 4], seed_value)
				if not info.is_empty():
					return info
	return {}


static func _try(key: Vector2i, l: Dictionary, id: String, t: int, s: Vector2i, seed_value: int) -> Dictionary:
	if s == l.lift_side:
		return {}
	var d := P.deck(key, t)
	if d.is_empty():
		return {}
	var pos := s.x + s.y > 0
	for tt in [t - 1, t]:
		var st := P.strut(key, s, tt) if pos else P.strut(key + s, -s, tt)
		var dg := P._diag_ok(key, s, tt) if pos else P._diag_ok(key + s, -s, tt)
		if not st.is_empty() or dg:
			return {}
	var drum := P.drum(key)
	if not drum.is_empty() and drum.side == s:
		return {}
	var k: Array = KINDS[id]
	var y := float(d.y)
	var w: Rect2 = d.wall
	var n := Vector3(s.x, 0, s.y)
	var c := w.get_center()
	var wall_pt := Vector3(P._edge(w, s), y, c.y) if s.x != 0 else Vector3(c.x, y, P._edge(w, s))
	# Сторона входа модуля: первый randi_range(0,1) его генератора.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, k[1]])
	var ex: float = (-1.0 if rng.randi_range(0, 1) == 0 else 1.0) * float(k[2])
	var tunnel := float(k[8]) - float(k[3]) + SKIN
	var entry_w := wall_pt - n * tunnel
	# Комната: локальный +z = наружу (n), Entry (ex, 0, zE) -> entry_w.
	var basis := Basis.looking_at(n, Vector3.UP, true)
	var origin := entry_w - basis * Vector3(ex, 0, float(k[3]))
	var xf := Transform3D(basis, origin)
	var cav := xf * AABB(Vector3(-float(k[4]), float(k[5]), float(k[7])), Vector3(float(k[4]) * 2.0, float(k[6]) - float(k[5]), float(k[8]) - float(k[7])))
	cav = cav.grow(0.5)
	if cav.position.y < C.TOWER_BOTTOM + 30.0:
		return {}
	# Полость целиком внутри башни на всей своей высоте, с фасадом SKIN.
	var foot := Rect2(cav.position.x, cav.position.z, cav.size.x, cav.size.z).grow(SKIN - 0.6)
	var yy := cav.position.y
	while yy <= cav.end.y + 0.01:
		var r := P.rect_at(l, minf(yy, cav.end.y))
		if r.size == Vector2.ZERO or not r.encloses(foot):
			return {}
		yy += 8.0
	if P.rect_at(l, cav.end.y + SKIN).size == Vector2.ZERO:
		return {}
	var across := Vector3(absf(n.z), 0, absf(n.x)) * DOOR_W * 0.5
	var lo := Vector3(minf(wall_pt.x, entry_w.x), y, minf(wall_pt.z, entry_w.z)) - across - n.abs() * 0.5
	var hi := Vector3(maxf(wall_pt.x, entry_w.x), y + DOOR_H, maxf(wall_pt.z, entry_w.z)) + across + n.abs() * 0.5
	return {"id": id, "seed": seed_value, "tier": t, "side": s, "xf": xf, "cavity": cav,
		"door": AABB(lo, hi - lo), "wall_pt": wall_pt, "entry_w": entry_w, "y": y, "ex": ex}


const KITS := [preload("res://world/districts/relay_core/kit/Parts.gd"), preload("res://world/districts/return_spurs/kit/Parts.gd"),
	preload("res://world/districts/arched_works/kit/Parts.gd")]


static func generate(info: Dictionary) -> Node3D:
	for k in KITS:
		k.open_entry = true
	var works = KINDS[info.id][0]
	return works.generate(info.id, int(info.seed))
