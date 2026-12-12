extends RefCounted
## План города v4: чистые функции от (SEED, координаты участка, ярус). Кэш только ускоряет.
## Каждая вещь принадлежит ровно одному участку: башня, её галереи и площадки — своему,
## мост и распорка между A и A+s (s = +X или +Z) — участку A. Поэтому геометрия не дублируется.

const C := preload("res://world/city/CityConfig.gd")
const Giga := preload("res://world/city/CityGiga.gd")
const PX := Vector2i(1, 0)
const PZ := Vector2i(0, 1)
const SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const TINTS: Array[Color] = [Color("#8a8b88"), Color("#7b7f84"), Color("#90897d"), Color("#6f7378"), Color("#858279")]
## Городской биом участка: обычный город / трущобы / гетто.
## Это отдельное низкочастотное поле, не structural biome башни из CityTower.
const UB_CITY := 0
const UB_SLUM := 1
const UB_GHETTO := 2
const URBAN_BIOME_NAMES := ["city", "slum", "ghetto"]
## Целевые доли карты живут в CityConfig (URBAN_TARGET_*); здесь — длина перехода в участках.
const URBAN_TRANSITION_LOTS := 6.0
## Расстояние от стены до центра кабины лифта (кабина 4.6 м по глубине).
const LIFT_OFFSET := 3.0

static var _lots: Dictionary = {}
static var _decks: Dictionary = {}


static func _mix32(v: int) -> int:
	var x := v & 0xffffffff
	x = ((x ^ (x >> 16)) * 0x45d9f3b) & 0xffffffff
	x = ((x ^ (x >> 16)) * 0x45d9f3b) & 0xffffffff
	return x ^ (x >> 16)


static func h5(a: int, b: int, c: int, salt: int) -> int:
	var x := _mix32(C.SEED ^ a)
	x = _mix32(x ^ b)
	x = _mix32(x ^ c)
	return _mix32(x ^ salt) & 0x7fffffff


static func h(a: int, b: int, c: int, salt: int) -> int:
	if C.LAYOUT_VERSION >= 5 and not C.PINNED_LOTS.has(Vector2i(a,b)):
		return h5(a,b,c,salt)
	var x := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791) ^ (salt * 2654435761) ^ C.SEED
	x = ((x ^ (x >> 16)) * 0x45d9f3b) & 0xffffffff
	x = ((x ^ (x >> 16)) * 0x45d9f3b) & 0xffffffff
	return (x ^ (x >> 16)) & 0x7fffffff


static func r(a: int, b: int, c: int, salt: int) -> float:
	return float(h(a, b, c, salt) % 1000003) / 1000003.0


static func _smooth01(v: float) -> float:
	v = clampf(v, 0.0, 1.0)
	return v * v * (3.0 - 2.0 * v)


static func _hash01(ix: int, iz: int, salt: int) -> float:
	return r(ix, iz, 0, salt)


static func _value_noise(x: float, z: float, cell: float, salt: int) -> float:
	var fx := x / cell
	var fz := z / cell
	var ix := floori(fx)
	var iz := floori(fz)
	var tx := _smooth01(fx - float(ix))
	var tz := _smooth01(fz - float(iz))
	var a := _hash01(ix, iz, salt)
	var b := _hash01(ix + 1, iz, salt)
	var c := _hash01(ix, iz + 1, salt)
	var d := _hash01(ix + 1, iz + 1, salt)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


static func _field_wave(key: Vector2i, salt: int, ax: float, az: float, bx: float, bz: float) -> float:
	var x := float(key.x)
	var z := float(key.y)
	var phase_a := TAU * r(salt, 0, 0, 911)
	var phase_b := TAU * r(salt, 0, 0, 912)
	var a := sin(x * ax + z * az + phase_a)
	var b := sin(x * bx - z * bz + phase_b)
	var n0 := _value_noise(x, z, 7.5, salt + 31) * 2.0 - 1.0
	var n1 := _value_noise(x + 37.0, z - 19.0, 13.0, salt + 53) * 2.0 - 1.0
	return a * 0.42 + b * 0.30 + n0 * 0.20 + n1 * 0.08


static func _urban_quantile(raw: float) -> float:
	# Логистическая аппроксимация нормального CDF (коэффициент 1.702).
	# Переводит сырое поле в примерно равномерный квантиль, чтобы пороги означали доли карты.
	return 1.0 / (1.0 + exp(-1.702 * raw / C.URBAN_FIELD_SIGMA))


static func _urban_city_guard(key: Vector2i) -> float:
	# Стартовый блок: раньше был жёсткий обрыв на границе SAFE_RADIUS, теперь плавное растворение.
	var ds := float(maxi(absi(key.x), absi(key.y)) - C.SAFE_RADIUS)
	var guard := 1.0 if ds <= 0.0 else clampf(1.0 - ds / C.URBAN_SAFE_FADE, 0.0, 1.0)
	if guard >= 1.0:
		return 1.0

	# Закреплённые точки регрессий и их ближайшие соседи остаются обычным городом:
	# веса (1,0,0) дают ровно дободиомные пороги и fill, то есть прежнюю геометрию вокруг точки.
	for p: Vector2i in C.PINNED_LOTS:
		var dp := float(maxi(absi(key.x - p.x), absi(key.y - p.y)) - C.URBAN_PIN_HALO)
		if dp <= 0.0:
			return 1.0
		guard = maxf(guard, clampf(1.0 - dp / C.URBAN_PIN_FADE, 0.0, 1.0))
	return guard


static func urban_biome(key: Vector2i) -> Vector3:
	if _urban_biome_cache.has(key):
		var cached: Vector3 = _urban_biome_cache[key]
		return cached

	var value := _urban_biome_uncached(key)
	_urban_biome_cache[key] = value
	return value


static func _urban_biome_uncached(key: Vector2i) -> Vector3:
	# Поле 1: распад (ухоженный город -> дно). Поле 2: регулярность (самострой -> одинаковые блоки).
	var decay := _urban_quantile(_field_wave(key, 2100, 0.13, 0.07, 0.05, 0.16))
	var order := _urban_quantile(_field_wave(key, 2300, 0.08, -0.14, 0.06, 0.12))

	# Рваность границы прежней амплитуды, но внутри квантиля — не ломает непрерывность перехода.
	decay = clampf(decay + (_value_noise(float(key.x), float(key.y), 3.5, 2400) - 0.5) * 0.08, 0.0, 1.0)

	var w_decay := smoothstep(C.URBAN_T_DECAY - C.URBAN_BLEND, C.URBAN_T_DECAY + C.URBAN_BLEND, decay)
	var w_ghetto := w_decay * smoothstep(C.URBAN_T_ORDER - C.URBAN_BLEND, C.URBAN_T_ORDER + C.URBAN_BLEND, order)
	var w := Vector3(1.0 - w_decay, w_decay - w_ghetto, w_ghetto)

	var guard := _urban_city_guard(key)
	if guard > 0.0:
		w = w.lerp(Vector3(1.0, 0.0, 0.0), guard)
	return w


static func urban_biome_name(key: Vector2i) -> String:
	var w := urban_biome(key)
	if w.y >= w.x and w.y >= w.z:
		return URBAN_BIOME_NAMES[UB_SLUM]
	if w.z >= w.x and w.z >= w.y:
		return URBAN_BIOME_NAMES[UB_GHETTO]
	return URBAN_BIOME_NAMES[UB_CITY]


static func urban_biome_strength(key: Vector2i, id: int) -> float:
	var w := urban_biome(key)
	match id:
		UB_SLUM:
			return w.y
		UB_GHETTO:
			return w.z
		_:
			return w.x


## Смешивает тройку параметров [city, slum, ghetto] по весам биома.
## Для чистого города возвращает сам элемент city, без арифметики: геометрия бит-в-бит прежняя.
static func _ub_mix(w: Vector3, v: Array) -> float:
	if w.y <= 0.0 and w.z <= 0.0:
		return float(v[0])
	return float(w.x) * float(v[0]) + float(w.y) * float(v[1]) + float(w.z) * float(v[2])


