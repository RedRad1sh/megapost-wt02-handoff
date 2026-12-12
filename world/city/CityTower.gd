extends RefCounted
## Модульная башня v4: перенос идей старого MegaFacade/PostalBiomeMassing на масштаб мегаструктуры.
## Каждая грань ствола делится на секции по высоте (между галереями), каждая секция — на
## «подбашни» split-грамматикой (Almeida): разной глубины, высоты и назначения. Поверх —
## консольные блоки-наросты, лоджии, технические пояса, решётки, стояки, лампы.
## Всё детерминировано от (участок, грань, секция). Ничего не выходит за CityPlan.free_on_side.

const Facade := preload("res://world/city/FacadeV5.gd")
const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const Res := preload("res://world/city/CityResidential.gd")
const Parts := preload("res://world/city/CityParts.gd")

const METAL := Color("#4a4d52")
const RUST := Color("#6b5443")
const DARK := Color("#2c2e31")
const LAMP := Color("#ffb46a")
## Биомы старого генератора: тон фасада, сигнальный цвет. Тона насыщеннее старых —
## туман и тёмный низ съедают цвет, без этого всё уходит в однотонный серый.
const BIOMES := [
	[Color("#8a8582"), Color("#c89a64")],  # жилой: тёплый бетон
	[Color("#8c8274"), Color("#c08850")],  # сортировка: охристый бетон
	[Color("#7d8285"), Color("#b8b2a4")],  # архив: холодный бетон
	[Color("#7a807a"), Color("#a89c80")],  # пневмомагистраль: зеленоватый бетон
	[Color("#857a70"), Color("#b87a50")],  # машинный зал: ржавый бетон
	[Color("#6e7072"), Color("#a8a49a")],  # монолит: графитовый бетон
]
## Максимальный вынос рельефа от стены (меньше любой галереи, чтобы не лезть в проход).
const MAX_RELIEF := 7.0
## Верх фасадного рельефа заканчивается ниже кровельной плоскости.
## Раньше верхние подбашни могли выходить над v.hi на 22 м.
const TOP_RELIEF_GAP := 0.35

## Венчающий пояс скрывает голый торец верхнего объёма.
const CROWN_H := 2.2
const CROWN_TOP_GAP := 0.15
const CROWN_DEPTH := 2.0
const B_LIVE := 0   # соты
const B_SORT := 1   # сортировка/бюро
const B_ARCH := 2   # архив
const B_DUCTS := 3  # пневмомагистраль
const B_WORKS := 4  # машинный зал
const B_MONO := 5   # монолит


## Биом СТОЛБА: структурный район (для CityPostal living и флага res в CityWarren).
static func biome(key: Vector2i) -> int:
	return P._district(key)


## Биом СЛОЯ по ярусу: плотность читается по высоте, не по табличке. Границы слоёв
## «плавают» на ±1 ярус от столба (разрешённое отступление от ТЗ): переход массы,
## а не линейки. Детерминирован от (SEED, участок, ярус).
static func biome_at(key: Vector2i, t: int) -> int:
	var tt := t + (P.h(key.x, key.y, 0, 205) % 3 - 1)
	if tt <= -6:
		return B_MONO                              # глухое дно
	if tt <= -3:
		return B_ARCH                              # архивные хранилища
	if tt <= 1:
		return B_LIVE                              # заселённое ядро: соты
	if tt <= 4:
		return B_SORT if not P.bridges_at(key, t).is_empty() else B_WORKS
	if tt <= 8:
		return B_DUCTS                             # пневмомагистрали
	return B_MONO                                  # верх: монолиты, уходящие в дымку


## Признаки биома: step — шаг межэтажных поясов (м); depth — доля от relief_max;
## cav — множитель плотности полостей; belts — техпояса/ламели; lamp — плотность ламп.
const FEAT := {
	B_LIVE:  {"step": 7.2,  "depth": 0.45, "cav": 1.35, "belts": false, "lamp": 0.90},
	B_SORT:  {"step": 9.6,  "depth": 0.55, "cav": 1.00, "belts": true,  "lamp": 0.50},
	B_ARCH:  {"step": 16.0, "depth": 0.85, "cav": 0.60, "belts": true,  "lamp": 0.20},
	B_DUCTS: {"step": 12.0, "depth": 0.70, "cav": 0.30, "belts": true,  "lamp": 0.35},
	B_WORKS: {"step": 10.0, "depth": 0.80, "cav": 0.50, "belts": true,  "lamp": 0.45},
	B_MONO:  {"step": 24.0, "depth": 0.30, "cav": 0.10, "belts": false, "lamp": 0.10},
}


