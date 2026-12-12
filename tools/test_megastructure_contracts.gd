extends SceneTree
## Регрессионный пояс контрактов задач 01-05: ловит поломку плана/массы/биомов до рендера.
## Не трогает генератор — только читает CityPlan и модули паркура/фрахта/Warden.
## Godot --headless --path . --script res://tools/test_megastructure_contracts.gd

const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const Sites := preload("res://world/parkour/FacadeRouteSites.gd")
const Pipe := preload("res://world/parkour/TierPipePlan.gd")
const Freight := preload("res://world/freight/FreightSites.gd")
const Warden := preload("res://world/warden/WardenSites.gd")

const SCAN_R := 14  # тот же радиус, что в test_city_plan.gd — сравнимая выборка

var fails: Array[String] = []
var checked := 0


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	_const_contracts()
	_start_and_first_routes()
	_freight_and_warden()
	_lift_reachability()
	_gallery_geometry_sample()
	_pipe_geometry_sample()
	print("CONTRACTS checked=%d ms=%d" % [checked, Time.get_ticks_msec() - t0])
	print("CONTRACTS RESULT %s %s" % ["PASS" if fails.is_empty() else "FAIL", fails])
	quit(0 if fails.is_empty() else 1)


func check(ok: bool, label: String) -> void:
	checked += 1
	print("  %-62s %s" % [label, "PASS" if ok else "FAIL"])
	if not ok:
		fails.append(label)


## --- 1. Числовые контракты: ломаются до рендера, если кто-то подвинет константу,
## не зная о зависимости TierPipePlan/FacadeRouteSites/FreightSites/WardenSites от неё.
func _const_contracts() -> void:
	check(C.FRAME_BUDGET_USEC == 6000, "CityConfig.FRAME_BUDGET_USEC == 6000")
	check(C.STARTUP_BUDGET_USEC == 12000, "CityConfig.STARTUP_BUDGET_USEC == 12000")
	check(C.CHUNK_LOTS == 2, "CityConfig.CHUNK_LOTS == 2")
	check(C.BAND_TIERS == 4, "CityConfig.BAND_TIERS == 4")
	check(is_equal_approx(P.tier_y(5) - P.tier_y(4), 46.0), "tier step == 46.0 m (TierPipePlan требует ровно это)")
	check(is_equal_approx(Sites.WALL_OFFSET + Sites.RUN_DEPTH + Sites.FREE_LANE, 8.95), "FacadeRouteSites min deck.depth == 8.95 m")
	check(is_equal_approx(Sites.HEADROOM + 0.12, 9.02), "FacadeRouteSites верхняя граница полосы == y+9.02")
	check(is_equal_approx(Pipe.MIN_DEPTH, 11.0), "TierPipePlan.MIN_DEPTH == 11.0 m")
	check(is_equal_approx(Pipe.MAX_STAGGER, 2.15), "TierPipePlan.MAX_STAGGER == 2.15 m")
	check(is_equal_approx(Freight.MIN_DEPTH, 20.0), "FreightSites.MIN_DEPTH == 20.0 m")
	check(is_equal_approx(Freight.MIN_LENGTH, 34.0), "FreightSites.MIN_LENGTH == 34.0 m")
	check(Warden.TRIAL == Vector3i(1, 0, 1), "WardenSites.TRIAL == (1,0,1)")
	check(Pipe.FIRST == Vector3i(0, 1, 0), "TierPipePlan.FIRST == (0,1,0)")
	check(Pipe.BRIDGE_RING == Vector3i(1, 0, 1), "TierPipePlan.BRIDGE_RING == (1,0,1)")


## --- 2. Старт и первые маршруты: участок (0,0) ярус 0 — галерея + стартовый маршрут,
## трубы FIRST и BRIDGE_RING на месте.
func _start_and_first_routes() -> void:
	var start := Sites.at(Vector2i.ZERO, 0)
	check(not start.is_empty(), "FacadeRouteSites.at((0,0), tier 0) non-empty (стартовый маршрут)")
	check(start.get("variant", -1) == 0, "стартовый маршрут variant == 0 (флаг starter)")

	var first := Pipe.at(Vector2i.ZERO, 1)       # id (0,1,0) = FIRST, верхняя галерея key=(0,0) tier=1
	check(not first.is_empty(), "TierPipePlan.at((0,0), tier 1) non-empty (труба FIRST)")

	var ring := Pipe.at(Vector2i(1, 1), 0)        # id (1,0,1) = BRIDGE_RING, key=(1,1) tier=0
	check(not ring.is_empty(), "TierPipePlan.at((1,1), tier 0) non-empty (труба BRIDGE_RING)")