## Подгонка отступов под минимальный размер секции для slum-силуэта.
## 1) консоли заранее обрезаются до max_grow (ровно то, что потом сделал бы intersection(mono)),
##    поэтому сумма по оси считается по фактическим значениям, а не по сырым;
## 2) по каждой оси отдельно: size + pos + s * neg >= min_side, s в [0, 1].
## Решение существует всегда: предыдущая секция >= min_side и pos >= 0, значит s = 0 уже проходит.
static func _fit_negative_grow_to_min(rect: Rect2, grow: Array, min_side: float, max_grow: float) -> Array:
	var out := []
	for g in grow:
		out.append(minf(float(g), max_grow))
	# Небольшой запас, чтобы проверка >= 28.0 после lerp/умножения не упала на 27.99999.
	var target := min_side + 0.01

	for axis in 2:
		var a := axis          # 0 -> x (стороны 0 и 2), 1 -> y (стороны 1 и 3)
		var b := axis + 2
		var size := rect.size.x if axis == 0 else rect.size.y
		var pos := maxf(float(out[a]), 0.0) + maxf(float(out[b]), 0.0)
		var neg := minf(float(out[a]), 0.0) + minf(float(out[b]), 0.0)
		if neg >= 0.0 or size + pos + neg >= target:
			continue
		var s := clampf((size + pos - target) / -neg, 0.0, 1.0)
		if float(out[a]) < 0.0:
			out[a] = float(out[a]) * s
		if float(out[b]) < 0.0:
			out[b] = float(out[b]) * s

	return out


static func tier_y(t: int) -> float:
	return C.TIER0_Y + float(t) * C.TIER_STEP


static func tier_of(y: float) -> int:
	return roundi((y - C.TIER0_Y) / C.TIER_STEP)


static func _mid_snap(y: float) -> float:
	var t := floori((y - C.TIER0_Y) / C.TIER_STEP)
	return C.TIER0_Y + (float(t) + 0.5) * C.TIER_STEP


static func lot_of(pos: Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x / C.LOT), roundi(pos.z / C.LOT))


# ---------------------------------------------------------------- страты

## Низкочастотный шум класса участка в [0,1]. Чистая функция от (SEED, key).
static func _class_noise(key: Vector2i) -> float:
	var x := float(key.x) / C.CLASS_NOISE_PERIOD_A
	var z := float(key.y) / C.CLASS_NOISE_PERIOD_B
	var n := sin(x * 1.37 + z * 0.73 + 1.1) + sin(x * 0.41 - z * 1.19 + 0.3) + 0.6 * sin(x * 2.71 + z * 2.03 + 2.2)
	# в [-2.6, 2.6] -> нормируем
	var u := clampf(n * 0.1923 + 0.5, 0.0, 1.0)
	# подмешиваем детерминированный хэш (пятна разной формы)
	return clampf(u * 0.7 + r(key.x, key.y, 0, 340) * 0.3, 0.0, 1.0)


## Класс участка (CORE/MID/UPPER/ZENITH). SAFE_RADIUS и start — всегда CORE.
static func _class_of(key: Vector2i) -> int:
	if _is_safe(key):
		return C.CLASS_CORE
	var u := _class_noise(key)
	if u <= C.CLASS_T_CORE:
		return C.CLASS_CORE
	if u <= C.CLASS_T_MID:
		return C.CLASS_MID
	if u <= C.CLASS_T_UPPER:
		return C.CLASS_UPPER
	return C.CLASS_ZENITH


static func _class_fill(cls: int) -> float:
	match cls:
		C.CLASS_CORE:
			return C.STRATUM_FILL_CORE
		C.CLASS_MID:
			return C.STRATUM_FILL_MID
		C.CLASS_UPPER:
			return C.STRATUM_FILL_UPPER
		_:
			return C.STRATUM_FILL_ZENITH


static func _class_top_range(cls: int) -> Vector2:
	match cls:
		C.CLASS_CORE:
			return Vector2(C.CORE_TOP_LO, C.CORE_TOP_HI)
		C.CLASS_MID:
			return Vector2(C.MID_TOP_LO, C.MID_TOP_HI)
		C.CLASS_UPPER:
			return Vector2(C.UPPER_TOP_LO, C.UPPER_TOP_HI)
		_:
			return Vector2(C.ZENITH_TOP_LO, C.ZENITH_TOP_HI)


static func _fuse_chance_for_class(cls: int) -> float:
	match cls:
		C.CLASS_CORE:
			return C.FUSE_CHANCE_CORE
		C.CLASS_MID:
			return C.FUSE_CHANCE_MID
		C.CLASS_UPPER:
			return C.FUSE_CHANCE_UPPER
		_:
			return 0.0


## Центр участка — чистая функция, без обращения к lot() (не вызывает рекурсию).
static func _center_of(key: Vector2i) -> Vector2:
	return Vector2(
		float(key.x) * C.LOT + (r(key.x, key.y, 0, 2) * 2.0 - 1.0) * C.LOT_JITTER,
		float(key.y) * C.LOT + (r(key.x, key.y, 0, 3) * 2.0 - 1.0) * C.LOT_JITTER)


## Пустой ли участок (до постройки vols). Чистая функция, без lot().
static func _lot_empty(key: Vector2i) -> bool:
	# Стартовый блок никогда не пустеет.
	if maxi(absi(key.x), absi(key.y)) <= C.SAFE_RADIUS:
		return false

	# Гигаструктуры и колоссы всегда занимают свои участки.
	if Giga.is_site(key) or is_colossus(key):
		return false

	var x := float(key.x)
	var z := float(key.y)
	var canyon := sin(x * 0.31 + z * 0.17 + 1.3) + sin(x * 0.11 - z * 0.43 + 0.7)

	# Кольцо вокруг колосса остаётся безусловно пустым во всех биомах.
	if near_colossus(key):
		return true

	var urban := urban_biome(key)
	var slum_w := urban.y
	var ghetto_w := urban.z

	# В трущобах основная волна чаще раскрывает участок в каньон.
	# В гетто тот же рельеф чаще застраивается почти до пика волны.
	var canyon_limit := (
		C.URBAN_CANYON_BASE
		+ C.URBAN_SLUM_CANYON_SHIFT * slum_w
		+ C.URBAN_GHETTO_CANYON_SHIFT * ghetto_w
	)
	if canyon > canyon_limit:
		return true

	var cls := _class_of(key)

	# Широкие каньоны остаются свойством MID/UPPER/ZENITH, но их вероятность
	# плавно зависит от городского биома, без жёсткой границы районов.
	var wide := sin(x * 0.09 + z * 0.13 + 2.7)
	if wide > 0.92 and cls >= C.CLASS_MID:
		var wide_mul := (
			urban.x * C.URBAN_CITY_WIDE_MUL
			+ slum_w * C.URBAN_SLUM_WIDE_MUL
			+ ghetto_w * C.URBAN_GHETTO_WIDE_MUL
		)
		var wide_chance := clampf(C.CANYON_WIDE_CHANCE * wide_mul, 0.0, 1.0)
		if r(key.x, key.y, 0, 345) < wide_chance:
			return true

	# Страта по-прежнему задаёт основную вертикальную плотность.
	# Биом только смещает шанс заполнения внутри этой страты.
	var fill := _class_fill(cls)
	fill += C.URBAN_SLUM_FILL_SHIFT * slum_w
	fill += C.URBAN_GHETTO_FILL_SHIFT * ghetto_w
	fill = clampf(fill, C.URBAN_FILL_MIN, C.URBAN_FILL_MAX)

	return r(key.x, key.y, 0, 1) > fill