## Множитель плотности полостей по слою (гейт CityWarren; по желанию и CityResidential).
static func cavity_scale(key: Vector2i, t: int) -> float:
	return float(FEAT[biome_at(key, t)]["cav"])


## Рельеф одной грани объёма v (rect, lo, hi) на стороне s.
static func face(parts: Parts, key: Vector2i, vi: int, v: Dictionary, s: Vector2i, near: bool, l: Dictionary) -> void:
	if C.FACADE_V5 and not l.has("giga") and not C.PINNED_LOTS.has(key):
		Facade.face(parts,key,vi,v,s,near,l)
		return
	var rect: Rect2 = v.rect
	var lo := maxf(float(v.lo), -520.0)
	var hi := float(v.hi)
	if hi - lo < 20.0:
		return
	var b := biome(key)
	var tint: Color = l.tint
	var signal_col: Color = BIOMES[b][1]
	var span := rect.size.y if s.x != 0 else rect.size.x
	var face_c := P._edge(rect, s)
	var normal := Vector3(s.x, 0, s.y)
	var along := Vector3(0, 0, 1) if s.x != 0 else Vector3(1, 0, 0)
	var origin := Vector3(face_c, 0, rect.get_center().y) if s.x != 0 else Vector3(rect.get_center().x, 0, face_c)
	var seed := vi * 10 + P.SIDES.find(s)
	var relief_max := minf(MAX_RELIEF, P.free_on_side(key, s, (lo + hi) * 0.5) * 0.5 - 6.0)
	if relief_max < 1.5:
		return
	# Секции по высоте — промежутки между галереями этой башни (полоса [y-9, y+4] у галереи свободна:
	# там кронштейны и проход). Барабан занимает низ грани.
	var floor_lo := lo
	var d := P.drum(key)
	if not d.is_empty() and d.side == s:
		floor_lo = maxf(floor_lo, float(d.top) + 10.0)
	# Шов и пояс на всю высоту грани — держат масштаб и вяжут подбашни секций в одну массу,
	# не зависят от разбивки на секции ниже (иначе грань читается как стопка мини-башен).
	_ribs(parts, key, seed, s, l, origin, along, normal, floor_lo, hi, span, relief_max, tint)
	_belt(parts, key, seed, s, origin, normal, floor_lo, hi, span, relief_max, tint)
	# Венчающий пояс создаётся только на объёме, достигающем реальной вершины башни.
	if hi >= float(l.top) - 1.0:
		_crown(parts, s, origin, normal, hi, span, relief_max, tint)
	# Свободные по высоте полосы грани: минус галереи (±9 м) и всё, что крепится к этой грани.
	var bands: Array[Vector2] = P.side_clear(key, s)
	for t in P.deck_tiers(key):
		var y := P.tier_y(t)
		bands.append(Vector2(y - 9.0, y + 9.0))
		for ns in Res.nests(key, t):
			if ns.s == s:
				bands.append(Vector2(y - 1.0, (ns.bounds as AABB).end.y + 2.0))
	for wr in load("res://world/city/CityWarren.gd").plan(key):
		if wr.s == s:
			bands.append(Vector2(float(wr.y) - 2.0, float(wr.y) + float(wr.nh) + 3.0))
	var spans: Array[Vector2] = P.subtract_bands(Vector2(floor_lo, hi), bands)
	for si in spans.size():
		var y0 := spans[si].x
		var y1 := spans[si].y
		if y1 - y0 < 8.0:
			continue
		var ci := si * 2
		var sseed := seed * 64 + ci
		# Биом и признаки — по СЛОЮ (ярусу секции), не на всю башню: одна башня проходит
		# снизу вверх архив → соты → сортировку/машзал → пневмо → монолит.
		var bl := biome_at(key, P.tier_of((y0 + y1) * 0.5))
		var feat: Dictionary = FEAT[bl]
		signal_col = BIOMES[bl][1]
		# Консоль секции выбирается заранее: стояки под ней обрываются ниже её подкосов.
		var cons := Vector3.ZERO  # (u, w, yb)
		if near and P.r(key.x, key.y, sseed, 218) < 0.35 and y1 - y0 > 24.0:
			var cw := lerpf(10.0, minf(32.0, span * 0.4), P.r(key.x, key.y, sseed, 219))
			var cu := lerpf(-span * 0.5 + cw * 0.5 + 3.0, span * 0.5 - cw * 0.5 - 3.0, P.r(key.x, key.y, sseed, 220))
			var chh := lerpf(8.0, minf(18.0, (y1 - y0) * 0.5), P.r(key.x, key.y, sseed, 221))
			if not _near_lift(l, s, span, cu, cw * 0.5 + 6.0):
				cons = Vector3(cu, cw, y1 - chh - 2.0)
		# Split-грамматика по ширине: 2–5 подбашен.
		var pieces: Array[Vector2] = []
		_split(Vector2(-span * 0.5 + 2.0, span * 0.5 - 2.0), key, sseed, pieces, 0)
		for pi in pieces.size():
			var seg: Vector2 = pieces[pi]
			var w := seg.y - seg.x
			var u := (seg.x + seg.y) * 0.5
			if _near_lift(l, s, span, u, w * 0.5 + 6.0):
				continue
			var r := P.r(key.x, key.y, sseed * 8 + pi, 210)
			# Глубина рельефа — признак биома (монолит гладкий, архив глубокий).
			# Всегда <= relief_max <= MAX_RELIEF и < free_on_side: контракт рельефа не нарушается.
			var depth := lerpf(1.2, maxf(1.5, relief_max * float(feat["depth"])), P.r(key.x, key.y, sseed * 8 + pi, 211))
			# Только верхняя секция получает неровное завершение.
			# Раньше верхняя граница могла выходить на 22 м выше y1, из-за чего
			# пилоны, лоджии и панели выглядели как случайные стойки над кровлей.
			var is_top_span := si == spans.size() - 1 and hi >= float(l.top) - 1.0
			var top: float
			if is_top_span:
				var top_cap := y1 - TOP_RELIEF_GAP
				var ragged_lo := minf(top_cap, y0 + (y1 - y0) * 0.60)
				top = lerpf(
					ragged_lo,
					top_cap,
					P.r(key.x, key.y, sseed * 8 + pi, 212)
				)
			else:
				top = y1
			var c := origin + along * u + Vector3.UP * (y0 + top) * 0.5
			if r < 0.16 and w > 12.0:
				# Глубокая вертикальная щель: редкий пустой разрез в монолите, без сетки окон.
				parts.box(c + normal * 0.25, _sz(s, 0.5, top - y0, minf(w - 1.0, 10.0)), DARK, Parts.DARK)
				if near:
					parts.box(c + along * (-w * 0.5 + 0.8) + normal * minf(relief_max, 1.6) * 0.5, _sz(s, minf(relief_max, 1.6), top - y0, 1.2), tint.darkened(0.18), Parts.CONCRETE)
					parts.box(c + along * (w * 0.5 - 0.8) + normal * minf(relief_max, 1.6) * 0.5, _sz(s, minf(relief_max, 1.6), top - y0, 1.2), tint.darkened(0.18), Parts.CONCRETE)
			elif r < 0.34:
				# Сплошной пилон-контрфорс: тёмная вертикаль, рубит фасад на неравные доли.
				parts.box(c + normal * depth * 0.5, _sz(s, depth, top - y0, minf(w, 6.0)), tint.darkened(0.12), Parts.CONCRETE)
			elif r < 0.55:
				# Подбашня с окнами-щелями и межэтажными поясами.
				parts.box(c + normal * depth * 0.5, _sz(s, depth, top - y0, w - 0.6), tint, Parts.PANEL, lerpf(0.15, 0.5, P.r(key.x, key.y, sseed, 213)), 0.08, P.r(key.x, key.y, sseed, 214))
				if near:
					var step := float(feat["step"])
					var yy := y0 + step
					while yy < top - 1.0:
						parts.box(origin + along * u + Vector3.UP * yy + normal * (depth + 0.35), _sz(s, 0.7, 0.5, w - 0.4), tint.darkened(0.2), Parts.CONCRETE)
						yy += step
			elif r < 0.75:
				# Ярус лоджий: глубокие тёмные ниши в бетонной раме (вынос рамы, утопленный фон).
				parts.box(c + normal * 0.3, _sz(s, 0.6, top - y0, w - 0.6), DARK, Parts.DARK)
				if near:
					var rows := maxi(1, floori((top - y0) / 7.2))
					var cols := maxi(1, floori(w / 6.0))
					for row in rows + 1:
						var yy := y0 + (top - y0) * float(row) / float(rows)
						parts.box(origin + along * u + Vector3.UP * yy + normal * depth * 0.5, _sz(s, depth, 0.9, w), tint, Parts.CONCRETE)
					for col in cols + 1:
						var uu := seg.x + w * float(col) / float(cols)
						parts.box(origin + along * uu + Vector3.UP * (y0 + top) * 0.5 + normal * depth * 0.5, _sz(s, depth, top - y0, 0.8), tint.darkened(0.08), Parts.CONCRETE)
					# Тёплые окна в глубине — целыми этажами (жилой ряд), а не россыпью.
					for row in rows:
						if P.r(key.x, key.y, sseed * 97 + row * 13, 215) > 0.3 * float(feat["lamp"]):
							continue
						for col in cols:
							if P.r(key.x, key.y, sseed * 97 + row * 13 + col, 216) < 0.2:
								continue
							var p := origin + along * (seg.x + w * (float(col) + 0.5) / float(cols)) + Vector3.UP * (y0 + (top - y0) * (float(row) + 0.45) / float(rows)) + normal * 0.7
							parts.box(p, _sz(s, 0.1, 2.2, w / float(cols) - 1.6), LAMP, Parts.LAMP)
			elif r < 0.9:
				# Технический короб: панели, жалюзи-ламели, сигнальная полоса биома.
				var h := minf(top - y0, lerpf(8.0, 22.0, P.r(key.x, key.y, sseed, 216)))
				var cc := origin + along * u + Vector3.UP * (y0 + h * 0.5)
				parts.box(cc + normal * depth * 0.5, _sz(s, depth, h, w - 1.0), tint.darkened(0.28), Parts.PANEL)
				if near and bool(feat["belts"]):
					var n := floori(h / 1.6)
					for i in n:
						parts.box(cc + Vector3.UP * (-h * 0.5 + 0.8 + float(i) * 1.6) + normal * (depth + 0.2), _sz(s, 0.4, 0.25, w - 2.2), METAL, Parts.METAL)
					parts.box(cc + Vector3.UP * (h * 0.5 - 0.6) + normal * (depth + 0.3), _sz(s, 0.3, 0.35, w - 1.5), signal_col, Parts.LAMP)
			else:
				# Пучок стояков с хомутами.
				var n := 2 + P.h(key.x, key.y, sseed, 217) % 3
				var rad := clampf(w / float(n) * 0.3, 0.6, 2.4)
				var ry1 := y1
				if cons.y > 0.0 and seg.y > cons.x - cons.y * 0.5 - 1.0 and seg.x < cons.x + cons.y * 0.5 + 1.0:
					ry1 = cons.z - 11.0
				if ry1 - y0 < 8.0:
					continue
				for i in n:
					var wall_pt := origin + along * (seg.x + w * (float(i) + 0.5) / float(n))
					var base := wall_pt + normal * (rad + 0.4)
					parts.tube(base + Vector3.UP * y0, base + Vector3.UP * ry1, rad, METAL)
					# Колена уходят в стену: труба не обрывается в воздухе.
					for ye in [y0 + rad, ry1 - rad]:
						parts.tube(base + Vector3.UP * ye, wall_pt + Vector3.UP * ye, rad, METAL)
					if near:
						var yy := y0 + 9.0
						while yy < ry1:
							parts.collide = false
							parts.tube(base + Vector3.UP * (yy - 0.5), base + Vector3.UP * (yy + 0.5), rad * 1.3, RUST)
							parts.collide = true
							parts.box(wall_pt + normal * (rad + 0.4) * 0.5 + Vector3.UP * yy, _sz(s, rad + 0.4, 0.6, 0.5), METAL.darkened(0.3), Parts.METAL)
							yy += 9.0
		# Нависающий объём в толще мегаструктуры: не "пентхаус", а тяжёлый блок под поясом.
		if cons.y > 0.0:
			if true:
				var w := cons.y
				var u := cons.x
				var yb := cons.z
				var h := y1 - 2.0 - yb
				var c := origin + along * u + Vector3.UP * (yb + h * 0.5) + normal * relief_max * 0.5
				parts.box(c, _sz(s, relief_max, h, w), tint.darkened(0.3), Parts.PANEL, 0.4, 0.15, 0.6)
				for side: float in [-0.4, 0.4]:
					var foot := origin + along * (u + w * side) + Vector3.UP * (yb - 10.0)
					parts.beam(foot, foot + normal * (relief_max - 0.6) + Vector3.UP * 10.0, 0.9, 0.9, METAL, Parts.METAL)
				# Лампа под консолью.
				parts.box(origin + along * u + Vector3.UP * (yb - 0.4) + normal * (relief_max - 1.0), _sz(s, 0.6, 0.3, 2.0), LAMP, Parts.LAMP)


