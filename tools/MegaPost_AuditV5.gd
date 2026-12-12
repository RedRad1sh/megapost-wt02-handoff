extends SceneTree
## Диагностика внешнего облика MegaPost v5. Скрипт не меняет файлы или seed проекта.
## Запуск из корня импортированного проекта Godot 4
## godot --headless --path . --script res://tools/MegaPost_AuditV5.gd
## В консоль выводятся метрики плана, без стриминга, входа в игру и рендера.
## Поле candidate_same показывает новый хеш до исключений для закреплённых участков.

const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const T := preload("res://world/city/CityTower.gd")
const Parts := preload("res://world/city/CityParts.gd")
const Warren := preload("res://world/city/CityWarren.gd")
const RADIUS := 50
const START := 2
const EPS := 0.01

static func _mix32(v: int) -> int:
	var x := v & 0xffffffff
	x = ((x ^ (x >> 16)) * 0x45d9f3b) & 0xffffffff
	x = ((x ^ (x >> 16)) * 0x45d9f3b) & 0xffffffff
	return x ^ (x >> 16)

static func candidate(a: int, b: int, c: int, salt: int) -> int:
	var x := _mix32(C.SEED ^ a)
	x = _mix32(x ^ b)
	x = _mix32(x ^ c)
	return _mix32(x ^ salt) & 0x7fffffff

static func _same_volumes(a: Dictionary, b: Dictionary) -> bool:
	if a.vols.size() != b.vols.size():
		return false
	for i in a.vols.size():
		var u: Dictionary = a.vols[i]
		var v: Dictionary = b.vols[i]
		if absf(u.lo - v.lo) > EPS or absf(u.hi - v.hi) > EPS:
			return false
		var r: Rect2 = u.rect
		var s: Rect2 = v.rect
		var ra := r.position - Vector2(a.key) * C.LOT
		var rb := s.position - Vector2(b.key) * C.LOT
		if ra.distance_to(rb) > EPS or r.size.distance_to(s.size) > EPS:
			return false
	return true

static func _has_warren(key: Vector2i, side: Vector2i) -> bool:
	for w in Warren.at(key, 0):
		if w.s == side and w.get("bridge", false):
			return true
	return false

static func _ordinary(k: Vector2i) -> bool:
	return not P.is_colossus(k) and not P.lot(k).is_empty()

func _initialize() -> void:
	var metrics := {
		"seed": C.SEED, "radius": RADIUS, "coordinate_pairs": 0, "h_same": 0, "candidate_same": 0,
		"ordinary_towers": 0, "ordinary_pairs": 0, "pairs_same_base": 0,
		"districts": [0,0,0,0,0,0], "start_districts": [0,0,0,0,0,0],
		"start_urban": {}, "start_tier0": [0,0,0,0,0,0], "start_top640": 0,
		"start_ordinary": 0, "start_twins": [], "start_decks0": 0,
		"start_bridges0": 0, "start_warren_ends0": 0, "start_bridges_no_warren0": 0,
		"start_facade_near": 0, "start_facade_far": 0
	}
	var lengths: Array[float] = []
	for z in range(-RADIUS, RADIUS + 1):
		for x in range(-RADIUS, RADIUS + 1):
			var k := Vector2i(x, z)
			var first := z > 0 or (z == 0 and x > 0)
			if first:
				metrics.coordinate_pairs += 1
				metrics.h_same += int(P.h(x,z,0,8) == P.h(-x,-z,0,8))
				metrics.candidate_same += int(candidate(x,z,0,8) == candidate(-x,-z,0,8))
			if not _ordinary(k):
				continue
			var l := P.lot(k)
			var in_start := maxi(absi(x), absi(z)) <= START
			var role := T.biome(k)
			metrics.ordinary_towers += 1
			metrics.districts[role] += 1
			if first and _ordinary(-k):
				metrics.ordinary_pairs += 1
				var other := P.lot(-k)
				if (l.base as Rect2).size.distance_to((other.base as Rect2).size) <= EPS:
					metrics.pairs_same_base += 1
				if in_start and _same_volumes(l,other) and P.deck_tiers(k) == P.deck_tiers(-k):
					metrics.start_twins.append([str(k), str(-k), float(l.top)])
			if not in_start:
				continue
			metrics.start_ordinary += 1
			metrics.start_districts[role] += 1
			var urb := P.urban_biome_name(k)
			metrics.start_urban[urb] = metrics.start_urban.get(urb, 0) + 1
			metrics.start_tier0[T.biome_at(k,0)] += 1
			metrics.start_top640 += int(absf(float(l.top) - 640.0) < 0.001)
			metrics.start_decks0 += int(not P.deck(k,0).is_empty())
			for s in [P.PX,P.PZ]:
				var b := P.bridge(k,s,0)
				if b.is_empty() or maxi(absi(b.b.x),absi(b.b.y)) > START:
					continue
				metrics.start_bridges0 += 1
				lengths.append(float(b.to) - float(b.from))
				var ends := int(_has_warren(k,s)) + int(_has_warren(b.b,-s))
				metrics.start_warren_ends0 += ends
				metrics.start_bridges_no_warren0 += int(ends == 0)
			for vi in l.vols.size():
				for side in P.SIDES:
					for near in [true,false]:
						var parts := Parts.new()
						T.face(parts,k,vi + 1,l.vols[vi],side,near,l)
						metrics["start_facade_near" if near else "start_facade_far"] += parts.count()
	if not lengths.is_empty():
		lengths.sort()
		var mid := lengths.size() >> 1
		metrics["bridge_median_m"] = 0.5 * (lengths[mid] + lengths[(lengths.size() - 1) >> 1])
	print("districts / tier0 = [жилые, сортировка, архив, пневмошахта, машинный зал, монолит]")
	print("start = [-2,2] x [-2,2]. twins учитывает секции и ярусы, без окружения.")
	print("Фасадные детали подсчитаны за всю высоту. Это не число вызовов отрисовки.")
	print(JSON.stringify(metrics, "  "))
	quit()