## Участок из стартового блока (или с зашитыми точками регрессий): там всё остаётся ровно как проверено.
static func _is_safe(key: Vector2i) -> bool:
	if maxi(absi(key.x), absi(key.y)) <= C.SAFE_RADIUS:
		return true
	return C.PINNED_LOTS.has(key)


## Слияние с соседом по стороне s (s — {+X, +Z}). Чистая функция.
## Владелец пары — key (сторона +X/+Z); из key+s запрашиваем через -s от соседа -> тот же бросок.
static func _fuse_on(key: Vector2i, s: Vector2i) -> bool:
	if s.x + s.y <= 0:
		return _fuse_on(key + s, -s)
	if _lot_empty(key) or _lot_empty(key + s):
		return false
	# giga/колоссы не сливаются — у них своя масса
	if Giga.is_site(key) or Giga.is_site(key + s):
		return false
	if is_colossus(key) or is_colossus(key + s):
		return false
	# Стартовый блок не сливается ни с кем — иначе половина каньона уедет в плиту.
	if _is_safe(key) or _is_safe(key + s):
		return false
	var axis := 0 if s.x != 0 else 1
	# Слияние только в бездне: выше проходимого слоя каньон нужен целиком.
	return r(key.x, key.y, axis, 351) < C.FUSE_CHANCE_ABYSS


## Диапазон высот, где действует слияние со стороной s (возвращает Vector2(lo, hi)).
## Для разделения низ сливается / верх расходится: ниже FUSE_TOP, выше — только по классу.
static func _fuse_band(key: Vector2i, s: Vector2i) -> Vector2:
	if not _fuse_on(key, s):
		return Vector2.ZERO
	if s.x + s.y <= 0:
		return _fuse_band(key + s, -s)
	return Vector2(C.TOWER_BOTTOM, _fuse_top())


## Верх сросшейся плиты: ниже самой нижней конструкции проходимого слоя
## (распорка/магистраль яруса TIER_MIN-1), иначе слияние съедает каньон.
static func _fuse_top() -> float:
	return tier_y(C.TIER_MIN - 1) - C.FUSE_CLEAR


## Низ мега-капа: выше самого верхнего яруса, чтобы кап не трогал галереи и мосты.
static func _cap_floor() -> float:
	return tier_y(C.TIER_MAX) + C.MEGACAP_CLEAR


## Вершина участка по старой формуле (для SAFE_RADIUS).
static func _legacy_top(key: Vector2i) -> float:
	var roll := r(key.x, key.y, 0, 6)
	var top: float
	if roll < C.SPIRE_CHANCE:
		top = lerpf(1600.0, 2800.0, r(key.x, key.y, 0, 7))
	elif C.LAYOUT_VERSION >= 5 and not C.PINNED_LOTS.has(key) and roll < C.SPIRE_CHANCE + 0.14:
		top = lerpf(900.0, 1020.0, r(key.x, key.y, 0, 7))
	else:
		top = lerpf(380.0, 900.0, r(key.x, key.y, 0, 7))
	# старт-блок не ниже 640 (на этой высоте проверен старт-роут); закреплённые участки — как в базе
	if maxi(absi(key.x), absi(key.y)) <= C.SAFE_RADIUS:
		if C.LAYOUT_VERSION >= 5 and not C.PINNED_LOTS.has(key) and top < 640.0:
			top = lerpf(642.0, 817.0, r(key.x,key.y,0,8501))
		else:
			top = maxf(top, 640.0)
	return top


## Базовый рект участка — чистая функция, без lot() (не вызывает рекурсию).
static func _base_rect(key: Vector2i) -> Rect2:
	var center := _center_of(key)
	var half := Vector2(
		lerpf(C.HALF_MIN, C.HALF_MAX, r(key.x, key.y, 0, 4)),
		lerpf(C.HALF_MIN, C.HALF_MAX, r(key.x, key.y, 0, 5)))
	return Rect2(center - half, half * 2.0)


## На сколько секцию можно расширить в сторону s, не задев соседа (0 — нельзя).
static func _cap_room(key: Vector2i, s: Vector2i, rect: Rect2) -> float:
	var nb := key + s
	if Giga.is_site(nb) or is_colossus(nb):
		return 0.0
	if _lot_empty(nb):
		return INF
	var edge := _edge(rect, s)
	var c1 := _center_of(key)
	var c2 := _center_of(nb)
	var mid := (c1.x + c2.x) * 0.5 if s.x != 0 else (c1.y + c2.y) * 0.5
	var nb_edge := _edge(_base_rect(nb).grow(6.0), -s)
	if s.x + s.y > 0:
		return maxf(0.0, minf(mid - C.PLATE_GAP * 0.5, nb_edge - C.PLATE_GAP) - edge)
	return maxf(0.0, edge - maxf(mid + C.PLATE_GAP * 0.5, nb_edge + C.PLATE_GAP))


## Край участка в сторону s, доведённый до середины между центрами при слиянии.
## Возвращает смещение (положительное — рост наружу, отрицательное — отступ).
static func _fuse_edge_grow(key: Vector2i, s: Vector2i, base: Rect2) -> float:
	if not _fuse_on(key, s):
		return 0.0
	var c1 := _center_of(key)
	var c2 := _center_of(key + s)
	var mid: float
	var edge: float
	if s.x != 0:
		mid = (c1.x + c2.x) * 0.5
		edge = base.end.x if s.x > 0 else base.position.x
		return (mid - edge) if s.x > 0 else (edge - mid)
	mid = (c1.y + c2.y) * 0.5
	edge = base.end.y if s.y > 0 else base.position.y
	return (mid - edge) if s.y > 0 else (edge - mid)


# ---------------------------------------------------------------- участок

static func lot(key: Vector2i) -> Dictionary:
	var out := _raw_lot(key)
	# Тон считается только здесь: district_tint зовёт _district, а тот — геометрию соседей.
	# Внутри плана все обращения идут через _raw_lot, иначе расчёт тона уходит в рекурсию.
	if not out.is_empty() and not out.has("tint"):
		out["tint"] = district_tint(key).lerp(TINTS[h(key.x, key.y, 0, 11) % TINTS.size()], 0.5)
	return out


static func _raw_lot(key: Vector2i) -> Dictionary:
	if _lots.has(key):
		return _lots[key]
	if _lots.size() > 40000:
		_district_cache.clear()
		_urban_biome_cache.clear()
		_lots.clear()
		_decks.clear()
	var out := _make_lot(key)
	_lots[key] = out
	return out