## --- 3. Площадки на (-1,-1) и (1,1) яруса 0 (глубина >= 20, длина >= 34), Warden TRIAL.
func _freight_and_warden() -> void:
	for lot in [Vector2i(-1, -1), Vector2i(1, 1)]:
		var site := Freight.at(lot, 0)
		check(not site.is_empty(), "FreightSites.at(%s, tier 0) non-empty" % lot)
		if not site.is_empty():
			var side: Vector2i = site.side
			var r: Rect2 = site.rect
			var depth := r.size.x if side.x != 0 else r.size.y
			var length := r.size.y if side.x != 0 else r.size.x
			check(depth >= Freight.MIN_DEPTH, "freight %s depth >= 20 (факт %.1f)" % [lot, depth])
			check(length >= Freight.MIN_LENGTH, "freight %s length >= 34 (факт %.1f)" % [lot, length])

	var trial := Warden.at(Vector2i(1, 1), 0)
	check(not trial.is_empty(), "WardenSites.at((1,1), tier 0) non-empty (Warden TRIAL)")


## --- 4. Лифты: старт и грубая достижимость соседних ярусов участка (0,0).
func _lift_reachability() -> void:
	var li := P.lift(Vector2i.ZERO, 0)
	check(not li.is_empty(), "P.lift((0,0), tier 0) non-empty (стартовый лифт)")
	var reachable := 0
	var span := 0
	for t in range(C.TIER_MIN, C.TIER_MAX + 1):
		if P.deck(Vector2i.ZERO, t).is_empty():
			continue
		span += 1
		if not P.lift(Vector2i.ZERO, t).is_empty():
			reachable += 1
	check(span > 0, "участок (0,0) имеет хотя бы одну галерею по ярусам")
	check(reachable > 0, "лифт участка (0,0) достаёт хотя бы один ярус помимо старта")
	print("  info: участок (0,0) decks=%d lift-оборудовано=%d" % [span, reachable])
	# lift_rect принимает словарь лифта (CityPlan.lift_rect(info) -> Rect2).
	if not li.is_empty():
		var lr := P.lift_rect(li)
		check(lr.has_area(), "P.lift_rect(P.lift((0,0), tier 0)) имеет положительную площадь")


## --- 5. Геометрия галерей под паркур: deck.depth >= 8.95, стена не меняется в полосе
## [y-2.20, y+9.02]. Выборка по найденным маршрутам (весь план уже сканирует test_city_plan.gd).
func _gallery_geometry_sample() -> void:
	var found := 0
	var ok_depth := true
	var ok_wall := true
	for z in range(-SCAN_R, SCAN_R + 1):
		for x in range(-SCAN_R, SCAN_R + 1):
			var key := Vector2i(x, z)
			var l := P.lot(key)
			if l.is_empty():
				continue
			for t in P.deck_tiers(key):
				var site := Sites.at(key, t)
				if site.is_empty():
					continue
				found += 1
				var deck := P.deck(key, t)
				var y := float(deck.y)
				var wall: Rect2 = deck.wall
				if float(deck.depth) < 8.95 - 0.001:
					ok_depth = false
				if P.rect_at(l, y + 9.02) != wall or P.rect_at(l, y - 2.20) != wall:
					ok_wall = false
	check(found > 0, "выборка нашла >= 1 маршрут в радиусе %d" % SCAN_R)
	check(ok_depth, "у каждого найденного маршрута deck.depth >= 8.95 м")
	check(ok_wall, "у каждого найденного маршрута стена не меняется в [y-2.20, y+9.02]")
	print("  info: маршрутов в выборке = %d" % found)


## --- 6. Геометрия труб: глубина >= 11.0 обеих галерей, |stagger| <= 2.15, полоса
## над галереей свободна (независимая перепроверка через free_on_side).
func _pipe_geometry_sample() -> void:
	var found := 0
	var ok_depth := true
	var ok_stagger := true
	var ok_clear := true
	for z in range(-SCAN_R, SCAN_R + 1):
		for x in range(-SCAN_R, SCAN_R + 1):
			var key := Vector2i(x, z)
			var l := P.lot(key)
			if l.is_empty():
				continue
			for t in P.deck_tiers(key):
				var pipe := Pipe.at(key, t)
				if pipe.is_empty():
					continue
				found += 1
				var high := P.deck(key, t)
				var low := P.deck(key, t - 1)
				if low.is_empty() or high.is_empty():
					ok_depth = false
					continue
				if minf(float(high.depth), float(low.depth)) < 11.0 - 0.001:
					ok_depth = false
				if absf(float(pipe.stagger)) > 2.15 + 0.001:
					ok_stagger = false
				var s: Vector2i = pipe.side
				var needed := float(high.depth) + maxf(float(pipe.stagger), 0.0) + 1.20 + 1.05 + 2.0
				if minf(P.free_on_side(key, s, high.y), P.free_on_side(key, s, low.y)) * 0.5 < needed - 0.001:
					ok_clear = false
	check(found > 0, "выборка нашла >= 1 трубу в радиусе %d" % SCAN_R)
	check(ok_depth, "у каждой трубы обе галереи depth >= 11.0 м")
	check(ok_stagger, "у каждой трубы |stagger| <= 2.15 м")
	check(ok_clear, "у каждой трубы соблюдён запас free_on_side со своей стороны")
	print("  info: труб в выборке = %d" % found)
