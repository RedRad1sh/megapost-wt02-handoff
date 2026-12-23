extends RefCounted
## Все размеры и бюджеты города v4. Меняются только здесь.

const SEED := 418273

# ---- план
## Шаг сетки участков (м). Одна башня на участок; между башнями — каньоны.
const LOT := 260.0
const LOT_JITTER := 18.0
const HALF_MIN := 36.0
const HALF_MAX := 78.0
## Ярусы: y = TIER0_Y + t * TIER_STEP.
const TIER0_Y := 494.0
const TIER_STEP := 46.0
const TIER_MIN := -8
const TIER_MAX := 11
const TOWER_BOTTOM := -700.0
## Участки в этом радиусе (в шагах сетки) от начала всегда застроены.
const SAFE_RADIUS := 2
## Участки с зашитыми координатами регрессий (tools/test_collision_regress.gd):
## геометрия остаётся базовой — иначе точки уезжают внутрь тела башни и тест ловит не то.
const PINNED_LOTS: Array[Vector2i] = [Vector2i(3, 2)]
## Верхнее перекрытие: закрывает небо, свет проходит только через проёмы.
## Верхнее перекрытие отключено: читалось как «небо из плит». Верх башен уходит в дымку (Megastructure.gdshader).
const CEIL_ENABLED := false
## Свод: рёбра 70 x 160 м на высоте VAULT_Y по линиям участков, кратных VAULT_EVERY (780 м).
## Растворены в верхней дымке — замкнутость пространства без «неба из плит». Колоссы упираются в узлы.
const VAULT_Y := 2200.0
## Свод отключён (сетка в небе не нужна). Замкнутость даёт масса: колоссы и часть высоток
## уходят вверх выше поля зрения и растворяются в тёмной дымке зенита — «верха» у мира нет.
const VAULT_ENABLED := false
const COLOSSUS_TOP := 3400.0
## Доля высоток, уходящих в дымку (1600–2800 м).
const SPIRE_CHANCE := 0.2
## Высотные связи: балки между высокими башнями выше HIGH_LINK_MIN.
const HIGH_LINK_MIN := 1150.0
const VAULT_RIB_W := 110.0
const VAULT_RIB_D := 260.0
const VAULT_EVERY := 3
const CEIL_Y := 1720.0
const CEIL_T := 60.0
const CEIL_HOLE_CHANCE := 0.3
## Колоссы: башни ~280 м в сечении, упираются в перекрытие; вокруг — кольцо пустоты.
## Ставятся только на сетке 3x3 участков, поэтому никогда не соседствуют.
const COLOSSUS_CHANCE := 0.22
## Барабаны: цилиндры-резервуары, пристроенные к башне со стороны каньона.
const DRUM_CHANCE := 0.35
## Доля башен с интерьером из патчей (вход бесшовный, с галереи).
const INTERIOR_CHANCE := 0.45

# ---- слои плотности (страты по y)
## Границы слоёв плотности. Не обязаны совпадать с ярусами (46 м).
## Нижние слои — плотные, тёмные, срастающиеся; верхние — редкие, гигантские, с провалами.
## Переход читается по массе и пустоте, а не по цвету.
const STRATUM_ABYSS_HI := -120.0
const STRATUM_CORE_HI := 640.0        # сюда попадает ярус 0 (y=494) и start-роут
const STRATUM_MID_HI := 1400.0
const STRATUM_UPPER_HI := 2400.0
# всё выше — zenith (до COLOSSUS_TOP = 3400)

## Класс участка (из низкочастотного шума). Задаёт диапазон вершины и шанс заполнения.
const CLASS_CORE := 0
const CLASS_MID := 1
const CLASS_UPPER := 2
const CLASS_ZENITH := 3

## Пороги классов по совокупному шуму в [0,1]: p<=t -> класс. Хвост -> zenith.
const CLASS_T_CORE := 0.527
const CLASS_T_MID := 0.674
const CLASS_T_UPPER := 0.800
# zenith: остаток ~0.04

## Шанс непустого участка по классу (вне SAFE_RADIUS, вне gigant/колосса).
const STRATUM_FILL_CORE := 0.96
const STRATUM_FILL_MID := 0.84
const STRATUM_FILL_UPPER := 0.58
const STRATUM_FILL_ZENITH := 0.34

## Разброс вершины башни по классу.
const CORE_TOP_LO := 520.0
const CORE_TOP_HI := 780.0
const MID_TOP_LO := 820.0
const MID_TOP_HI := 1320.0
const UPPER_TOP_LO := 1100.0
const UPPER_TOP_HI := 1700.0
const ZENITH_TOP_LO := 1800.0
const ZENITH_TOP_HI := 2400.0