static func _make_lot(key: Vector2i) -> Dictionary:
	var safe := _is_safe(key)
	if Giga.is_site(key):
		return Giga.plan(key)
	if is_colossus(key):
		return _make_colossus(key)
	# новый пустой тест: каньоны + класс-плотность + кольцо колосса
	if _lot_empty(key):
		return {}

	var cls := _class_of(key)
	var center := _center_of(key)
	# базовые полуразмеры (не зависят от класса — объём даёт мерж/кап)
	var base := _base_rect(key)
	if Giga.blocks(base.grow(12.0)):
		return {}

	# Биом нужен и для высоты, и для силуэта секций — читаем здесь, снимаем из кэша единожды.
	var ub := urban_biome(key)

	var top := _legacy_top(key) if safe else lerpf(_class_top_range(cls).x, _class_top_range(cls).y, r(key.x, key.y, 0, 7))
	# safe-участки: _legacy_top() не трогаем (стартовый маршрут, pin-ореол, контракты).
	if not safe:
		top *= _ub_mix(ub, C.URBAN_TOP_MUL)

	# мерж с соседями в бездне: рект растёт до середины между центрами
	var fuse_grow := [0.0, 0.0, 0.0, 0.0]  # +X, -X, +Z, -Z
	fuse_grow[0] = maxf(0.0, _fuse_edge_grow(key, PX, base))
	fuse_grow[2] = maxf(0.0, _fuse_edge_grow(key, PZ, base))
	fuse_grow[1] = maxf(0.0, _fuse_edge_grow(key, -PX, base))  # зеркально у соседа
	fuse_grow[3] = maxf(0.0, _fuse_edge_grow(key, -PZ, base))
	var fused := base.grow_individual(fuse_grow[1], fuse_grow[3], fuse_grow[0], fuse_grow[2])
	# слияние живёт только ниже проходимого слоя; выше — обычная башня с каньонами.
	# В SAFE_RADIUS слияния нет: старт-блок остаётся ровно таким, каким проверен.
	var fuse_hi := -INF
	if not safe and fused != base and not Giga.blocks(fused.grow(2.0)):
		fuse_hi = _fuse_top()

	# стек секций (Almeida contract/expand). Индексы секций не сдвигаются — от них зависят броски.
	var vols: Array[Dictionary] = []
	var count := 3 + h(key.x, key.y, 0, 8) % 4
	var cuts: Array[float] = [C.TOWER_BOTTOM]
	var first := lerpf(60.0, minf(top * 0.45, 420.0), r(key.x, key.y, 0, 9))
	for i in count - 1:
		var f := float(i) / float(maxi(1, count - 2))
		var y := _mid_snap(lerpf(first, top - 40.0, f * (0.8 + 0.2 * r(key.x, key.y, i, 14))))
		if y > cuts[-1] + 40.0 and y < top - 30.0:
			cuts.append(y)
	cuts.append(top)
	# Трущобы чуть уже (стеснённые дворы): shrink по 3 м на сторону.
	# Гетто остаётся на base — соседские lote уже примыкают, grow > 0 вызовет пересечение.
	var rect := base
	if not safe:
		var base_adj := _ub_mix(ub, C.URBAN_BASE_GROW)
		if base_adj < -0.5:
			var candidate := base.grow(base_adj)
			if candidate.size.x >= 28.0 and candidate.size.y >= 28.0:
				rect = candidate
	# ub уже объявлен выше — строку var ub := urban_biome(key) удали.
	var p_grow := _ub_mix(ub, C.URBAN_SEC_GROW_P)
	var p_keep_end := _ub_mix(ub, C.URBAN_SEC_KEEP_END)
	var cut_lo := _ub_mix(ub, C.URBAN_SEC_CUT_LO)
	var cut_hi := _ub_mix(ub, C.URBAN_SEC_CUT_HI)
	for i in cuts.size() - 1:
		if i > 0:
			var grow := []
			for side in 4:
				var roll2 := r(key.x, key.y, i * 4 + side, 15)
				var span := rect.size.x if side % 2 == 0 else rect.size.y
				# Соли 15/16 и индексы i * 4 + side не тронуты: меняются только пороги и глубина.
				if roll2 < p_grow:
					grow.append(lerpf(3.0, 6.0, r(key.x, key.y, i * 4 + side, 16)))
				elif roll2 < p_keep_end:
					grow.append(0.0)
				else:
					grow.append(-span * lerpf(cut_lo, cut_hi, r(key.x, key.y, i * 4 + side, 16)))
			# Монотонный инвариант 4b/4c без изменений.
			var mono := rect.grow(C.MONO_GROW)
			var next := rect.grow_individual(grow[0], grow[1], grow[2], grow[3]).intersection(mono)

			# В трущобах глубокие отступы часто упираются в минимальный размер секции.
			# Вместо отказа всей секции применяем максимально допустимый отступ.
			if (next.size.x < 28.0 or next.size.y < 28.0) and ub.y > ub.x and ub.y >= ub.z:
				var fitted := _fit_negative_grow_to_min(rect, grow, 28.0, C.MONO_GROW)
				next = rect.grow_individual(fitted[0], fitted[1], fitted[2], fitted[3]).intersection(mono)

			if next.size.x >= 28.0 and next.size.y >= 28.0:
				rect = next
		vols.append({"rect": rect, "lo": cuts[i], "hi": cuts[i + 1]})

	# сросшаяся плита в бездне: расщепляем первую секцию, не сдвигая индексы остальных
	if fuse_hi > -INF:
		var v0: Dictionary = vols[0]
		var lo0 := float(v0.lo)
		var hi0 := float(v0.hi)
		if fuse_hi >= hi0 - 20.0:
			vols[0] = {"rect": fused, "lo": lo0, "hi": hi0}
		elif fuse_hi > lo0 + 60.0:
			vols[0] = {"rect": fused, "lo": lo0, "hi": fuse_hi}
			vols.insert(1, {"rect": v0.rect, "lo": fuse_hi, "hi": hi0})

	# мега-кап: секции выше проходимого слоя расширяются в плиту (не в соседа)
	var megacap := false
	if cls == C.CLASS_UPPER and r(key.x, key.y, 0, 360) < C.MEGACAP_CHANCE_UPPER:
		megacap = true
	elif cls == C.CLASS_ZENITH and r(key.x, key.y, 0, 360) < C.MEGACAP_CHANCE_ZENITH:
		megacap = true
	if megacap:
		var cap_floor := _cap_floor()
		var cap_sides: Array[Vector2i] = [-PX, -PZ, PX, PZ]

		# Только верхняя секция выше cap_floor получает кап.
		# Все секции ниже остаются как есть — монотонный стек не ломается.
		var top_vi := -1
		for vi in vols.size():
			if float((vols[vi] as Dictionary).lo) >= cap_floor:
				top_vi = vi

		if top_vi >= 0:
			var v: Dictionary = vols[top_vi]
			var r0: Rect2 = v.rect
			# Единый монотонный инвариант: кап не шире предыдущей секции
			# более чем на тот же допуск, что и органический стек.
			var mono_limit: Rect2
			var new_cap := C.LAYOUT_VERSION >= 5 and not C.PINNED_LOTS.has(key)
			if top_vi > 0 and not new_cap:
				mono_limit = (vols[top_vi - 1].rect as Rect2).grow(C.MONO_GROW)
			else:
				mono_limit = r0.grow(C.MEGACAP_GROW_HI)
			# По каждой стороне: сколько кап может вырасти не выйдя за mono_limit.
			var mono_limits := [
				maxf(0.0, r0.position.x - mono_limit.position.x),   # -PX
				maxf(0.0, r0.position.y - mono_limit.position.y),   # -PZ
				maxf(0.0, mono_limit.end.x - r0.end.x),              # +PX
				maxf(0.0, mono_limit.end.y - r0.end.y),              # +PZ
			]
			var grow_cap := [0.0, 0.0, 0.0, 0.0]
			for side_i in 4:
				var want := lerpf(C.MEGACAP_GROW_LO, C.MEGACAP_GROW_HI,
					r(key.x, key.y, top_vi * 4 + side_i, 361))
				var room := _cap_room(key, cap_sides[side_i], r0)
				if new_cap:
					# Смещённая плита. Ограничиваем выход в соседний лот и оставляем зазор под рёбра.
					var side := cap_sides[side_i]
					var origin_axis := float(key.x if side.x != 0 else key.y) * C.LOT
					var boundary := C.LOT * 0.5 - 12.0 - (_edge(r0, side) - origin_axis) * float(side.x + side.y)
					room = maxf(0.0, minf(boundary, room - 8.0))
					if side_i != h5(key.x,key.y,top_vi,7550) % 4:
						want *= 0.28
				grow_cap[side_i] = minf(minf(want, room), mono_limits[side_i])
			var cap := r0.grow_individual(grow_cap[0], grow_cap[1], grow_cap[2], grow_cap[3])
			if cap.size.x >= 28.0 and cap.size.y >= 28.0 and not Giga.blocks(cap.grow(2.0)):
				vols[top_vi] = {"rect": cap, "lo": v.lo, "hi": v.hi}

	return {
		"key": key, "center": center, "top": top, "vols": vols, "base": base,
		"lift_side": SIDES[h(key.x, key.y, 0, 12) % 4],
		"lift_shift": (r(key.x, key.y, 0, 13) * 2.0 - 1.0) * 0.55,
	}