static func _split(seg: Vector2, key: Vector2i, salt: int, out: Array[Vector2], depth: int) -> void:
	var w := seg.y - seg.x
	if depth >= 3 or w < 18.0 or (depth > 0 and P.r(key.x, key.y, salt * 7 + depth * 3 + out.size(), 230) < 0.3):
		out.append(seg)
		return
	var cut := seg.x + w * lerpf(0.3, 0.7, P.r(key.x, key.y, salt * 7 + depth * 3 + out.size(), 231))
	_split(Vector2(seg.x, cut), key, salt + 1, out, depth + 1)
	_split(Vector2(cut, seg.y), key, salt + 2, out, depth + 1)


## Размер бокса: depth — по нормали грани, w — вдоль грани.
static func _sz(s: Vector2i, depth: float, h: float, w: float) -> Vector3:
	return Vector3(depth, h, w) if s.x != 0 else Vector3(w, h, depth)


static func _near_lift(l: Dictionary, s: Vector2i, span: float, u: float, clearance: float) -> bool:
	if l.lift_side != s:
		return false
	var m := lerpf(0.3, 0.6, float(l.lift_shift) * 0.5 + 0.5) * (span * 0.5 - 6.0)
	return absf(absf(u) - m) < clearance


## Венчающий пояс верхнего объёма. Он полностью ниже кровельной плоскости,
## слегка утоплен в стену и не создаёт отдельной коллизии.
static func _crown(
	parts: Parts,
	s: Vector2i,
	origin: Vector3,
	normal: Vector3,
	hi: float,
	span: float,
	relief_max: float,
	tint: Color
) -> void:
	if span < 8.0:
		return

	var d := minf(relief_max, CROWN_DEPTH)
	var h := minf(CROWN_H, 3.0)
	var y := hi - CROWN_TOP_GAP - h * 0.5

	# 8 см внутрь стены убирают совпадение внутренней грани пояса
	# с основной плоскостью фасада.
	var center := origin + Vector3.UP * y + normal * (d * 0.5 - 0.08)

	# Венец визуальный: не добавляем тонкую ступень в физику фасада.
	var old_collide := parts.collide
	parts.collide = false
	parts.box(
		center,
		_sz(s, d, h, span - 4.0),
		tint.darkened(0.24),
		Parts.CONCRETE
	)
	parts.collide = old_collide