## Слияние соседей: в нижней секции рект растёт до середины между центрами
## соседних участков — соседние массы срастаются в плиты.
## Владелец пары — участок со стороной +X/+Z (повторяет правило мостов).
const FUSE_CHANCE_ABYSS := 0.82
const FUSE_CHANCE_CORE := 0.45
const FUSE_CHANCE_MID := 0.22
const FUSE_CHANCE_UPPER := 0.08
## Максимальная высота, до которой действует слияние (разделение плит выше).
const FUSE_TOP := 180.0
## Слияние обрезается ниже самой нижней конструкции проходимого слоя:
## верх плиты не доходит до распорки/магистрали яруса TIER_MIN-1.
const FUSE_CLEAR := 20.0
## Мега-кап начинается выше самого верхнего яруса (галереи, мосты, распорки).
const MEGACAP_CLEAR := 60.0
## Минимальный зазор между расширенными секциями соседних башен.
const PLATE_GAP := 8.0

## Мега-кап: у upper/zenith башен верхняя секция расширяется в плиту
## (десятки метров по каждой стороне). Крыша как у небоскрёба не читается,
## плита уходит в дымку.
const MEGACAP_CHANCE_UPPER := 0.55
const MEGACAP_CHANCE_ZENITH := 0.70
const MEGACAP_LO_FRAC := 0.62         # доля top, с которой начинается кап
const MEGACAP_GROW_LO := 25.0
const MEGACAP_GROW_HI := 40.0

## Монотонный органический стек: каждая секция не шире предыдущей более чем на MONO_GROW м.
## 3.0 м допускает лёгкую фактурность (консоли до 3 м вместо 6), но не даёт нарасти навесу.
const MONO_GROW := 3.0

# ---- городской биом: силуэт секций. Порядок в массивах: [city, slum, ghetto].
## Порог консоли: roll2 < GROW_P -> консоль (обрезается MONO_GROW).
const URBAN_SEC_GROW_P := [0.15, 0.24, 0.04]
## Верхняя граница «без изменения»: GROW_P <= roll2 < KEEP_END -> секция как предыдущая.
## Хранится накопленно, а не как доля, чтобы для города получить ровно 0.6 без суммы с плавающей ошибкой.
const URBAN_SEC_KEEP_END := [0.60, 0.44, 0.86]
## Глубина отступа в долях пролёта стороны.
const URBAN_SEC_CUT_LO := [0.06, 0.10, 0.04]
const URBAN_SEC_CUT_HI := [0.28, 0.36, 0.12]

## Множитель вершины башни по биому. safe-участки используют _legacy_top() — не затрагиваются.
const URBAN_TOP_MUL := [1.0, 1.10, 0.72]   # city / slum / ghetto

## Поправка к base rect (метры на сторону, grow < 0 = уже).
## Гетто шире за счёт section-same (30%) и низкой высоты, а не роста base:
## соседние base уже примыкают к границе лота, grow > 0 даст пересечение.
const URBAN_BASE_GROW := [0.0, -3.0, 0.0]  # city / slum / ghetto

## Каньоны разной ширины: порог шума оставлен старый (1.45), но добавлена
## дополнительная волна широких провалов в upper-слое (см. CityPlan.canyon).
const CANYON_WIDE_CHANCE := 0.12

# ---- городской биом: занятость участков
## Порог обычного волнового каньона. Трущобы снижают его, гетто повышает.
const URBAN_CANYON_BASE := 1.45
const URBAN_SLUM_CANYON_SHIFT := -0.22
const URBAN_GHETTO_CANYON_SHIFT := 0.38

## Поправка к fill текущей страты. Отрицательная оставляет больше пустых участков.
const URBAN_SLUM_FILL_SHIFT := -0.16
const URBAN_GHETTO_FILL_SHIFT := 0.14
const URBAN_FILL_MIN := 0.08
const URBAN_FILL_MAX := 0.98

## Множитель вероятности широкого каньона в разрежённых стратах.
const URBAN_CITY_WIDE_MUL := 1.0
const URBAN_SLUM_WIDE_MUL := 1.65
const URBAN_GHETTO_WIDE_MUL := 0.15

# ---- городской биом: калибровка поля
const URBAN_TARGET_CITY := 0.45
const URBAN_TARGET_SLUM := 0.30
const URBAN_TARGET_GHETTO := 0.25