## Калибровочный винт жилого района: доля district 0 должна держаться около старой
## доли биома 0 (~1/6 участков), иначе поплывут CityResidential, CityPostal living
## и число узлов. Крути по выводу test_city_v4 (см. отчёт).
const LIVING_GATE := 0.45

## Структурный район столба (вместо пятен 3x3): роль башни по её массе и высоте.
## 0 соты (жилой узел), 1 сортировка/бюро, 2 архив, 3 пневмо/шахта, 4 машинный зал,
## 5 монолит. Чистая функция от (SEED, участок): только статика самого CityPlan.
static var _district_cache: Dictionary = {}

## Поле городских биомов дорогое, но полностью детерминировано по ключу участка.
## Один Vector3 на участок переиспользуется планом, мостами, массой и дном.
static var _urban_biome_cache: Dictionary = {}


static func _district(key: Vector2i) -> int:
	if _district_cache.has(key):
		return _district_cache[key]
	var out := _district_calc(key)
	_district_cache[key] = out
	return out


static func _district_calc(key: Vector2i) -> int:
	var l := _raw_lot(key)
	if l.is_empty():
		return 5
	if is_colossus(key):
		return 5                                   # колоссы: глухие монолиты
	var tiers := deck_tiers(key)
	var top := float(l.top)
	var base: Rect2 = l.get("base", l.vols[0].rect)
	var min_span := minf(base.size.x, base.size.y)
	if top > 1400.0:
		# Пневматика определяется пропорциями верхнего ствола. В основании минимум 72 м.
		if C.FACADE_V5:
			var a := rect_at(l, top * 0.70).size
			var b := rect_at(l, top * 0.91).size
			var slender := maxf(minf(a.x,a.y), minf(b.x,b.y))
			if slender < 66.0 or (slender < 92.0 and top > 22.0 * slender):
				return 3
		return 5
	# Порог 100 м, а не 60: базы башен 60–140 м, при 60 м сюда попадали почти все и архив съедал жилой район.
	if not tiers.is_empty() and int(tiers.min()) <= -3 and min_span >= 100.0:
		return 2                                   # глубокие широкие столбы: архивные хранилища
	var core := false
	for t in tiers:
		if t >= -2 and t <= 1:
			core = true
			break
	if core:
		var node := not drum(key).is_empty() or not bridges_at(key, 0).is_empty()
		if node and r(key.x, key.y, 0, 206) < LIVING_GATE:
			return 0                               # обитаемые узлы ядра: соты
		return 1                                   # прочее ядро: сортировка/бюро
	return 4                                       # средний пояс без ядра: машинные залы

## Тон бетона района вторичен: индекс тот же, что у структурного района.
## Поверх ложится городской биом (патч 1): только тон, масса и связи не меняются.
static func district_tint(key: Vector2i) -> Color:
	const TONES := [Color("#8a8582"), Color("#8c8274"), Color("#7d8285"), Color("#7a807a"), Color("#857a70"), Color("#76787a")]
	var base: Color = TONES[_district(key)]
	var w := urban_biome(key)

	# Биом должен читаться силуэтом, но лёгкий тон помогает увидеть поле уже в первом безопасном патче.
	var city_tint := base.lightened(0.03)
	var slum_tint := base.darkened(0.18).lerp(Color("#3f3b35"), 0.28)
	var ghetto_tint := base.darkened(0.05).lerp(Color("#6b6760"), 0.18)

	return city_tint * w.x + slum_tint * w.y + ghetto_tint * w.z