## Вертикальный шов на всю высоту грани: читается на сотнях метров, вяжет подбашни секций
## в один монолит вместо стопки отдельных мини-башен. Не зависит от разбивки на секции.
static func _ribs(parts: Parts, key: Vector2i, seed: int, s: Vector2i, l: Dictionary, origin: Vector3, along: Vector3, normal: Vector3, lo: float, hi: float, span: float, relief_max: float, tint: Color) -> void:
	if hi - lo < 30.0 or P.r(key.x, key.y, seed, 250) > 0.7:
		return
	var n := 1 + int(P.r(key.x, key.y, seed, 251) < 0.3)
	var d := minf(relief_max, 2.2)
	for i in n:
		var u := lerpf(-span * 0.5 + 6.0, span * 0.5 - 6.0, P.r(key.x, key.y, seed * 3 + i, 252))
		if _near_lift(l, s, span, u, 7.0):
			continue
		var w := lerpf(2.0, 3.6, P.r(key.x, key.y, seed * 3 + i, 253))
		parts.box(origin + along * u + Vector3.UP * (lo + hi) * 0.5 + normal * d * 0.5, _sz(s, d, hi - lo, w), tint.darkened(0.22), Parts.CONCRETE)


## Технический пояс на всю ширину грани: горизонтальная связь, которая вяжет куски секции
## в одну массу вместо отдельных надстроек.
static func _belt(parts: Parts, key: Vector2i, seed: int, s: Vector2i, origin: Vector3, normal: Vector3, lo: float, hi: float, span: float, relief_max: float, tint: Color) -> void:
	if hi - lo < 40.0 or P.r(key.x, key.y, seed, 254) > 0.65:
		return
	var y := lerpf(lo + 15.0, hi - 15.0, P.r(key.x, key.y, seed, 255))
	var d := minf(relief_max, 1.8)
	parts.box(origin + Vector3.UP * y + normal * d * 0.5, _sz(s, d, 2.0, span - 4.0), tint.darkened(0.18), Parts.CONCRETE)