## Пороги выводятся из целей, а не подбираются:
##   доля не-города = 1 - URBAN_T_DECAY
##   доля гетто внутри не-города = 1 - URBAN_T_ORDER
const URBAN_T_DECAY := URBAN_TARGET_CITY
const URBAN_T_ORDER := 1.0 - URBAN_TARGET_GHETTO / (URBAN_TARGET_SLUM + URBAN_TARGET_GHETTO)

## Полуширина перехода в квантилях. Больше — мягче границы и ниже скачок весов между соседями,
## но слабее насыщение весов, то есть слабее эффект плотности.
const URBAN_BLEND := 0.16

## Оценка сигмы сырого поля _field_wave: sqrt((0.42*0.707)^2 + (0.30*0.707)^2 + (0.20*0.577)^2 + (0.08*0.577)^2).
## Синусы распределены не по Гауссу, поэтому это приближение — уточняется по квантилям зонда.
const URBAN_FIELD_SIGMA := 0.385

## Защита закреплённых точек: радиус чистого города и ширина обратного растворения в поле.
const URBAN_PIN_HALO := 1
const URBAN_PIN_FADE := 2.0
const URBAN_SAFE_FADE := 3.0

## Низкочастотный шум класса (периоды в участках).
const CLASS_NOISE_PERIOD_A := 7.0
const CLASS_NOISE_PERIOD_B := 11.0

# ---- чанки
## Чанк массы: квадрат CHUNK_LOTS x CHUNK_LOTS участков, вся высота.
const CHUNK_LOTS := 2
## Чанк проходимого слоя: тот же квадрат, BAND_TIERS ярусов по высоте.
const BAND_TIERS := 4
## Особая «полоса» проходимого слоя — трущобы на дне (CitySlums), строится, когда курьер внизу.
const SLUM_BAND := -99
const SLUM_ROWS := 7

# ---- LOD (расстояние по горизонтали до границы чанка, м)
const MASS_NEAR_ENTER := 700.0
const MASS_FAR_ENTER := 3400.0
const MASS_NEAR_LOW := 570.0  # не меньше WALK_ENTER + HYSTERESIS
const MASS_FAR_LOW := 2300.0  # крупные ориентиры видны независимо от чанков
const WALK_ENTER := 420.0
const WALK_BANDS := 1          # +- полос по вертикали вокруг игрока
const HYSTERESIS := 120.0      # выход дальше входа на столько
const UNLOAD_GRACE_SEC := 4.0

# ---- бюджеты (мкс за кадр)
const FRAME_BUDGET_USEC := 6000
const STARTUP_BUDGET_USEC := 12000
const REPLAN_DISTANCE := 24.0

# ---- атмосфера
const FOG_DENSITY := 0.0011
## Высотный туман сгущается ниже FOG_HEIGHT: бездна уходит в темноту.
const FOG_HEIGHT := 420.0
const FOG_HEIGHT_DENSITY := 0.006

# v5. Для старых сохранений оставьте 4. Режим 5 пересоздаёт весь план и меняет адреса.
# Оба режима используют новый независимый хеш внешней архитектуры.
const LAYOUT_VERSION := 4
const FACADE_V5 := true
const V5_MAX_BAYS := 3
const V5_WING_LIMIT := 49.0
const V5_ROOF_CLEAR := 5.0
const V5_FINE_LO := 120.0
const V5_FINE_HI := 1040.0

# V6. Внешняя архитектура, объекты галерей, PBR-покрытия.
const V6_LANDMARKS := true
const V6_STATION_CHANCE := 0.31
const V6_FURNITURE := true
const V6_MATERIALS := true

## V7. Разрывы в метрах. При изменении скоростей проверьте и обратное направление.
const V7_ROUTES := true
const COURIER_LINKS := true # Межъярусные пути для тупиковых галерей
const V7_UPPER_PERCENT := 38
const V7_JUMP := 2.85
const V7_WALL := 7.6
const V7_LEDGE := 2.05
const V7_STREET_PERCENT := 16
const V7_OTHER_PERCENT := 5

## Сквозные и угловые дворы внутри обычных башен. 0 отключает новые вырезы.
const V9_COURTS_PER_TOWER := 2
const V9_VIADUCT_PERCENT := 54

## Плотность обстановки на проходимых ярусах. 0 отключает слой, 100 — штатная частота.
## Меняет только отбор безопасных мест, не сдвигает уже выбранные предметы.
const V10_DETAIL_PERCENT := 100

## Районный цикл и попутные платформы. Не меняют топологию CityPlan.
const DISTRICT_EVENTS := true