## Высотные связи от участка key к высоким соседям по +X/+Z (у пары один владелец).
## Каждая: {"y", "axis", "from", "to", "lat", "w", "d"}. Сечения башен на высоте y проверены.
static func high_links(key: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var a := _raw_lot(key)
	if a.is_empty() or a.has("giga") or float(a.top) < C.HIGH_LINK_MIN + 150.0:
		return out
	for s: Vector2i in [PX, PZ]:
		var si := 0 if s.x != 0 else 1
		for k in range(1, 5):
			var b := _raw_lot(key + s * k)
			if b.has("giga"):
				break
			if b.is_empty() or float(b.top) < C.HIGH_LINK_MIN + 150.0:
				continue
			# Промежуточные участки не должны быть высотками: связь прошла бы сквозь них.
			var blocked := false
			for j in range(1, k):
				var m := _raw_lot(key + s * j)
				if not m.is_empty() and float(m.top) > C.HIGH_LINK_MIN:
					blocked = true
			if blocked:
				break
			var n := 1 + h(key.x, key.y, k * 2 + si, 400) % 3
			for i in n:
				var salt := i * 8 + k * 2 + si
				var y := lerpf(C.HIGH_LINK_MIN, minf(float(a.top), float(b.top)) - 120.0, r(key.x, key.y, salt, 401))
				var ra := rect_at(a, y)
				var rb := rect_at(b, y)
				if ra.size == Vector2.ZERO or rb.size == Vector2.ZERO:
					continue
				var lo := maxf(ra.position.y, rb.position.y) if si == 0 else maxf(ra.position.x, rb.position.x)
				var hi := minf(ra.end.y, rb.end.y) if si == 0 else minf(ra.end.x, rb.end.x)
				var w := lerpf(14.0, 30.0, r(key.x, key.y, salt, 402))
				if hi - lo < w + 10.0 or _edge(rb, -s) - _edge(ra, s) < 12.0:
					continue
				out.append({"y": y, "axis": si, "from": _edge(ra, s), "to": _edge(rb, -s), "w": w,
					"d": w * lerpf(1.2, 2.2, r(key.x, key.y, salt, 403)),
					"lat": lerpf(lo + w * 0.5 + 5.0, hi - w * 0.5 - 5.0, r(key.x, key.y, salt, 404))})
			break
	return out


## Полосы высот на грани s участка key, занятые креплениями к фасаду: распорки, наклонные подпорки,
## магистрали труб, кабели, подкосы площадок, высотные балки. Рельеф фасада туда не ставится.
static func side_clear(key: Vector2i, s: Vector2i) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var own := s.x + s.y > 0
	var k := key if own else key + s
	var d := s if own else -s
	for t in range(C.TIER_MIN - 1, C.TIER_MAX + 1):
		var st := strut(k, d, t)
		if not st.is_empty():
			var y := float(st.y)
			var th := float(st.thick)
			var rise := float(st.get("rise", 0.0))
			out.append(Vector2(minf(y, y + rise) - th * 1.1 - 2.0, maxf(y, y + rise) + th * 1.1 + 3.0))
		var tr := trunk(k, d, t)
		if not tr.is_empty():
			var ty := float(tr.y)
			var rr := float(tr.radius) * 1.3 + 2.0
			out.append(Vector2(ty - rr - 1.5, ty + rr))
		# Кабели между башнями: y = ярус + 40, провис до ~5 м.
		if _cable_on(k, d, t):
			out.append(Vector2(tier_y(t) + 30.0, tier_y(t) + 42.0))
		var p := platform(key, t)
		if not p.is_empty() and p.side == s:
			out.append(Vector2(tier_y(t) - 21.0, tier_y(t)))
	# Высотные балки: свои (по +X/+Z) и чужие, приходящие на эту грань.
	var axis := 0 if s.x != 0 else 1
	if own:
		for lk in high_links(key):
			if int(lk.axis) == axis:
				out.append(Vector2(float(lk.y) - float(lk.d) * 0.85 - 8.0, float(lk.y) + float(lk.d) * 0.75))
	else:
		for j in range(1, 5):
			for lk in high_links(key + s * j):
				if int(lk.axis) == axis:
					out.append(Vector2(float(lk.y) - float(lk.d) * 0.85 - 8.0, float(lk.y) + float(lk.d) * 0.75))
	return out


## Есть ли кабельный пучок с участка k на k + d на ярусе t (повторяет условие CityBuild._cables).
static func _cable_on(k: Vector2i, d: Vector2i, t: int) -> bool:
	if t < C.TIER_MIN or t > C.TIER_MAX or _raw_lot(k + d).is_empty() or _raw_lot(k).is_empty():
		return false
	return r(k.x, k.y, t * 2 + (0 if d.x != 0 else 1), 60) <= 0.18


## [from, to] минус набор полос -> оставшиеся интервалы по возрастанию.
static func subtract_bands(whole: Vector2, bands: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = [whole]
	for b in bands:
		var next: Array[Vector2] = []
		for iv in out:
			if b.y <= iv.x or b.x >= iv.y:
				next.append(iv)
				continue
			if b.x > iv.x:
				next.append(Vector2(iv.x, b.x))
			if b.y < iv.y:
				next.append(Vector2(b.y, iv.y))
		out = next
	return out


static func is_colossus(key: Vector2i) -> bool:
	if Giga.is_site(key):
		return true
	if posmod(key.x, 3) != 0 or posmod(key.y, 3) != 0:
		return false
	if maxi(absi(key.x), absi(key.y)) <= C.SAFE_RADIUS + 2:
		return false
	if Giga.blocks(Rect2(Vector2(key) * C.LOT - Vector2(150, 150), Vector2(300, 300))):
		return false
	return r(key.x, key.y, 0, 80) < C.COLOSSUS_CHANCE


static func near_colossus(key: Vector2i) -> bool:
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if (dx != 0 or dz != 0) and is_colossus(key + Vector2i(dx, dz)):
				return true
	return false


static func _make_colossus(key: Vector2i) -> Dictionary:
	var center := Vector2(key) * C.LOT
	var half := Vector2(lerpf(118.0, 148.0, r(key.x, key.y, 0, 81)), lerpf(118.0, 148.0, r(key.x, key.y, 0, 82)))
	var base := Rect2(center - half, half * 2.0)
	var top := C.COLOSSUS_TOP
	var s1 := _mid_snap(lerpf(-200.0, 300.0, r(key.x, key.y, 0, 83)))
	var vols: Array[Dictionary] = [
		{"rect": base, "lo": C.TOWER_BOTTOM, "hi": s1},
		{"rect": _inset(base, key, 84), "lo": s1, "hi": top},
	]
	return {
		"key": key, "center": center, "top": top, "vols": vols, "colossus": true,
		"tint": Color("#6a6c6c"),
		"lift_side": SIDES[h(key.x, key.y, 0, 12) % 4],
		"lift_shift": (r(key.x, key.y, 0, 13) * 2.0 - 1.0) * 0.55,
	}


static func _inset(rect: Rect2, key: Vector2i, salt: int) -> Rect2:
	var m := minf(rect.size.x, rect.size.y)
	var a: Array[float] = []
	for i in 4:
		a.append(lerpf(3.0, m * 0.18, r(key.x, key.y, i, salt)))
	return Rect2(rect.position + Vector2(a[0], a[1]), rect.size - Vector2(a[0] + a[2], a[1] + a[3]))


## Сечение башни на высоте y (пустой Rect2 выше крыши).
static func rect_at(l: Dictionary, y: float) -> Rect2:
	if l.is_empty():
		return Rect2()
	for v: Dictionary in l.vols:
		if y >= float(v.lo) and y < float(v.hi):
			return v.rect
	return Rect2()


static func _edge(rect: Rect2, s: Vector2i) -> float:
	if s.x > 0:
		return rect.end.x
	if s.x < 0:
		return rect.position.x
	if s.y > 0:
		return rect.end.y
	return rect.position.y


## Свободное расстояние от стены до соседней башни по стороне s на высоте y.
static func free_on_side(key: Vector2i, s: Vector2i, y: float) -> float:
	var own := rect_at(_raw_lot(key), y)
	var other := rect_at(_raw_lot(key + s), y)
	if other.size == Vector2.ZERO:
		return C.LOT
	return absf(_edge(other, -s) - _edge(own, s))


# ---------------------------------------------------------------- ярусы

static func has_deck(key: Vector2i, t: int) -> bool:
	var l := _raw_lot(key)
	if l.is_empty() or l.has("giga") or t < C.TIER_MIN or t > C.TIER_MAX:
		return false
	if tier_y(t) > float(l.top) - 30.0:
		return false
	return t == 0 or r(key.x, key.y, t, 10) < (0.6 if l.get("colossus", false) else 0.38)


## Галерея яруса t: {"y", "wall": Rect2, "depth"}; {} если яруса нет.
static func deck(key: Vector2i, t: int) -> Dictionary:
	var k := Vector3i(key.x, t, key.y)
	if _decks.has(k):
		return _decks[k]
	var out := {}
	if has_deck(key, t):
		var y := tier_y(t)
		var limit := INF
		for s in SIDES:
			limit = minf(limit, free_on_side(key, s, y) * 0.5 - 4.0)
		var depth := minf(lerpf(9.0, 16.0, r(key.x, key.y, t, 11)), limit)
		if depth >= 6.0:
			out = {"y": y, "wall": rect_at(_raw_lot(key), y), "depth": depth}
	_decks[k] = out
	return out


## Мост яруса t от участка key в сторону s (+X/+Z). Через пустой участок — длинный пролёт.
static func bridge(key: Vector2i, s: Vector2i, t: int) -> Dictionary:
	var a := deck(key, t)
	if a.is_empty():
		return {}
	var axis := 0 if s.x != 0 else 1
	var target := key + s
	var long := false
	if _raw_lot(target).is_empty():
		target = key + s * 2
		long = true
	var b := deck(target, t)
	if b.is_empty():
		return {}
	# Над пустым участком на ярусе разрешена только одна ось пролёта — мосты не пересекаются.
	if long and h(key.x + s.x, key.y + s.y, t, 26) % 2 != axis:
		return {}
	var chance := (0.35 if long else (0.85 if t == 0 else 0.55))
	if r(key.x, key.y, t * 2 + axis, 13) > chance:
		return {}
	var ra: Rect2 = a.wall
	var rb: Rect2 = b.wall
	var from := _edge(ra, s) + float(a.depth)
	var to := _edge(rb, -s) - float(b.depth)
	var lo := maxf(ra.position.y, rb.position.y) if axis == 0 else maxf(ra.position.x, rb.position.x)
	var hi := minf(ra.end.y, rb.end.y) if axis == 0 else minf(ra.end.x, rb.end.x)
	var width := lerpf(9.0, 16.0, r(key.x, key.y, t * 2 + axis, 14))
	if to - from < 8.0 or hi - lo < width + 12.0:
		return {}
	var lateral := lerpf(lo + width * 0.5 + 6.0, hi - width * 0.5 - 6.0, r(key.x, key.y, t * 2 + axis, 15))
	return {"a": key, "b": target, "t": t, "y": float(a.y), "axis": axis, "from": from, "to": to,
		"lateral": lateral, "width": width, "long": long}


## Стороны галереи (key, t), к которым примыкает мост (свой или соседа).
static func bridged_sides(key: Vector2i, t: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for s: Vector2i in [PX, PZ]:
		if not bridge(key, s, t).is_empty():
			out.append(s)
		for back in [key - s, key - s * 2]:
			var b := bridge(back, s, t)
			if not b.is_empty() and b.b == key:
				out.append(-s)
				break
	return out


## Площадка-консоль: на стороне без моста, до половины свободного каньона.
static func platform(key: Vector2i, t: int) -> Dictionary:
	var d := deck(key, t)
	if d.is_empty() or r(key.x, key.y, t, 16) > 0.32:
		return {}
	var s := SIDES[h(key.x, key.y, t, 17) % 4]
	if s in bridged_sides(key, t):
		return {}
	# Подкосы площадки уходят на 18 м вниз — там не должно быть распорки предыдущего яруса.
	var strut_below := strut(key, s, t - 1) if s.x + s.y > 0 else strut(key + s, -s, t - 1)
	var diag_below := _diag_ok(key, s, t - 2) if s.x + s.y > 0 else _diag_ok(key + s, -s, t - 2)
	if not strut_below.is_empty() or diag_below:
		return {}
	var out_max := free_on_side(key, s, d.y) * 0.5 - 4.0 - float(d.depth)
	var out := minf(lerpf(18.0, 42.0, r(key.x, key.y, t, 18)), out_max)
	var wall: Rect2 = d.wall
	var span := (wall.size.y if s.x != 0 else wall.size.x) + float(d.depth) * 2.0
	var length := minf(lerpf(30.0, 72.0, r(key.x, key.y, t, 19)), span - 8.0)
	if out < 10.0 or length < 20.0:
		return {}
	var start := (wall.position.y if s.x != 0 else wall.position.x) - float(d.depth)
	var along := start + 4.0 + (span - 8.0 - length) * r(key.x, key.y, t, 20)
	var edge := _edge(wall, s) + float(d.depth) * float(s.x + s.y)
	var rect: Rect2
	if s.x != 0:
		var x0 := edge if s.x > 0 else edge - out
		rect = Rect2(x0, along, out, length)
	else:
		var z0 := edge if s.y > 0 else edge - out
		rect = Rect2(along, z0, length, out)
	return {"rect": rect, "side": s, "y": d.y}


## Распорки между башнями A и A+s в промежутке над ярусом t (не проходимые, чистая масса).
static func strut(key: Vector2i, s: Vector2i, t: int) -> Dictionary:
	var a := _raw_lot(key)
	var b := _raw_lot(key + s)
	if a.is_empty() or b.is_empty() or r(key.x, key.y, t * 2 + (0 if s.x != 0 else 1), 21) > 0.2:
		return {}
	if posmod(t, 2) == 1 and _diag_ok(key, s, t - 1):
		return {}
	if _drum_blocks(key, s, tier_y(t) + 8.0) or _drum_blocks(key + s, -s, tier_y(t) + 8.0):
		return {}
	if a.lift_side == s or b.lift_side == -s:
		return {}
	var y := tier_y(t) + 23.0 + (r(key.x, key.y, t, 22) * 2.0 - 1.0) * 4.0
	var ra := rect_at(a, y + 10.0)
	var rb := rect_at(b, y + 10.0)
	if ra.size == Vector2.ZERO or rb.size == Vector2.ZERO or ra != rect_at(a, y - 10.0) or rb != rect_at(b, y - 10.0):
		return {}
	var axis := 0 if s.x != 0 else 1
	var lo := maxf(ra.position.y, rb.position.y) if axis == 0 else maxf(ra.position.x, rb.position.x)
	var hi := minf(ra.end.y, rb.end.y) if axis == 0 else minf(ra.end.x, rb.end.x)
	var width := lerpf(12.0, 26.0, r(key.x, key.y, t, 23))
	if hi - lo < width + 4.0 or _edge(rb, -s) - _edge(ra, s) < 8.0:
		return {}
	# Наклонная подпорка: с яруса t (чётного) на t+1 через пустой ярус t+1. Слот t+1 тогда занят ею.
	var rise := 0.0
	if _diag_ok(key, s, t):
		if rect_at(a, y + C.TIER_STEP + 10.0) == ra and rect_at(b, y + C.TIER_STEP + 10.0) == rb:
			rise = C.TIER_STEP if r(key.x, key.y, t, 28) < 0.5 else -C.TIER_STEP
			if rise < 0.0:
				y += C.TIER_STEP
	return {"y": y, "axis": axis, "from": _edge(ra, s) - 2.0, "to": _edge(rb, -s) + 2.0, "rise": rise,
		"lateral": lerpf(lo + width * 0.5 + 2.0, hi - width * 0.5 - 2.0, r(key.x, key.y, t, 24)),
		"width": width, "thick": lerpf(8.0, 14.0, r(key.x, key.y, t, 25))}


## Слот для наклонной подпорки (t чётный, на ярусе t+1 у обеих башен нет галереи). Дешёвая проверка
## без strut(), чтобы соседние слоты и площадки могли её учитывать.
static func _diag_ok(key: Vector2i, s: Vector2i, t: int) -> bool:
	if posmod(t, 2) != 0 or r(key.x, key.y, t, 27) > 0.4:
		return false
	return deck(key, t + 1).is_empty() and deck(key + s, t + 1).is_empty()


## Барабан-резервуар у стены башни: {"center": Vector3 (низ), "radius", "height", "side"}; {} если нет.
## Стоит со стороны без лифта; его выступ вычитается из свободного места каньона (мосты обходят).
static func drum(key: Vector2i) -> Dictionary:
	var l := _raw_lot(key)
	if l.is_empty() or l.get("colossus", false) or r(key.x, key.y, 0, 90) > C.DRUM_CHANCE:
		return {}
	var s := SIDES[h(key.x, key.y, 0, 91) % 4]
	if s == l.lift_side or _fuse_on(key, s):
		return {}
	var base: Rect2 = l.get("base", (l.vols[0] as Dictionary).rect)
	var span := base.size.y if s.x != 0 else base.size.x
	var radius := minf(lerpf(14.0, 26.0, r(key.x, key.y, 0, 92)), span * 0.3)
	var lo := lerpf(-620.0, -380.0, r(key.x, key.y, 0, 93))
	# Верх барабана — под самой нижней галереей башни, чтобы не пересечься с проходимым слоем.
	var first := 0
	for t in range(C.TIER_MIN, 1):
		if has_deck(key, t):
			first = t
			break
	var hi := minf(float((l.vols[0] as Dictionary).hi) - 8.0, tier_y(first) - 24.0)
	if hi - lo < 120.0 or radius < 10.0:
		return {}
	var c := base.get_center()
	var shift := (r(key.x, key.y, 0, 94) * 2.0 - 1.0) * (span * 0.5 - radius - 4.0)
	var face := _edge(base, s) + float(s.x + s.y) * radius * 0.55
	var p := Vector3(face, lo, c.y + shift) if s.x != 0 else Vector3(c.x + shift, lo, face)
	return {"center": p, "radius": radius, "height": hi - lo, "side": s, "top": hi}


## Барабан участка key на стороне s выше y? (тогда распорки/кабели/навесы на этой стороне ниже y запрещены)
static func _drum_blocks(key: Vector2i, s: Vector2i, y: float) -> bool:
	var d := drum(key)
	return not d.is_empty() and d.side == s and y < float(d.top) + 8.0


## Магистраль: пучок толстых труб поперёк каньона между A и A+s над ярусом t.
## {"y", "axis", "from", "to", "lateral", "radius", "count"}; {} если места нет.
static func trunk(key: Vector2i, s: Vector2i, t: int) -> Dictionary:
	var a := _raw_lot(key)
	var b := _raw_lot(key + s)
	if a.is_empty() or b.is_empty() or r(key.x, key.y, t * 2 + (0 if s.x != 0 else 1), 300) > 0.3:
		return {}
	if not strut(key, s, t).is_empty() or _diag_ok(key, s, t) or _diag_ok(key, s, t - 1):
		return {}
	if not platform(key, t + 1).is_empty() and platform(key, t + 1).side == s:
		return {}
	if not platform(key + s, t + 1).is_empty() and platform(key + s, t + 1).side == -s:
		return {}
	var y := tier_y(t) + 31.0
	if _drum_blocks(key, s, y) or _drum_blocks(key + s, -s, y):
		return {}
	var ra := rect_at(a, y)
	var rb := rect_at(b, y)
	if ra.size == Vector2.ZERO or rb.size == Vector2.ZERO:
		return {}
	var axis := 0 if s.x != 0 else 1
	var lo := maxf(ra.position.y, rb.position.y) if axis == 0 else maxf(ra.position.x, rb.position.x)
	var hi := minf(ra.end.y, rb.end.y) if axis == 0 else minf(ra.end.x, rb.end.x)
	var radius := lerpf(1.6, 4.2, r(key.x, key.y, t, 301))
	var count := 1 + h(key.x, key.y, t, 302) % 3
	var width := radius * 2.6 * float(count)
	if hi - lo < width + 8.0 or _edge(rb, -s) - _edge(ra, s) < 8.0:
		return {}
	return {"y": y, "axis": axis, "from": _edge(ra, s), "to": _edge(rb, -s), "radius": radius, "count": count,
		"lateral": lerpf(lo + 4.0, hi - width - 4.0, r(key.x, key.y, t, 303))}


## Верхнее перекрытие над участком (Rect2() — световая шахта). Шахты — крупные пятна по
## низкочастотному шуму (2–5 участков), а не шахматка, иначе перекрытие читается как «небо из плит».
static func ceiling(key: Vector2i) -> Rect2:
	if not C.CEIL_ENABLED:
		return Rect2()
	var x := float(key.x)
	var z := float(key.y)
	var n := sin(x * 0.53 + z * 0.21 + 2.1) * sin(x * 0.17 - z * 0.47 + 0.4) + 0.25 * sin(x * 1.3 + z * 0.9)
	if n > 1.0 - C.CEIL_HOLE_CHANCE * 1.6:
		return Rect2()
	return Rect2(Vector2(key) * C.LOT - Vector2.ONE * C.LOT * 0.5, Vector2.ONE * C.LOT)


## Ярусы с галереей, по возрастанию.
static func deck_tiers(key: Vector2i) -> Array[int]:
	var out: Array[int] = []
	for t in range(C.TIER_MIN, C.TIER_MAX + 1):
		if not deck(key, t).is_empty():
			out.append(t)
	return out


## Лифт с яруса t на следующий ярус башни: {"low", "high", "origin": Vector3, "inward": Vector3}.
static func lift(key: Vector2i, t: int) -> Dictionary:
	var tiers := deck_tiers(key)
	var i := tiers.find(t)
	if i < 0 or i + 1 >= tiers.size():
		return {}
	var l := _raw_lot(key)
	var low := deck(key, t)
	var high := deck(key, tiers[i + 1])
	# Шахта стоит внутри галереи у стены; сечение башни между ярусами одно и то же.
	if low.wall != high.wall or float(low.depth) < 9.0 or float(high.depth) < 9.0:
		return {}
	var s: Vector2i = l.lift_side
	var wall: Rect2 = low.wall
	var c := wall.get_center()
	var halfspan := (wall.size.y if s.x != 0 else wall.size.x) * 0.5 - 6.0
	# Соседние пролёты одной башни чередуют сторону от центра, чтобы кабины не совпали.
	var sign := 1.0 if i % 2 == 0 else -1.0
	var shift := sign * lerpf(0.3, 0.6, float(l.lift_shift) * 0.5 + 0.5) * halfspan
	var face := _edge(wall, s) + float(s.x + s.y) * LIFT_OFFSET
	var p := Vector3(face, low.y, c.y + shift) if s.x != 0 else Vector3(c.x + shift, low.y, face)
	return {"low": t, "high": tiers[i + 1], "origin": p, "inward": -Vector3(s.x, 0, s.y), "travel": float(high.y) - float(low.y)}


## Проёмы в галерее яруса t под кабины лифтов (нижняя и верхняя остановки): кабина стоит в проёме,
## а не на плите, иначе её пол совпал бы с полом галереи.
static func lift_holes(key: Vector2i, t: int) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var tiers := deck_tiers(key)
	var i := tiers.find(t)
	if i < 0:
		return out
	var infos := [lift(key, t)]
	if i > 0:
		infos.append(lift(key, tiers[i - 1]))
	for info: Dictionary in infos:
		if not info.is_empty():
			out.append(lift_rect(info))
	return out


## След шахты в плане: от стены 5.6 м наружу, 8.2 м вдоль стены (с направляющими).
static func lift_rect(info: Dictionary) -> Rect2:
	var o: Vector3 = info.origin
	var inward: Vector3 = info.inward
	var wall_x := o.x + inward.x * LIFT_OFFSET
	var wall_z := o.z + inward.z * LIFT_OFFSET
	if absf(inward.x) > 0.5:
		var x0 := minf(wall_x, wall_x - inward.x * 5.6)
		return Rect2(x0, o.z - 4.1, 5.6, 8.2)
	var z0 := minf(wall_z, wall_z - inward.z * 5.6)
	return Rect2(o.x - 4.1, z0, 8.2, 5.6)


# ---------------------------------------------------------------- геометрия плана (общая для LOD и коллизий)

## Кольцо галереи вокруг стены минус проёмы лифтов.
static func gallery_rects(key: Vector2i, t: int) -> Array[Rect2]:
	var d := deck(key, t)
	var out: Array[Rect2] = []
	if d.is_empty():
		return out
	var w: Rect2 = d.wall
	var o := w.grow(float(d.depth))
	out = [
		Rect2(o.position.x, o.position.y, o.size.x, w.position.y - o.position.y),
		Rect2(o.position.x, w.end.y, o.size.x, o.end.y - w.end.y),
		Rect2(o.position.x, w.position.y, w.position.x - o.position.x, w.size.y),
		Rect2(w.end.x, w.position.y, o.end.x - w.end.x, w.size.y),
	]
	for hole in lift_holes(key, t):
		var next: Array[Rect2] = []
		for piece in out:
			next.append_array(subtract(piece, hole))
		out = next
	return out


static func subtract(a: Rect2, b: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not a.intersects(b):
		out.append(a)
		return out
	var i := a.intersection(b)
	if i.position.y > a.position.y:
		out.append(Rect2(a.position.x, a.position.y, a.size.x, i.position.y - a.position.y))
	if i.end.y < a.end.y:
		out.append(Rect2(a.position.x, i.end.y, a.size.x, a.end.y - i.end.y))
	if i.position.x > a.position.x:
		out.append(Rect2(a.position.x, i.position.y, i.position.x - a.position.x, i.size.y))
	if i.end.x < a.end.x:
		out.append(Rect2(i.end.x, i.position.y, a.end.x - i.end.x, i.size.y))
	return out


static func bridge_rect(b: Dictionary) -> Rect2:
	var w := float(b.width)
	if int(b.axis) == 0:
		return Rect2(float(b.from), float(b.lateral) - w * 0.5, float(b.to) - float(b.from), w)
	return Rect2(float(b.lateral) - w * 0.5, float(b.from), w, float(b.to) - float(b.from))


## Мосты, примыкающие к галерее (key, t): [[сторона, мост], ...].
static func bridges_at(key: Vector2i, t: int) -> Array:
	var out := []
	for s: Vector2i in [PX, PZ]:
		var own := bridge(key, s, t)
		if not own.is_empty():
			out.append([s, own])
		for back in [key - s, key - s * 2]:
			var b := bridge(back, s, t)
			if not b.is_empty() and b.b == key:
				out.append([-s, b])
				break
	return out


## Разрывы парапета на внешнем краю галереи: сторона -> [Vector2(от, до) вдоль стороны].
static func gallery_gaps(key: Vector2i, t: int) -> Dictionary:
	var gaps := {}
	for s in SIDES:
		gaps[s] = []
	for pair in bridges_at(key, t):
		var b: Dictionary = pair[1]
		gaps[pair[0]].append(Vector2(float(b.lateral) - float(b.width) * 0.5, float(b.lateral) + float(b.width) * 0.5))
	var p := platform(key, t)
	if not p.is_empty():
		var rect: Rect2 = p.rect
		var s: Vector2i = p.side
		gaps[s].append(Vector2(rect.position.y, rect.end.y) if s.x != 0 else Vector2(rect.position.x, rect.end.x))
	return gaps
