class_name BuildingGen
extends RefCounted
## Генератор ЗДАНИЙ из каталога модулей (ModuleCatalog). Одно здание = логически цельная постройка
## на участке 24×24 м (или 48×48 м для круглого узла): основание на опорах, корпус из GLB-модулей,
## вертикальная связь (лифт / стремянки / лестница), кровля и ПОРТЫ — стандартные точки стыковки
## (позиция, направление, высота пола), через которые здание потом сшивается с соседями.
##
## Здание — чистая функция (kind, seed): повторный вызов даёт ту же геометрию.
## Все GLB без коллизии, поэтому несущая масса дублируется коллизионными коробками (batch.box(.., null, true)).
##
## Виды: corpus (корпус на плите), tower (башня: лифт-ядро + залы-ярусы из фасадных панелей),
##       hub (круглый узел), stair_node (лестничный узел между ярусами).

const _Grid := preload("res://world/gen/WorldGrid.gd")
const _PlayableCity := preload("res://world/gen/PlayablePostalCity.gd")
const _Skyline := preload("res://world/gen/PostalSkyline.gd")
const _Mats := preload("res://world/WorldMaterials.gd")
const _Batch := preload("res://core/WorldBatch.gd")
const _Cat := preload("res://world/gen/ModuleCatalog.gd")
const _CB := preload("res://world/gen/CellBuilder.gd")
const _LadderScene := preload("res://world/interactables/Ladder.tscn")
const _ElevatorScene := preload("res://world/interactables/IndustrialElevator.tscn")

const KINDS: Array[String] = ["corpus", "tower", "hub", "stair_node", "sorting_hall", "vault_station"]
const COLOSSUS_KINDS: Array[String] = ["colossus_arch", "colossus_spire", "colossus_leviathan"]
const DIRS: Array[Vector3] = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)]
const PLOT := 24.0
const TIER := 8.0
const PORT_W := 4.0
const SLAB_T := 1.0
const PYLON := 3.0


## Возвращает {node, ports:[{pos,dir,level}], ladders, elevators, stats, kind, size}.
## stage — до какой ступени сборки строить (1 = каркас … 5 = готовое здание); нужен стенду «как строится здание».
static func build(parent: Node3D, kind: String, seed_value: int, origin: Vector3, stage: int = 99) -> Dictionary:
	var node := Node3D.new()
	node.name = "Building_%s_%d" % [kind, seed_value]
	node.position = origin
	parent.add_child(node)
	var batch := _Batch.new()
	batch.near_range = 360.0
	var ctx := {"node": node, "ports": [], "ladders": [], "elevators": [], "modules": [], "stage": stage, "seed": seed_value, "size": Vector3(PLOT, TIER, PLOT)}
	match kind:
		"corpus":
			_corpus(batch, ctx)
		"tower":
			_tower(batch, ctx)
		"hub":
			_hub(batch, ctx)
		"stair_node":
			_stair_node(batch, ctx)
		"sorting_hall":
			_sorting_hall(batch, ctx)
		"vault_station":
			_vault_station(batch, ctx)
	var stats: Dictionary = batch.commit(node)
	ctx["stats"] = stats
	ctx["kind"] = kind
	return ctx


## Ступень сборки достигнута?
static func _at(ctx: Dictionary, n: int) -> bool:
	return int(ctx["stage"]) >= n


# ---------------------------------------------------------------- corpus

## Корпус: плита 24×24 на 4 опорах, 4-этажный блок (a/b/l/util) по центру с поворотом по хешу,
## обход 3 м вокруг с парапетом и проёмами-портами, стремянка на кровлю, машинный блок на кровле.
static func _corpus(batch, ctx: Dictionary) -> void:
	var h := _Grid.hash3(Vector3i(int(ctx["seed"]), 1, 0), 71)
	var ids: Array[String] = ["block_a", "block_b", "block_l", "block_util"]
	var id := ids[h % ids.size()]
	var info: Dictionary = _Cat.info(id)
	var face: Vector3 = DIRS[(h >> 4) % 4]
	(ctx["modules"] as Array).append(id)
	(ctx["modules"] as Array).append("face%d" % ((h >> 4) % 4))
	var yaw: float = _Batch.yaw_to(Vector3(0, 0, 1), face)
	var basis := Basis(Vector3.UP, yaw)
	var size: Vector3 = info["size"]
	var body_h := size.y * 0.97
	ctx["size"] = Vector3(PLOT, body_h, PLOT)
	_base_deck(batch, Rect2(-12, -12, 24, 24), 0.0, true)
	if not _at(ctx, 2):
		return
	batch.model(str(info["path"]), Vector3.ZERO, float(info["scale"]), Vector3(0, 0, 1), face, _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	if str(info.get("notch", "")) == "+x+z":
		# Г-образный корпус: вырез 1/3×1/3 в углу +X/+Z модели.
		var w := size.x
		var d := size.z
		_local_box(batch, basis, Vector3(0, body_h * 0.5, -d / 6.0), Vector3(w, body_h, d * 2.0 / 3.0))
		_local_box(batch, basis, Vector3(-w / 6.0, body_h * 0.5, d / 3.0), Vector3(w * 2.0 / 3.0, body_h, d / 3.0))
	else:
		batch.box(Vector3(0, body_h * 0.5, 0), _rot_size(basis, size, body_h), null, true)
	if not _at(ctx, 3):
		return
	_edge_ports(batch, ctx, Rect2(-12, -12, 24, 24), 0.0)
	for d_port in DIRS:
		batch.box(d_port * 11.5 + Vector3(0, 0.05, 0), _rot_dir_size(d_port, 3.6, 0.1, 0.3), _Mats.emissive_amber(), false)
	if not _at(ctx, 4):
		return
	# Стремянка на кровлю с обратной от двери стороны + машинный блок и мачта на кровле.
	var ladder_dir := face
	if bool(info.get("door", false)) and info.has("door_side"):
		ladder_dir = -(basis * (info["door_side"] as Vector3))
	var half := maxf(size.x, size.z) * 0.5
	_add_ladder(ctx, Vector3(ladder_dir.x, 0, ladder_dir.z) * (half + 0.7), body_h + 0.5)
	var roof := body_h
	# Сначала строим надстройку: её верхняя отметка — единственная опора для
	# машинного блока. Иначе Almeida-масса перекрывала агрегат на исходной кровле.
	# Надстройка по 3D-грамматике Almeida (пирамидально сужающаяся кверху: expand_lim <= 0.90, без висящих без опоры верхних ярусов).
	var tet_top := _almeida_tetris_mass(batch, int(ctx["seed"]) * 13 + 7, Rect2(-7.8, -7.8, 15.6, 15.6), roof, 2, 8.0, 16.0, 0.70, 0.90, 4.0)
	var mach_info: Dictionary = _Cat.info("mach_a" if h % 2 == 0 else "mach_b")
	batch.model(str(mach_info["path"]), Vector3(-3.0, tet_top + 0.05, -3.0), 3.2, Vector3(0, 0, 1), face, _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), true)
	ctx["size"] = Vector3(PLOT, tet_top + 4.0, PLOT)
	batch.box(Vector3(4.0, tet_top + 3.0, 4.0), Vector3(0.3, 6.0, 0.3), _Mats.dark_steel(), false)
	batch.box(Vector3(4.0, tet_top + 6.1, 4.0), Vector3(0.9, 0.3, 0.3), _Mats.emissive_red(), false)


# ---------------------------------------------------------------- tower

## Башня: лифт-ядро (двери -X на высотах ярусов 0/8/16), три зала-яруса 24×24. Ступени сборки:
##  1 основание и ядро: плита на 4 пилонах со связями + центральное лифт-ядро;
##  2 несущий каркас: перекрытия 3 ярусов, угловые пилястры, лифт, стремянки и внутренний свет;
##  3 оболочка: фасадные панели 10 м по периметру каждого яруса + пояса-карнизы;
##  4 порты и балконы: рамы проёмов 4 м, выносные балконы на консолях и ограждения (12 портов);
##  5 кровля и огни: кровельный парапет, машинный агрегат и янтарная навигационная подсветка.
static func _tower(batch, ctx: Dictionary) -> void:
	var seed_value := int(ctx["seed"])
	var core: Dictionary = _Cat.info("lift_core")
	(ctx["modules"] as Array).append("lift_core")
	var core_size: Vector3 = core["size"]
	var tiers := 3
	var roof_y := float(tiers) * TIER
	var wall_h := TIER - SLAB_T
	ctx["size"] = Vector3(PLOT, roof_y + 2.0, PLOT)
	_base_deck(batch, Rect2(-12, -12, 24, 24), 0.0, true)
	batch.model(str(core["path"]), Vector3.ZERO, float(core["scale"]), Vector3(-1, 0, 0), Vector3(-1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	batch.box(Vector3(0, core_size.y * 0.5, 0), core_size, null, true)
	var elev_c := Vector2(-7.4, 7.4)
	var core_rect := Rect2(-core_size.x * 0.5, -core_size.z * 0.5, core_size.x, core_size.z)
	var elev_rect := Rect2(elev_c.x - 3.0, elev_c.y - 3.0, 6.0, 6.0)
	if not _at(ctx, 2):
		return
	for t in range(1, tiers + 1):
		var y := float(t) * TIER
		var holes: Array[Rect2] = [core_rect, elev_rect]
		var lad_xz := _tower_ladder_xz(t - 1)
		holes.append(Rect2(lad_xz.x - 1.1, lad_xz.y - 1.1, 2.2, 2.2))
		_CB._slab_with_holes_mat(batch, Vector3(0, y, 0), Rect2(-12, -12, 24, 24), holes, _Mats.concrete(), SLAB_T, true)
		_CB._hole_guard(batch, Vector3(0, y, 0), Vector3(elev_c.x, 0, elev_c.y), 6.0)
		_CB._hole_guard(batch, Vector3(0, y, 0), Vector3(lad_xz.x, 0, lad_xz.y), 2.2)
		for s2: float in [-1.0, 1.0]:
			batch.box(Vector3(s2 * 11.4, y - 1.45, 0), Vector3(1.2, 0.9, 24), _Mats.concrete_dark(), false)
			batch.box(Vector3(0, y - 1.45, s2 * 11.4), Vector3(24, 0.9, 1.2), _Mats.concrete_dark(), false)
	for t in tiers:
		var y0 := float(t) * TIER
		# Угловые пилястры держат перекрытие и закрывают стыки панелей на углах.
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				batch.box(Vector3(sx * 11.3, y0 + wall_h * 0.5, sz * 11.3), Vector3(1.7, wall_h, 1.7), _Mats.concrete_dark(), true)
		for lp: Vector3 in [Vector3(-6, 0, -6), Vector3(6, 0, 6)]:
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(lp.x, y0 + TIER - 2.0, lp.z)
			lamp.light_color = Color(1.0, 0.78, 0.5)
			lamp.light_energy = 1.6
			lamp.omni_range = 16.0
			lamp.shadow_enabled = false
			(ctx["node"] as Node3D).add_child(lamp)
		var lxz := _tower_ladder_xz(t)
		_add_ladder(ctx, Vector3(lxz.x, y0, lxz.y), TIER + 0.5)
	_add_elevator(ctx, Vector3(elev_c.x, 0, elev_c.y), float(tiers) * TIER)
	if not _at(ctx, 3):
		return
	var panel_gal: Dictionary = _Cat.info("panel_gallery")
	var panel_dr: Dictionary = _Cat.info("panel_door")
	var brk_info: Dictionary = _Cat.info("bracket")
	(ctx["modules"] as Array).append_array(["panel_gallery", "panel_door"])
	for t in tiers:
		var y0 := float(t) * TIER
		for i in 4:
			var dir := DIRS[i]
			for sgn: float in [-1.0, 1.0]:
				var side := Vector3(-dir.z, 0, dir.x) * sgn
				var center := dir * 10.4 + side * 7.0
				var use_door := ((i + t + seed_value + int(sgn > 0)) % 3 == 0)
				var pm: Dictionary = panel_dr if use_door else panel_gal
				_place_fit(batch, pm, Vector3(center.x, y0, center.z), dir, 10.0, wall_h)
				if use_door:
					# Дверь в центре panel_door НЕ блокируем коллизией: оставляем проход 2.6 м посередине панели.
					for s_col: float in [-1.0, 1.0]:
						batch.box(center + side * (s_col * 3.2) + Vector3(0, y0 + wall_h * 0.5, 0) + dir * 0.8, _rot_dir_size(dir, 3.6, wall_h, 1.6), null, true)
				else:
					batch.box(center + Vector3(0, y0 + wall_h * 0.5, 0) + dir * 0.8, _rot_dir_size(dir, 10.0, wall_h, 1.6), null, true)
		# Цоколь-пояс под панелями и карниз над ними — читаемая граница яруса.
		batch.box(Vector3(0, y0 + 0.2, 0), Vector3(23.2, 0.4, 23.2), _Mats.concrete_dark(), false)
		batch.box(Vector3(0, y0 + wall_h + 0.1, 0), Vector3(23.6, 0.3, 23.6), _Mats.concrete_dark(), false)
	if not _at(ctx, 4):
		return
	for t in tiers:
		var y0 := float(t) * TIER
		for i in 4:
			var dir := DIRS[i]
			for sgn: float in [-1.0, 1.0]:
				var side2 := Vector3(-dir.z, 0, dir.x) * sgn
				batch.box(dir * 11.2 + side2 * (PORT_W * 0.5 + 0.2) + Vector3(0, y0 + 3.0, 0), _rot_dir_size(dir, 0.4, 6.0, 1.6), _Mats.concrete_dark(), false)
			batch.box(dir * 11.2 + Vector3(0, y0 + 6.2, 0), _rot_dir_size(dir, PORT_W + 1.0, 0.7, 1.6), _Mats.concrete_dark(), false)
			# Сплошной балкон-галерея шириной 20.4 м вдоль всего фасада: проходит прямо ПЕРЕД боковыми дверями panel_door (±7 м) и центральным портом (0 м)!
			var bal := dir * 14.0
			var gal_span := 20.4
			batch.box(Vector3(bal.x, y0 - 0.5, bal.z), _rot_dir_size(dir, gal_span, 1.0, 4.0), _Mats.concrete(), true)
			# Несущие консоли и кронштейны bracket под всем балконом (в центре и под дверями ±7 м).
			for x_sup: float in [-8.2, -2.6, 2.6, 8.2]:
				var sd := Vector3(-dir.z, 0, dir.x) * x_sup
				batch.box(dir * 12.6 + sd + Vector3(0, y0 - 1.5, 0), _rot_dir_size(dir, 0.6, 2.0, 2.8), _Mats.concrete_dark(), false)
			if y0 > 0.5:
				for s_brk: float in [-7.0, 7.0]:
					var b_sd := Vector3(-dir.z, 0, dir.x) * s_brk
					batch.model(str(brk_info["path"]), dir * 12.2 + b_sd + Vector3(0, y0 - 2.4, 0), float(brk_info["scale"]) * 0.65, Vector3(-1, 0, 0), dir, _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
			# Внешнее ограждение балкона-галереи (с проёмом 4 м в центре под стыковочный порт) и торцевые перила.
			var along_face := absf(dir.z) > 0.5
			_CB._parapet_run(batch, dir * 15.86 + Vector3(0, y0, 0), along_face, -gal_span * 0.5, gal_span * 0.5, [Vector2(-PORT_W * 0.5, PORT_W * 0.5)])
			for sgn3: float in [-1.0, 1.0]:
				var sd2 := Vector3(-dir.z, 0, dir.x) * sgn3
				_CB._parapet_run(batch, Vector3(0, y0, 0) + sd2 * (gal_span * 0.5 - 0.14) + dir * 14.0, absf(dir.x) > 0.5, -2.0, 2.0, [])
			(ctx["ports"] as Array).append({"pos": Vector3(dir.x, 0, dir.z) * 16.0 + Vector3(0, y0, 0), "dir": dir, "level": y0})
	if not _at(ctx, 5):
		return
	for t in tiers:
		var y0 := float(t) * TIER
		for i in 4:
			var dir := DIRS[i]
			batch.box(dir * 11.0 + Vector3(0, y0 + 5.6, 0), _rot_dir_size(dir, 2.4, 0.14, 0.3), _Mats.emissive_amber(), false)
			batch.box(dir * 9.4 + Vector3(0, y0 + TIER - 1.6, 0), _rot_dir_size(dir, 10.0, 0.12, 0.3), _Mats.emissive_amber(), false)
			batch.box(dir * 15.6 + Vector3(0, y0 + 0.05, 0), _rot_dir_size(dir, 3.6, 0.1, 0.3), _Mats.emissive_amber(), false)
	_roof_parapet(batch, Rect2(-12, -12, 24, 24), roof_y, [elev_rect.grow(0.0)])
	# Сначала строим верхнюю массу, затем ставим агрегат на её фактическую кровлю.
	# Это сохраняет деталь видимой и не оставляет её внутри процедурного объёма.
	# Надстройка по 3D-грамматике Almeida (пирамидально сужается кверху: expand_lim = 0.88 <= 1.0):
	var tow_top := _almeida_tetris_mass(batch, seed_value * 19 + 3, Rect2(-3.5, -10.5, 14.0, 15.0), roof_y, 2, 8.0, 16.0, 0.70, 0.88, 4.0)
	var mach_info: Dictionary = _Cat.info("mach_b")
	batch.model(str(mach_info["path"]), Vector3(6.0, tow_top + 0.05, -6.0), 3.0, Vector3(0, 0, 1), Vector3(-1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), true)
	ctx["size"] = Vector3(PLOT, tow_top + 2.0, PLOT)


static func _tower_ladder_xz(tier_index: int) -> Vector2:
	return Vector2(7.4, -7.4) if tier_index % 2 == 0 else Vector2(7.4, 7.4)


# ---------------------------------------------------------------- hub

## Круглый узел Ø36 м: модель сама даёт кольцо-палубу с зубцами, 4 ноги и шпиль; замеры (probe_radial.gd) —
## ходибельный уровень кольца на 0.563 высоты модели. Ступени сборки:
##  1 основание: модель кольца на 4 ногах + 4 пилона от ног до земли;
##  2 палуба и консоли: невидимая коллизия-восьмиугольник ровно по верху кольца модели, 4 консоли-порта до края;
##  3 ограждения консолей и подсветка;
##  4 стремянка с земли.
## Видимую палубу НЕ рисуем (она закрывала кольцо модели) — кольцо и есть палуба, зубцы 0.5 м — декор.
const HUB_DECK_LEVEL := 0.563
static func _hub(batch, ctx: Dictionary) -> void:
	var info: Dictionary = _Cat.info("hub_round")
	(ctx["modules"] as Array).append("hub_round")
	var s := float(info["scale"])
	var size: Vector3 = info["size"]
	var deck_y := 8.0
	var base_y := deck_y - size.y * HUB_DECK_LEVEL
	var mat: Material = _Mats.concrete()
	ctx["size"] = Vector3(48, deck_y + 10.0, 48)
	batch.model(str(info["path"]), Vector3(0, base_y, 0), s, Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	# Ноги модели стоят на радиусе ≈0.76 от центра по диагоналям: продлеваем их пилонами до земли (-24 м).
	var leg := size.x * 0.5 * 0.76 / sqrt(2.0)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			batch.box(Vector3(sx * leg, base_y * 0.5 - 12.0, sz * leg), Vector3(PYLON, 24.0 + absf(base_y), PYLON), _Mats.concrete_dark(), true)
			# Оголовок пилона под опору кольца модели.
			batch.box(Vector3(sx * leg, base_y + 0.4, sz * leg), Vector3(PYLON + 1.0, 1.2, PYLON + 1.0), _Mats.concrete_dark(), false)
	# Связи между пилонами на середине высоты: опоры работают как рама, а не как 4 отдельных столба.
	var tie_y := -12.0
	for st: float in [-1.0, 1.0]:
		batch.box(Vector3(0, tie_y, st * leg), Vector3(leg * 2.0, 1.4, 1.2), _Mats.concrete_dark(), true)
		batch.box(Vector3(st * leg, tie_y, 0), Vector3(1.2, 1.4, leg * 2.0), _Mats.concrete_dark(), true)
	if not _at(ctx, 2):
		return
	# Видимый стальной настил внутри кольца: 12-угольник R=13.4 м (6 полос через 30°), целиком внутри обода.
	for i_seg in 6:
		var ang_seg := float(i_seg) * PI / 6.0
		batch.box(Vector3(0, deck_y - 0.14, 0), Vector3(25.8, 0.2, 6.9), _Mats.floor_lane(), false, Basis(Vector3.UP, ang_seg))
	# Коллизия палубы: восьмиугольник Ø≈27 по верху кольца.
	var deck_r := 13.5
	batch.box(Vector3(0, deck_y - 0.4, 0), Vector3(deck_r * 1.8, 0.8, deck_r * 1.8), null, true)
	batch.box(Vector3(0, deck_y - 0.4, 0), Vector3(deck_r * 1.8, 0.8, deck_r * 1.8), null, true, Basis(Vector3.UP, PI * 0.25))
	for d in DIRS:
		var along_x := absf(d.x) > 0.5
		var from := 12.0
		var to := 24.0
		var mid := (from + to) * 0.5
		if d.is_equal_approx(Vector3(0, 0, 1)):
			# +Z-консоль с проёмом под лестницу с нижней площадки: плита из частей вокруг проёма 2.2×2.2 в (0, 18).
			var hz := 18.0
			batch.box(Vector3(0, deck_y - 0.5, (from + hz - 1.1) * 0.5), Vector3(6.0, 1.0, hz - 1.1 - from), mat, true)
			batch.box(Vector3(0, deck_y - 0.5, (hz + 1.1 + to) * 0.5), Vector3(6.0, 1.0, to - hz - 1.1), mat, true)
			for sg2: float in [-1.0, 1.0]:
				batch.box(Vector3(sg2 * 2.05, deck_y - 0.5, hz), Vector3(1.9, 1.0, 2.2), mat, true)
		else:
			batch.box(d * mid + Vector3(0, deck_y - 0.5, 0), _rot_dir_size(d, 6.0, 1.0, to - from), mat, true)
		# Ребро жёсткости и пилон-опора на конце консоли.
		batch.box(d * mid + Vector3(0, deck_y - 1.4, 0), _rot_dir_size(d, 1.2, 0.8, to - from), _Mats.concrete_dark(), false)
		(ctx["ports"] as Array).append({"pos": d * 24.0 + Vector3(0, deck_y, 0), "dir": d, "level": deck_y})
	if not _at(ctx, 3):
		return
	for d in DIRS:
		var along_x := absf(d.x) > 0.5
		var perp := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
		for sg: float in [-1.0, 1.0]:
			_rail_arm(batch, d, sg * 2.86, deck_y, 13.5, 24.0)
		batch.box(d * 23.4 + Vector3(0, deck_y + 0.05, 0), _rot_dir_size(d, 4.0, 0.1, 0.3), _Mats.emissive_amber(), false)
		# Ограждение между консолью и кольцом закрывает торцы зубцов на подходе.
	if not _at(ctx, 4):
		return
	# Нижний ярус на уровне 0 симметричен: квадратная галерея между 4 пилонами и 4 языка-консоли
	# (порты уровня 0 на всех сторонах); со стороны +Z язык ведёт к стремянке на верхнюю палубу.
	var gal_w := 4.0
	var gal_len := leg * 2.0 + PYLON
	for s4: float in [-1.0, 1.0]:
		batch.box(Vector3(0, -0.5, s4 * leg), Vector3(gal_len, 1.0, gal_w), mat, true)
		batch.box(Vector3(s4 * leg, -0.5, 0), Vector3(gal_w, 1.0, gal_len), mat, true)
		batch.box(Vector3(0, -1.45, s4 * leg), Vector3(gal_len, 0.9, 1.2), _Mats.concrete_dark(), false)
		batch.box(Vector3(s4 * leg, -1.45, 0), Vector3(1.2, 0.9, gal_len), _Mats.concrete_dark(), false)
		# Ограждение галереи по внешней кромке (наружу от пилонов), без проёмов у языков.
		_CB._parapet_run(batch, Vector3(0, 0.0, s4 * (leg + gal_w * 0.5 - 0.14)), true, -gal_len * 0.5, gal_len * 0.5, [Vector2(-3.2, 3.2)])
		_CB._parapet_run(batch, Vector3(s4 * (leg + gal_w * 0.5 - 0.14), 0.0, 0), false, -gal_len * 0.5, gal_len * 0.5, [Vector2(-3.2, 3.2)])
	for d2 in DIRS:
		var a2 := absf(d2.x) > 0.5
		var p2 := Vector3(0, 0, 1) if a2 else Vector3(1, 0, 0)
		var from2 := leg + gal_w * 0.5 - 0.5
		var to2 := 21.0
		batch.box(d2 * ((from2 + to2) * 0.5) + Vector3(0, -0.5, 0), _rot_dir_size(d2, 6.0, 1.0, to2 - from2), mat, true)
		batch.box(d2 * ((from2 + to2) * 0.5) + Vector3(0, -1.4, 0), _rot_dir_size(d2, 1.2, 0.8, to2 - from2), _Mats.concrete_dark(), false)
		for sg3: float in [-1.0, 1.0]:
			_rail_arm(batch, d2, sg3 * 2.86, 0.0, from2, to2)
		batch.box(d2 * (to2 - 0.4) + Vector3(0, 0.05, 0), _rot_dir_size(d2, 4.0, 0.1, 0.3), _Mats.emissive_amber(), false)
		(ctx["ports"] as Array).append({"pos": d2 * to2, "dir": d2, "level": 0.0})
	_CB._hole_guard(batch, Vector3(0, deck_y, 0), Vector3(0, 0, 18.0), 2.2)
	_add_ladder(ctx, Vector3(0, 0, 18.0), deck_y + 0.5)


# ---------------------------------------------------------------- stair node

## Лестничный узел (stair_node):
##  * Модуль raw_4864655c7f.glb масштабирован так (height = 10.4 м), чтобы:
##      - нижняя площадка и нижняя дверь №1 (x = -3.4, z = +4.9) находились ровно на уровне 0.0..0.3 м;
##      - средняя площадка, средняя дверь №2 (x = -2.9, z = -1.4) и боковая дверь №3 (x = +5.3, z = -1.5)
##        находились ровно на высоте 1-го этажа (y = 4.0 м);
##      - верхняя площадка и верхняя дверь №4 (x = +1.1, z = -8.4) выходили ровно на высоту верхнего моста (y = 8.0 м)!
##  * Все 4 двери в меше raw_4864655c7f.glb открыты (_open_stair_doors в MegaMeshLib.gd), не перекрыты стенами,
##    и перед КАЖДОЙ дверью на её точной отметке (0 м, 4 м, 8 м) расположена собственная площадка/балкон/пристройка.
##  * От seed зависят процедурные вариации боковых пристроек, навесов, кранов и ступенчатой башни.
static func _stair_node(batch, ctx: Dictionary) -> void:
	var seed_value := int(ctx["seed"])
	var variant := posmod(seed_value, 3)
	var info: Dictionary = _Cat.info("stair")
	var brk: Dictionary = _Cat.info("bracket")
	var pgal: Dictionary = _Cat.info("panel_gallery")
	(ctx["modules"] as Array).append("stair")
	var size: Vector3 = info["size"]
	var s := float(info["scale"])
	var rise := float(info["rise"])
	ctx["size"] = Vector3(PLOT, size.y, PLOT)
	_base_deck(batch, Rect2(-12, -12, 24, 24), 0.0, true)
	if not _at(ctx, 2):
		return
	batch.model(str(info["path"]), Vector3.ZERO, s, Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	# Коллизия: ступенчатый пандус по оси подъёма (низ +Z на 0 м -> средняя площадка 4 м -> верх -Z на 8 м), без глухих стен поверх боковых дверей!
	var zl := size.z * 0.5 - 2.0
	var zh := -size.z * 0.5 + 2.0
	var run := zl - zh
	var ang := atan2(rise, run)
	var len := sqrt(run * run + rise * rise)
	var mid := Vector3(0, rise * 0.5 - 0.25, (zl + zh) * 0.5)
	batch.box(mid, Vector3(size.x - 2.4, 0.5, len), null, true, Basis(Vector3.RIGHT, ang))
	if not _at(ctx, 3):
		return
	# 1. Верхняя площадка на отметке y = 8.0 м (-Z): примыкает ВПЛОТНУЮ снаружи к порогу верхней двери №4 (z = -8.42, y = 8.0 м),
	#    не врезаясь внутрь марша и не вися ниже двери!
	batch.box(Vector3(0.0, rise - 0.45, -10.2), Vector3(19.6, 0.9, 3.6), _Mats.concrete(), true)
	batch.box(Vector3(0.0, rise - 0.45, -12.75), Vector3(PORT_W + 2.0, 0.9, 1.6), _Mats.concrete(), true)
	_CB._parapet_run(batch, Vector3(-6.4, rise, -11.86), true, -3.4, 3.4, [])
	_CB._parapet_run(batch, Vector3(6.4, rise, -11.86), true, -3.4, 3.4, [])
	# 2. Боковой балкон на отметке y = 4.0 м (+X): стоит РОВНО ПЕРЕД боковой дверью №3 (x = +5.3, z = -1.5, y = 4.0 м)!
	var mid_y := 4.0
	batch.box(Vector3(8.0, mid_y - 0.4, -1.6), Vector3(5.4, 0.8, 7.6), _Mats.concrete(), true)
	for z_brk: float in [-3.8, 0.6]:
		batch.model(str(brk["path"]), Vector3(6.4, mid_y - 2.1, z_brk), float(brk["scale"]) * 0.72, Vector3(-1, 0, 0), Vector3(1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
	_CB._parapet_run(batch, Vector3(10.56, mid_y, -1.6), false, -3.8, 3.8, [])
	_CB._parapet_run(batch, Vector3(8.0, mid_y, 2.06), true, -2.6, 2.6, [])
	# Марш-пандус с бокового балкона +4.0 м (+X) на верхнюю площадку +8.0 м (-Z):
	var r_len := sqrt(5.2 * 5.2 + 4.0 * 4.0)
	var r_ang := atan2(4.0, 5.2)
	batch.box(Vector3(8.0, 6.0 - 0.35, -6.8), Vector3(3.2, 0.7, r_len), _Mats.concrete_dark(), true, Basis(Vector3.RIGHT, r_ang))
	batch.box(Vector3(9.45, 6.65, -6.8), Vector3(0.22, 1.05, r_len), _Mats.steel(), false, Basis(Vector3.RIGHT, r_ang))
	# 3. Площадка и несущий боковой блок на отметке y = 0..8.0 м (-X): прямо ЗА нижней дверью №1 (y = 0 м) и средней дверью №2 (y = 4.0 м).
	#    Ширина нижнего опорного блока 5.4 × 7.2 м (X = -10.6..-5.2, Z = -8.6..-1.4), с открытыми арочными проходами на y = 0 м и y = 4 м,
	#    чтобы верхняя башня (4.6 × 5.8 м на y = 8..16 м) опиралась на массивное основание шире себя (никаких нависаний в воздухе!).
	batch.box(Vector3(-5.6, mid_y - 0.4, -5.0), Vector3(9.6, 0.8, 6.8), _Mats.concrete(), true)
	batch.box(Vector3(-7.9, rise - 0.45, -5.0), Vector3(5.4, 0.9, 7.2), _Mats.concrete(), true)
	for sz_wall: float in [-8.1, -1.9]:
		batch.box(Vector3(-7.9, 4.0, sz_wall), Vector3(5.2, 8.0, 1.0), _Mats.concrete_dark(), true)
	_place_fit(batch, pgal, Vector3(-10.3, 0.0, -5.0), Vector3(-1, 0, 0), 6.8, 4.0)
	_place_fit(batch, pgal, Vector3(-10.3, 4.0, -5.0), Vector3(-1, 0, 0), 6.8, 4.0)
	_CB._parapet_run(batch, Vector3(-10.26, mid_y, -5.0), false, -3.4, 3.4, [])
	# Ограждения по краю нижней плиты 0 м (с проёмом 4 м на +Z) и вдоль верхнего мостика (-Z).
	_CB._parapet_run(batch, Vector3(0, 0.0, 12.0 - 0.14), true, -12.0, 12.0, [Vector2(-PORT_W * 0.5, PORT_W * 0.5)])
	_CB._parapet_run(batch, Vector3(0, 0.0, -12.0 + 0.14), true, -12.0, 12.0, [])
	for sg: float in [-1.0, 1.0]:
		_CB._parapet_run(batch, Vector3(sg * (12.0 - 0.14), 0.0, 0), false, -12.0, 12.0, [])
		_CB._parapet_run(batch, Vector3(sg * ((PORT_W + 2.0) * 0.5 - 0.14), rise, 0), false, -13.5, -11.8, [])
		batch.box(Vector3(sg * (PORT_W * 0.5 + 0.9), 0.5, 12.0), Vector3(0.3, 1.0, 2.0), _Mats.steel(), false)
	(ctx["ports"] as Array).append({"pos": Vector3(0, 0, 12.0), "dir": Vector3(0, 0, 1), "level": 0.0})
	(ctx["ports"] as Array).append({"pos": Vector3(0, rise, -13.5), "dir": Vector3(0, 0, -1), "level": rise})
	if not _at(ctx, 4):
		return
	batch.box(Vector3(0, 0.05, 11.6), Vector3(3.6, 0.1, 0.3), _Mats.emissive_amber(), false)
	batch.box(Vector3(0, rise + 0.05, -13.1), Vector3(3.6, 0.1, 0.3), _Mats.emissive_amber(), false)
	# 4. Процедурные вариации модуля stair_node по seed (3 разных архитектурных обвеса вокруг лестницы, строго сужающихся кверху):
	if variant == 0:
		# Вариант А: ступенчатая диспетчерская башня над левым опорным крылом (основание 4.6×5.8 м строго уже нижнего крыла 5.4×7.2 м!).
		var st_top0 := _almeida_tetris_mass(batch, seed_value * 23 + 11, Rect2(-10.2, -7.9, 4.6, 5.8), rise, 2, 4.0, 8.0, 0.72, 0.86, 3.0)
		ctx["size"] = Vector3(PLOT, st_top0, PLOT)
	elif variant == 1:
		# Вариант Б: портальная крановая эстакада span_gantry над узлом + грузовые клети на средней палубе + сигнальная башня.
		var span_g: Dictionary = _Cat.info("span_gantry")
		var rcage: Dictionary = _Cat.info("prop_rack_cage")
		for sx_c: float in [-9.8, 9.8]:
			for sz_c: float in [-8.2, 6.2]:
				batch.box(Vector3(sx_c, 6.2, sz_c), Vector3(1.4, 12.4, 1.4), _Mats.dark_steel(), false)
			batch.box(Vector3(sx_c, 12.6, -1.0), Vector3(1.2, 0.9, 16.0), _Mats.concrete_dark(), false)
		batch.model(str(span_g["path"]), Vector3(0.0, 11.4, -2.0), float(span_g["scale"]) * 0.86, Vector3(0, 0, 1), Vector3(1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
		batch.model(str(rcage["path"]), Vector3(-7.6, mid_y, -6.2), float(rcage["scale"]) * 0.85, Vector3(0, 0, 1), Vector3(1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
		var st_top1 := _almeida_tetris_mass(batch, seed_value * 29 + 7, Rect2(-10.2, -7.9, 4.6, 5.8), rise, 2, 4.0, 12.0, 0.72, 0.86, 3.0)
		ctx["size"] = Vector3(PLOT, maxf(14.0, st_top1), PLOT)
	else:
		# Вариант В: портальная арка с консолями bracket на южном входе (+Z), почтовые секции и релейный пост наверху.
		var mbox: Dictionary = _Cat.info("panel_mailboxes")
		for sx_p: float in [-4.8, 4.8]:
			batch.box(Vector3(sx_p, 4.2, 9.8), Vector3(1.2, 8.4, 1.4), _Mats.concrete_dark(), true)
			batch.model(str(brk["path"]), Vector3(sx_p, 5.8, 9.1), float(brk["scale"]) * 0.65, Vector3(-1, 0, 0), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
		batch.box(Vector3(0.0, 8.0, 9.8), Vector3(11.4, 1.1, 1.8), _Mats.concrete(), false)
		batch.box(Vector3(0.0, 7.35, 9.8), Vector3(8.2, 0.14, 0.4), _Mats.emissive_amber(), false)
		batch.model(str(mbox["path"]), Vector3(-8.2, 0.0, 2.4), 0.72, Vector3(0, 0, 1), Vector3(1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
		var st_top2 := _almeida_tetris_mass(batch, seed_value * 31 + 19, Rect2(-10.2, -7.9, 4.6, 5.8), rise, 2, 4.0, 8.0, 0.74, 0.86, 3.0)
		ctx["size"] = Vector3(PLOT, st_top2, PLOT)


# ---------------------------------------------------------------- sorting hall

## Сортировочно-крановый павильон (24×24 м, 2 яруса, 6 портов):
##  1 основание: плита на 4 пилонах + ферменное подбрюшье platform_sorting.glb;
##  2 крановая эстакада и антресоль +8 м: боковые устои, верхний мост-антресоль вдоль Z и ферма span_gantry;
##  3 конвейерный зал, стеллажи-клети raw_9ad7fc4023, консольные краны raw_b6d15a43a4 и 6 портов;
##  4 стремянка на антресоль, будка диспетчера и навигационные огни.
static func _sorting_hall(batch, ctx: Dictionary) -> void:
	var h := _Grid.hash3(Vector3i(int(ctx["seed"]), 5, 0), 83)
	var under: Dictionary = _Cat.info("sorting_under")
	var span: Dictionary = _Cat.info("span_gantry")
	var brk: Dictionary = _Cat.info("bracket")
	var rack: Dictionary = _Cat.info("prop_rack_cage")
	(ctx["modules"] as Array).append_array(["sorting_under", "span_gantry", "bracket", "prop_rack_cage"])
	ctx["size"] = Vector3(PLOT, 18.0, PLOT)
	_base_deck(batch, Rect2(-12, -12, 24, 24), 0.0, true)
	batch.model(str(under["path"]), Vector3(0, -0.8, 0), float(under["scale"]), Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 1.0, 0.5), false)
	if not _at(ctx, 2):
		return
	# Четыре боковых пилона-портала несут антресоль +8 м и продольные подкрановые балки на +14.2 м.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			batch.box(Vector3(sx * 9.8, 7.6, sz * 8.2), Vector3(2.0, 15.2, 2.2), _Mats.concrete_dark(), true)
		batch.box(Vector3(sx * 9.8, 14.4, 0.0), Vector3(1.8, 1.2, 19.2), _Mats.dark_steel(), false)
	for sz_b: float in [-1.0, 1.0]:
		batch.box(Vector3(0.0, 14.4, sz_b * 8.2), Vector3(21.4, 1.1, 1.6), _Mats.concrete_dark(), false)
	# Антресольный мост на уровне 8 м вдоль оси Z (ширина 8 м, с люком под стремянку в (-2.4, 6.0)).
	var mez_holes: Array[Rect2] = [Rect2(-3.5, 4.9, 2.2, 2.2)]
	_CB._slab_with_holes_mat(batch, Vector3(0, TIER, 0), Rect2(-4.2, -12.0, 8.4, 24.0), mez_holes, _Mats.concrete(), SLAB_T, true)
	_CB._hole_guard(batch, Vector3(0, TIER, 0), Vector3(-2.4, 0, 6.0), 2.2)
	for sx2: float in [-1.0, 1.0]:
		_CB._parapet_run(batch, Vector3(sx2 * 4.06, TIER, 0), false, -12.0, 12.0, [])
	# Подвесная крановая ферма span_gantry на высоте 11.2 м вдоль оси Z, опирающаяся на портальные балки.
	batch.model(str(span["path"]), Vector3(0, 11.2, 0), float(span["scale"]), Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	if not _at(ctx, 3):
		return
	# Боковые стены-экраны и мощные подкосы bracket под антресолью +8 м (проход 6 м в центре полностью свободен).
	for sx3: float in [-1.0, 1.0]:
		for sz3: float in [-1.0, 1.0]:
			batch.box(Vector3(sx3 * 10.6, 3.8, sz3 * 7.2), Vector3(1.2, 7.6, 5.2), _Mats.facade(), true)
		var face_dir := Vector3(sx3, 0, 0)
		batch.model(str(brk["path"]), Vector3(sx3 * 4.4, 4.2, 0), float(brk["scale"]) * 0.9, Vector3(-1, 0, 0), face_dir, _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
		batch.model(str(rack["path"]), Vector3(sx3 * 7.2, 0.0, -5.5 if (h % 2 == 0) else 5.5), float(rack["scale"]), Vector3(0, 0, 1), Vector3(-sx3, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	batch.model("res://assets/models/props/conveyor_belt.glb", Vector3(-6.2, 0.0, 0.0), 0.9, Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	_edge_ports(batch, ctx, Rect2(-12, -12, 24, 24), 0.0)
	for dz_p: float in [-1.0, 1.0]:
		(ctx["ports"] as Array).append({"pos": Vector3(0, TIER, dz_p * 12.0), "dir": Vector3(0, 0, dz_p), "level": TIER})
	if not _at(ctx, 4):
		return
	_add_ladder(ctx, Vector3(-2.4, 0.0, 6.0), TIER + 0.5)
	batch.model("res://assets/models/props/courier_booth.glb", Vector3(6.8, 0.0, -6.2), 1.0, Vector3(0, 0, 1), Vector3(-1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	for d_p in DIRS:
		batch.box(d_p * 11.5 + Vector3(0, 0.05, 0), _rot_dir_size(d_p, 3.6, 0.1, 0.3), _Mats.emissive_amber(), false)
	for dz_p2: float in [-1.0, 1.0]:
		batch.box(Vector3(0, TIER + 0.05, dz_p2 * 11.5), Vector3(3.6, 0.1, 0.3), _Mats.emissive_amber(), false)
	# Боковая асимметричная тетрис-башня диспетчерской по Almeida над одним из крыльев павильона (зависит от seed).
	var wing_x := -7.5 if (h & 1) == 0 else 1.5
	var sh_top := _almeida_tetris_mass(batch, int(ctx["seed"]) * 31 + 5, Rect2(wing_x, -7.5, 6.5, 15.0), 15.0, 2, 4.0, 12.0, 0.72, 0.88, 4.0)
	ctx["size"] = Vector3(PLOT, maxf(18.0, sh_top), PLOT)


# ---------------------------------------------------------------- vault station

## Сводчатый транзитный вокзал (24×24 м, 2 яруса, 6 портов):
##  1 основание: плита на 4 пилонах + угловые устои свода;
##  2 арочный неф: порталы tunnel_arch_portal, сводчатые рёбра ceiling_rib_arch и перекрытие +8 м;
##  3 боковые абонентские стены numbered_mailbox_wall_module, фасадные панели и 6 портов;
##  4 архивные стеллажи raw_dc9885102a, верстак raw_e676285b3d, стремянка и огни.
static func _vault_station(batch, ctx: Dictionary) -> void:
	var rib: Dictionary = _Cat.info("vault_rib")
	var portal: Dictionary = _Cat.info("vault_portal")
	var mbox: Dictionary = _Cat.info("panel_mailboxes")
	var arack: Dictionary = _Cat.info("prop_rack_archive")
	var wbench: Dictionary = _Cat.info("prop_workbench")
	(ctx["modules"] as Array).append_array(["vault_rib", "vault_portal", "panel_mailboxes", "prop_rack_archive", "prop_workbench"])
	ctx["size"] = Vector3(PLOT, 16.5, PLOT)
	_base_deck(batch, Rect2(-12, -12, 24, 24), 0.0, true)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			batch.box(Vector3(sx * 9.6, 4.0, sz * 9.6), Vector3(2.6, 8.0, 2.6), _Mats.concrete_dark(), true)
	if not _at(ctx, 2):
		return
	for z_rib: float in [-6.5, 0.0, 6.5]:
		batch.model(str(rib["path"]), Vector3(0, 0.0, z_rib), float(rib["scale"]), Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	for sz_p: float in [-1.0, 1.0]:
		batch.model(str(portal["path"]), Vector3(0, 0.0, sz_p * 10.2), float(portal["scale"]), Vector3(0, 0, 1), Vector3(0, 0, sz_p), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	# Перекрытие второго яруса +8 м с люком под стремянку в (7.2, -7.2) и ребристым бруталистским сводом наверху.
	var roof_holes: Array[Rect2] = [Rect2(6.1, -8.3, 2.2, 2.2)]
	_CB._slab_with_holes_mat(batch, Vector3(0, TIER, 0), Rect2(-12, -12, 24, 24), roof_holes, _Mats.concrete(), SLAB_T, true)
	_CB._hole_guard(batch, Vector3(0, TIER, 0), Vector3(7.2, 0, -7.2), 2.2)
	var pgal: Dictionary = _Cat.info("panel_gallery")
	for sx_v: float in [-1.0, 1.0]:
		batch.box(Vector3(sx_v * 5.2, TIER + 2.8, 0.0), Vector3(0.9, 5.6, 17.6), _Mats.facade_warm(), false)
		for z_pg: float in [-4.5, 4.5]:
			batch.model(str(pgal["path"]), Vector3(sx_v * 5.7, TIER + 2.8, z_pg), float(pgal["scale"]) * 0.85, Vector3(0, 0, 1), Vector3(sx_v, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
		batch.box(Vector3(sx_v * 5.75, TIER + 4.8, 0.0), Vector3(0.18, 0.42, 14.0), _Mats.emissive_amber_dim(), false)
	batch.box(Vector3(0, TIER + 5.7, 0), Vector3(11.6, 0.7, 18.4), _Mats.concrete(), false)
	batch.box(Vector3(0, TIER + 6.5, 0), Vector3(7.6, 1.1, 16.4), _Mats.concrete_dark(), false)
	for z_arch: float in [-7.6, -3.8, 0.0, 3.8, 7.6]:
		batch.box(Vector3(0, TIER + 3.2, z_arch), Vector3(12.6, 6.4, 0.85), _Mats.concrete_dark(), false)
		batch.box(Vector3(0, TIER + 6.6, z_arch), Vector3(9.2, 1.4, 0.95), _Mats.dark_steel(), false)
	var model: Dictionary = _Cat.info("mach_a")
	if not model.get("ok", false):
		return
	batch.model(str(model["path"]), Vector3(0, TIER + 7.1, 0), float(model["scale"]), Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	if not _at(ctx, 3):
		return
	for sx2: float in [-1.0, 1.0]:
		for sz2: float in [-1.0, 1.0]:
			batch.box(Vector3(sx2 * 10.2, 3.6, sz2 * 6.4), Vector3(1.0, 7.2, 5.0), _Mats.facade_warm(), true)
		batch.model(str(mbox["path"]), Vector3(sx2 * 9.2, 0.0, 5.8), 0.75, Vector3(0, 0, 1), Vector3(-sx2, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	_edge_ports(batch, ctx, Rect2(-12, -12, 24, 24), 0.0)
	# На верхнем ярусе (+8 м) парапет с двумя портами по ±X (обход вокруг фонаря свода).
	for s_top: float in [-1.0, 1.0]:
		_CB._parapet_run(batch, Vector3(s_top * (12.0 - 0.14), TIER, 0), false, -12.0, 12.0, [Vector2(-PORT_W * 0.5, PORT_W * 0.5)])
		_CB._parapet_run(batch, Vector3(0, TIER, s_top * (12.0 - 0.14)), true, -12.0, 12.0, [])
		(ctx["ports"] as Array).append({"pos": Vector3(s_top * 12.0, TIER, 0), "dir": Vector3(s_top, 0, 0), "level": TIER})
	if not _at(ctx, 4):
		return
	batch.model(str(arack["path"]), Vector3(-7.4, 0.0, -5.8), float(arack["scale"]), Vector3(0, 0, 1), Vector3(1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	batch.model(str(wbench["path"]), Vector3(7.0, 0.0, 5.8), float(wbench["scale"]), Vector3(0, 0, 1), Vector3(-1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	_add_ladder(ctx, Vector3(7.2, 0.0, -7.2), TIER + 0.5)
	for d_p in DIRS:
		batch.box(d_p * 11.5 + Vector3(0, 0.05, 0), _rot_dir_size(d_p, 3.6, 0.1, 0.3), _Mats.emissive_amber(), false)
	for sx_p: float in [-1.0, 1.0]:
		batch.box(Vector3(sx_p * 11.5, TIER + 0.05, 0), Vector3(0.3, 0.1, 3.6), _Mats.emissive_amber(), false)
	var vs_top := _almeida_tetris_mass(batch, int(ctx["seed"]) * 37 + 9, Rect2(-5.5, -8.0, 11.0, 16.0), TIER + 7.1, 2, 4.0, 12.0, 0.72, 0.88, 4.0)
	ctx["size"] = Vector3(PLOT, vs_top, PLOT)


# ---------------------------------------------------------------- colossal superstructures

## Строит сверхструктуру большого масштаба (70–150 м) для эффекта грандиозности:
##   colossus_arch      — Надвратный Колос-Арка (две мегаопоры + висящий станционный монолит 78 м на высоте +44 м);
##   colossus_spire     — Циклопическая Опора-Цитадель (ствол 150 м с консольными бастионами и кранами);
##   colossus_leviathan — Подвесной Терминал-Левиафан (консольный мегаблок над бездной с фермами и огнями).
static func build_colossus(parent: Node3D, kind: String, seed_value: int, origin: Vector3) -> Dictionary:
	var node := Node3D.new()
	node.name = "Colossus_%s_%d" % [kind, seed_value]
	node.position = origin
	parent.add_child(node)
	var batch := _Batch.new()
	batch.near_range = 420.0
	var cdark: Material = _Mats.concrete_dark()
	var conc: Material = _Mats.concrete()
	var fac: Material = _Mats.facade()
	var fac_w: Material = _Mats.facade_warm()
	var dsteel: Material = _Mats.dark_steel()
	var amber: Material = _Mats.emissive_amber()
	var amber_d: Material = _Mats.emissive_amber_dim()
	var cyan: Material = _Mats.emissive_cyan()
	var red: Material = _Mats.emissive_red()
	var span_info: Dictionary = _Cat.info("span_gantry")
	var light_span: Dictionary = _Cat.info("span_light")
	var brk_info: Dictionary = _Cat.info("bracket")
	var ring_info: Dictionary = _Cat.info("hub_round")
	var blk_a: Dictionary = _Cat.info("block_a")
	var blk_b: Dictionary = _Cat.info("block_b")
	var dome_info: Dictionary = _Cat.info("lift_core")
	var sz := Vector3(104.0, 96.0, 72.0)
	match kind:
		"colossus_arch":
			# Две циклопические парные опоры-башни по краям (x = ±44 м) и нависающий станционный колосс-арка на высоте +38..+88 м.
			for sx: float in [-1.0, 1.0]:
				var px := sx * 44.0
				# Расширенная ступенчатая база опоры (-25..+12 м) и ребристый ствол (+12..+84 м).
				batch.box(Vector3(px, -8.0, 0.0), Vector3(16.0, 34.0, 20.0), cdark, false)
				batch.box(Vector3(px, 36.0, 0.0), Vector3(12.5, 64.0, 16.0), fac, false)
				for rz: float in [-6.8, 0.0, 6.8]:
					batch.box(Vector3(px, 34.0, rz), Vector3(14.2, 86.0, 2.0), cdark, false)
				for y_collar: float in [8.0, 24.0, 40.0, 56.0, 72.0]:
					batch.box(Vector3(px, y_collar, 0.0), Vector3(15.4, 1.8, 18.2), dsteel, false)
					batch.box(Vector3(px - sx * 7.8, y_collar + 1.2, 0.0), Vector3(0.3, 0.4, 12.0), amber_d, false)
				# Встроенные жилые/технические модули block_a/block_b и консольные кронштейны bracket на стволе опоры.
				batch.model(str(blk_a["path"]), Vector3(px - sx * 4.5, 16.0, 0.0), float(blk_a["scale"]) * 0.95, Vector3(0, 0, 1), Vector3(-sx, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
				batch.model(str(brk_info["path"]), Vector3(px - sx * 7.2, 34.0, 0.0), float(brk_info["scale"]) * 1.6, Vector3(-1, 0, 0), Vector3(-sx, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
				batch.box(Vector3(px, 84.0, 0.0), Vector3(14.0, 8.0, 17.5), cdark, false)
				batch.box(Vector3(px, 89.0, 0.0), Vector3(2.0, 1.4, 2.0), red, false)
			# Двухъярусный ферменный мост под брюхом колосса (y = 35..42 м) из высокодетализированных ферм span_gantry и span_light.
			for z_off: float in [-9.5, 9.5]:
				batch.box(Vector3(0.0, 39.5, z_off), Vector3(88.0, 2.6, 3.6), dsteel, false)
				for x_seg: float in [-24.0, 0.0, 24.0]:
					batch.model(str(span_info["path"]), Vector3(x_seg, 35.2, z_off), float(span_info["scale"]), Vector3(0, 0, 1), Vector3(1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
					batch.model(str(light_span["path"]), Vector3(x_seg, 33.8, z_off), float(light_span["scale"]), Vector3(0, 0, 1), Vector3(1, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
					batch.model("res://assets/models/props/hanging_cables.glb", Vector3(x_seg, 33.5, z_off), 1.35, Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 1.0, 0.5), false)
				batch.box(Vector3(0.0, 38.0, z_off), Vector3(72.0, 0.35, 0.7), amber, false)
			# Надвратный станционный монолит (68×32×26 м на высоте +41..+78 м) с ребристым бруталистским фасадом и стыковочным кольцом снизу.
			batch.box(Vector3(0.0, 56.0, 0.0), Vector3(68.0, 28.0, 24.0), fac, false)
			batch.box(Vector3(0.0, 72.5, 0.0), Vector3(52.0, 9.0, 20.0), cdark, false)
			for rx: float in [-28.0, -18.0, -9.0, 0.0, 9.0, 18.0, 28.0]:
				batch.box(Vector3(rx, 56.5, 0.0), Vector3(2.2, 31.0, 26.2), cdark, false)
			for ry: float in [46.0, 54.0, 62.0, 69.0]:
				batch.box(Vector3(0.0, ry, 0.0), Vector3(70.0, 1.4, 25.4), dsteel, false)
				for sz_w: float in [-1.0, 1.0]:
					var w_mat: Material = cyan if int(ry) == 54 else amber_d
					batch.box(Vector3(0.0, ry + 2.2, sz_w * 12.1), Vector3(58.0, 0.65, 0.3), w_mat, false)
			for sx_m: float in [-18.0, 18.0]:
				batch.model(str(blk_b["path"]), Vector3(sx_m, 42.0, 7.5), float(blk_b["scale"]) * 1.15, Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
				batch.model(str(blk_a["path"]), Vector3(sx_m, 42.0, -7.5), float(blk_a["scale"]) * 1.15, Vector3(0, 0, 1), Vector3(0, 0, -1), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
			batch.model(str(ring_info["path"]), Vector3(0.0, 38.5, 0.0), float(ring_info["scale"]) * 0.9, Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
			batch.model(str(dome_info["path"]), Vector3(0.0, 77.0, 0.0), float(dome_info["scale"]) * 1.6, Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
		"colossus_spire":
			sz = Vector3(76.0, 142.0, 76.0)
			# Центральный 140-метровый ствол-цитадель с контрфорсами, тремя кольцевыми галереями hub_ring и консольными кранами.
			batch.box(Vector3(0.0, 42.0, 0.0), Vector3(18.0, 134.0, 18.0), fac, false)
			for sx_s: float in [-1.0, 1.0]:
				for sz_s: float in [-1.0, 1.0]:
					batch.box(Vector3(sx_s * 9.5, 34.0, sz_s * 9.5), Vector3(4.5, 118.0, 4.5), cdark, false)
					batch.box(Vector3(sx_s * 13.0, -4.0, sz_s * 13.0), Vector3(6.5, 42.0, 6.5), cdark, false)
			for y_ring: float in [24.0, 54.0, 84.0]:
				var r_sc := 1.05 if y_ring < 60.0 else 0.82
				batch.model(str(ring_info["path"]), Vector3(0.0, y_ring, 0.0), float(ring_info["scale"]) * r_sc, Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
				batch.box(Vector3(0.0, y_ring + 3.5, 0.0), Vector3(24.0 * r_sc, 2.2, 24.0 * r_sc), dsteel, false)
			for d_sp in DIRS:
				batch.model(str(blk_a["path"]), d_sp * 10.5 + Vector3(0, 28.0, 0), float(blk_a["scale"]), Vector3(0, 0, 1), d_sp, _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
				batch.model(str(blk_b["path"]), d_sp * 9.5 + Vector3(0, 58.0, 0), float(blk_b["scale"]) * 0.9, Vector3(0, 0, 1), d_sp, _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
				batch.model(str(brk_info["path"]), d_sp * 14.0 + Vector3(0, 50.0, 0), float(brk_info["scale"]) * 1.7, Vector3(-1, 0, 0), d_sp, _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
				batch.model(str(span_info["path"]), d_sp * 18.0 + Vector3(0, 82.0, 0), float(span_info["scale"]) * 0.85, Vector3(0, 0, 1), d_sp, _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
				batch.box(d_sp * 12.5 + Vector3(0, 26.5, 0), _rot_dir_size(d_sp, 12.0, 0.5, 0.8), amber, false)
				batch.box(d_sp * 11.5 + Vector3(0, 56.5, 0), _rot_dir_size(d_sp, 10.0, 0.5, 0.8), cyan, false)
			batch.model(str(dome_info["path"]), Vector3(0.0, 109.0, 0.0), float(dome_info["scale"]) * 2.0, Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
			batch.box(Vector3(0.0, 124.0, 0.0), Vector3(2.4, 22.0, 2.4), dsteel, false)
			batch.box(Vector3(0.0, 136.0, 0.0), Vector3(2.8, 1.6, 2.8), red, false)
		_:
			# colossus_leviathan: консольный мегатерминал с сортировочным подбрюшьем, парными пилонами и подвесной ротондой.
			sz = Vector3(88.0, 86.0, 88.0)
			for sx_l: float in [-1.0, 1.0]:
				batch.box(Vector3(sx_l * 24.0, 16.0, -18.0), Vector3(10.5, 82.0, 12.5), cdark, false)
				batch.box(Vector3(sx_l * 24.0, 38.0, -4.0), Vector3(8.5, 14.0, 36.0), dsteel, false)
				batch.model(str(span_info["path"]), Vector3(sx_l * 24.0, 32.0, 4.0), float(span_info["scale"]) * 1.25, Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
				batch.model(str(light_span["path"]), Vector3(sx_l * 24.0, 30.2, 6.0), float(light_span["scale"]) * 1.2, Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
			batch.model("res://assets/models/chunks/platform_sorting.glb", Vector3(0.0, 32.0, 4.0), 1.6, Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 1.0, 0.5), false)
			batch.box(Vector3(0.0, 48.0, 2.0), Vector3(58.0, 24.0, 36.0), fac_w, false)
			batch.box(Vector3(0.0, 62.5, 0.0), Vector3(44.0, 8.0, 28.0), cdark, false)
			for rx_l: float in [-24.0, -12.0, 0.0, 12.0, 24.0]:
				batch.box(Vector3(rx_l, 48.0, 2.0), Vector3(2.2, 26.0, 38.4), cdark, false)
			for ry_l: float in [39.0, 47.0, 55.0]:
				batch.box(Vector3(0.0, ry_l, 20.4), Vector3(52.0, 0.7, 0.4), amber if int(ry_l) != 47 else cyan, false)
			for sx_b: float in [-16.0, 16.0]:
				batch.model(str(blk_a["path"]), Vector3(sx_b, 36.0, 12.0), float(blk_a["scale"]) * 1.1, Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
				batch.model(str(brk_info["path"]), Vector3(sx_b, 30.0, 18.0), float(brk_info["scale"]) * 1.5, Vector3(-1, 0, 0), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
			batch.model(str(ring_info["path"]), Vector3(0.0, 28.0, 8.0), float(ring_info["scale"]) * 0.85, Vector3(0, 0, 1), Vector3(0, 0, 1), _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
			batch.box(Vector3(0.0, 69.0, 0.0), Vector3(2.4, 1.4, 2.4), red, false)
	var stats: Dictionary = batch.commit(node)
	return {"node": node, "kind": kind, "size": sz, "stats": stats}


# ---------------------------------------------------------------- port-to-port stitching & clusters

## Сшивает список построенных зданий [{res, origin}]:
##  * Находит встречные соосные порты (a.dir == -b.dir) на одном ярусе (|y_a - y_b| < 0.5) на дистанции 0..36 м
##    и строит между ними бесшовный мостовой переход (плита с коллизией, парапеты, стальные балки и ферма span_gantry).
##  * Все внешние (несшитые) порты автоматически закрывает защитным парапетом и консолью bracket,
##    чтобы ни один порт не обрывался в пустоту.
static func stitch_ports(parent: Node3D, entries: Array) -> Dictionary:
	var node := Node3D.new()
	node.name = "StitchedConnections"
	parent.add_child(node)
	var batch := _Batch.new()
	batch.near_range = 360.0
	var all_ports: Array = []
	for idx in entries.size():
		var e: Dictionary = entries[idx]
		var orig: Vector3 = e["origin"]
		var res: Dictionary = e["res"]
		for p in (res["ports"] as Array):
			all_ports.append({
				"b_idx": idx,
				"world_pos": orig + (p["pos"] as Vector3),
				"dir": p["dir"] as Vector3,
				"level": float(p["level"]),
				"used": false,
			})
	var bridges: Array = []
	var span_info: Dictionary = _Cat.info("span_gantry")
	var brk_info: Dictionary = _Cat.info("bracket")
	for i in all_ports.size():
		var pa: Dictionary = all_ports[i]
		if bool(pa["used"]):
			continue
		var best_j := -1
		var best_dist := 999.0
		var wa: Vector3 = pa["world_pos"]
		var da: Vector3 = pa["dir"]
		for j in range(i + 1, all_ports.size()):
			var pb: Dictionary = all_ports[j]
			if bool(pb["used"]) or int(pb["b_idx"]) == int(pa["b_idx"]):
				continue
			var db: Vector3 = pb["dir"]
			if da.dot(db) > -0.9:
				continue
			var wb: Vector3 = pb["world_pos"]
			if absf(wa.y - wb.y) > 0.5:
				continue
			var diff := wb - wa
			var forward := diff.dot(da)
			if forward < -0.5 or forward > 36.0:
				continue
			var lateral := (diff - da * forward).length()
			if lateral > 1.5:
				continue
			if forward < best_dist:
				best_dist = forward
				best_j = j
		if best_j >= 0:
			pa["used"] = true
			all_ports[best_j]["used"] = true
			var wb2: Vector3 = all_ports[best_j]["world_pos"]
			var mid := (wa + wb2) * 0.5
			var gap := maxf(0.0, best_dist)
			var along_x := absf(da.x) > 0.5
			var perp := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
			if gap <= 1.2:
				# Прямой стык порт-в-порт: стальной порог-накладка и двойная янтарная полоса.
				batch.box(mid + Vector3(0, -0.48, 0), _rot_dir_size(da, PORT_W + 1.6, 0.96, 2.4), _Mats.concrete(), true)
				batch.box(mid + Vector3(0, 0.04, 0), _rot_dir_size(da, PORT_W, 0.06, 1.4), _Mats.floor_lane(), false)
			else:
				# Мостовой пролёт между портами двух зданий.
				batch.box(mid + Vector3(0, -0.5, 0), _rot_dir_size(da, PORT_W + 1.6, 1.0, gap + 1.6), _Mats.concrete(), true)
				batch.box(mid + Vector3(0, 0.03, 0), _rot_dir_size(da, 2.4, 0.05, gap + 0.8), _Mats.floor_lane(), false)
				for sg_b: float in [-1.0, 1.0]:
					batch.box(mid + perp * (sg_b * 2.2) + Vector3(0, -1.4, 0), _rot_dir_size(da, 0.55, 0.9, gap + 1.2), _Mats.dark_steel(), false)
					_CB._parapet_run(batch, mid + perp * (sg_b * ((PORT_W + 1.6) * 0.5 - 0.14)), along_x, -gap * 0.5, gap * 0.5, [])
				if gap >= 8.0:
					var sc_span := gap / 24.0 * float(span_info["scale"])
					batch.model(str(span_info["path"]), mid + Vector3(0, -0.2, 0), sc_span, Vector3(0, 0, 1), da, _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
			bridges.append({"from": wa, "to": wb2, "mid": mid, "length": gap, "level": wa.y})
	# Внешние несшитые порты закрываем защитным парапетом, чтобы курьер не шагнул в пропасть.
	var sealed := 0
	for p_rem in all_ports:
		if bool(p_rem["used"]):
			continue
		sealed += 1
		var wp: Vector3 = p_rem["world_pos"]
		var dp: Vector3 = p_rem["dir"]
		var along_p := absf(dp.z) > 0.5
		_CB._parapet_run(batch, wp - dp * 0.14, along_p, -PORT_W * 0.5 - 0.2, PORT_W * 0.5 + 0.2, [])
		batch.model(str(brk_info["path"]), wp + Vector3(0, -2.2, 0), float(brk_info["scale"]) * 0.75, Vector3(-1, 0, 0), dp, _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	var stats: Dictionary = batch.commit(node)
	return {"node": node, "bridges": bridges, "sealed_ports": sealed, "stats": stats}


## Собирает связный квартал-ансамбль из всех 6 типов зданий around центрального Круглого Узла (hub)
## + сшивает их по портам на ярусах 0 м и 8 м + возводит над кварталом сверхструктуру colossus_arch.
static func build_cluster(parent: Node3D, seed_value: int, origin: Vector3 = Vector3.ZERO, with_superstructure: bool = true) -> Dictionary:
	var root_node := Node3D.new()
	root_node.name = "Cluster_%d" % seed_value
	root_node.position = origin
	parent.add_child(root_node)
	# Центральный узел (48×48 м, порты на ±24 м на ярусах 0 и 8 м; нижние языки на ±21 м)
	# и 6 зданий вокруг него, состыкованных по осям ±X и ±Z:
	#   +X (x=48):  tower (3 яруса, порты на ±16 м -> зазор 8 м до узла на уровнях 0 и 8 м!)
	#   -X (x=-48): sorting_hall (2 яруса, порты на ±12 м -> зазор 12 м до узла!)
	#   -Z (z=-48): vault_station (2 яруса, порты на ±12 м -> зазор 12 м до узла!)
	#   +Z (z=48):  corpus (порт на ±12 м -> зазор 12 м до нижнего языка узла!)
	#   Дополнительно: stair_node и второй corpus сбоку, сшитые с tower и vault_station!
	var layout := [
		{"kind": "hub", "pos": Vector3(0, 0, 0), "seed": seed_value},
		{"kind": "tower", "pos": Vector3(48, 0, 0), "seed": seed_value + 1},
		{"kind": "vault_station", "pos": Vector3(-48, 0, 0), "seed": seed_value + 2},
		{"kind": "sorting_hall", "pos": Vector3(0, 0, -48), "seed": seed_value + 3},
		{"kind": "stair_node", "pos": Vector3(0, 0, 45), "seed": seed_value + 4},
		{"kind": "corpus", "pos": Vector3(48, 0, -48), "seed": seed_value + 5},
		{"kind": "corpus", "pos": Vector3(-48, 0, -48), "seed": seed_value + 6},
		{"kind": "corpus", "pos": Vector3(0, 0, 78), "seed": seed_value + 7},
	]
	var entries: Array = []
	for item in layout:
		var b_res: Dictionary = build(root_node, str(item["kind"]), int(item["seed"]), item["pos"])
		entries.append({"res": b_res, "origin": item["pos"], "kind": item["kind"]})
	var stitch_res: Dictionary = stitch_ports(root_node, entries)
	var colossus_res: Dictionary = {}
	if with_superstructure:
		colossus_res = build_colossus(root_node, "colossus_arch", seed_value, Vector3(0, 0, -24))
	return {
		"node": root_node,
		"buildings": entries,
		"stitch": stitch_res,
		"colossus": colossus_res,
		"size": Vector3(132.0, 92.0, 120.0),
	}


# ---------------------------------------------------------------- Almeida 3D «Ruled by Utopia» Tetris + Bricks

## Строит 3D-надстройку или мегабашню по алгоритму Almeida et al., ICCC'25 («Ruled by Utopia»):
##  1. Основание секции (Rect2 в плоскости XZ) рекурсивно делится 2D split-грамматикой на основания башен.
##  2. Каждая башня вытягивается вверх на rand(min_h, max_h), кратно шагу этажа 4 м.
##  3. Башни, отстающие от самой высокой не более чем на 0.35·tallest, дотягиваются утопленным филлером (Figure 2),
##     а более низкие башни образуют уступы-террасы с парапетами.
##  4. Огибающая верхушек масштабируется на rand(contract_lim, expand_lim) (консольные свесы «тетрисом»!) -> следующая секция.
##  5. Все наружные стены каждой башни собираются ПО КИРПИЧИКАМ (сетка brick_w × 4 м) по 3D-шуму Симплекса (Figure 3):
##     выступающие жилые капсулы, сдвоенные глубокие окна, жалюзийные решётки, ленточные балконы, кессоны и GLB-модули.
static func _almeida_tetris_mass(
	batch,
	seed_val: int,
	start_rect: Rect2,
	y_start: float,
	num_sections: int,
	min_h: float,
	max_h: float,
	contract_lim: float,
	expand_lim: float,
	brick_w: float = 4.0,
	fast_megascale: bool = false,
	height_limit: float = INF,
	solid_core: bool = false
) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val * 7919 + 101
	var noise := FastNoiseLite.new()
	noise.seed = seed_val * 3571 + 37
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.055 if not fast_megascale else 0.028

	var cur_base := start_rect
	var y := y_start
	var min_lot := maxf(4.5, minf(start_rect.size.x, start_rect.size.y) * 0.34)
	var cdark: Material = _Mats.concrete_dark()
	var fac: Material = _Mats.facade()
	var fac_w: Material = _Mats.facade_warm()

	for sec in num_sections:
		var bases: Array[Rect2] = []
		_split_rect_2d(cur_base, rng, min_lot, bases)
		var heights: Array[float] = []
		var tallest := 4.0
		for _b in bases:
			var h := snappedf(rng.randf_range(min_h, max_h), 4.0)
			h = maxf(4.0, h)
			heights.append(h)
			tallest = maxf(tallest, h)
		if is_finite(height_limit):
			tallest = (height_limit - y) / float(num_sections - sec) - 0.7
			for i in heights.size():
				heights[i] = tallest * rng.randf_range(0.72, 0.97)
			heights[rng.randi_range(0, heights.size() - 1)] = tallest
		var top_union := Rect2()
		var has_top := false
		for i in bases.size():
			var b: Rect2 = bases[i]
			var h_tow: float = heights[i]
			var body_mat: Material = fac_w if ((i + sec + seed_val) % 3 == 0) else fac
			var bc := b.get_center()
			batch.box(Vector3(bc.x, y + h_tow * 0.5, bc.y), Vector3(b.size.x, h_tow, b.size.y), body_mat, solid_core)
			var final_h := h_tow
			if h_tow < tallest and (tallest - h_tow) <= tallest * 0.36:
				# Филлер (Almeida Fig. 2): чуть утопленный тёмный блок дотягивает башню до общей кровли секции.
				var fh := tallest - h_tow
				var fb := b.grow(-0.45)
				if fb.size.x > 2.0 and fb.size.y > 2.0:
					batch.box(Vector3(bc.x, y + h_tow + fh * 0.5, bc.y), Vector3(fb.size.x, fh, fb.size.y), cdark, solid_core)
				final_h = tallest
			else:
				# Терраса на уступе более низкой башни.
				batch.box(Vector3(bc.x, y + h_tow + 0.25, bc.y), Vector3(b.size.x + 0.3, 0.5, b.size.y + 0.3), cdark, false)
			# По-кирпичиковая сборка наружных граней башни по 3D Simplex-шуму.
			_populate_tetris_tower_bricks(batch, b, cur_base, y, h_tow, brick_w, noise, rng, fast_megascale)
			if final_h >= tallest - 0.1:
				top_union = top_union.merge(b) if has_top else b
				has_top = true
		if not has_top:
			top_union = cur_base
		# Масштабирование основания следующей секции: строгое пирамидальное сужение кверху (kx, kz <= 0.92),
		# чтобы верхние ярусы НИКОГДА не были шире нижних и всегда опирались на нижележащий объём!
		var eff_expand := minf(expand_lim, 0.92)
		var eff_contract := minf(contract_lim, eff_expand - 0.04)
		var kx := rng.randf_range(eff_contract, eff_expand)
		var kz := rng.randf_range(eff_contract, eff_expand)
		var nw := clampf(snappedf(top_union.size.x * kx, 1.0), minf(min_lot * 1.1, top_union.size.x * 0.94), top_union.size.x * 0.94)
		var nd := clampf(snappedf(top_union.size.y * kz, 1.0), minf(min_lot * 1.1, top_union.size.y * 0.94), top_union.size.y * 0.94)
		var max_sx := maxf(0.0, (top_union.size.x - nw) * 0.45)
		var max_sz := maxf(0.0, (top_union.size.y - nd) * 0.45)
		var ncx := top_union.get_center().x + rng.randf_range(-max_sx, max_sx)
		var ncz := top_union.get_center().y + rng.randf_range(-max_sz, max_sz)
		var next_base := Rect2(ncx - nw * 0.5, ncz - nd * 0.5, nw, nd)
		# Переходная плита-карниз между секциями и опорные контрфорсы на уступах.
		var sc := top_union.get_center()
		batch.box(Vector3(sc.x, y + tallest + 0.35, sc.y), Vector3(top_union.size.x + 0.5, 0.7, top_union.size.y + 0.5), cdark, false)
		y += tallest + 0.7
		cur_base = next_base
	return y


static func _split_rect_2d(r: Rect2, rng: RandomNumberGenerator, min_s: float, out: Array[Rect2], depth: int = 0) -> void:
	if depth >= 3:
		out.append(r)
		return
	var can_x := r.size.x >= 2.0 * min_s
	var can_z := r.size.y >= 2.0 * min_s
	if not can_x and not can_z:
		out.append(r)
		return
	var cut_x := can_x and (not can_z or r.size.x >= r.size.y or rng.randf() < 0.5)
	if cut_x:
		var c := clampf(snappedf(r.size.x * rng.randf_range(0.34, 0.66), 1.0), min_s, r.size.x - min_s)
		_split_rect_2d(Rect2(r.position.x, r.position.y, c, r.size.y), rng, min_s, out, depth + 1)
		_split_rect_2d(Rect2(r.position.x + c, r.position.y, r.size.x - c, r.size.y), rng, min_s, out, depth + 1)
	else:
		var cz := clampf(snappedf(r.size.y * rng.randf_range(0.34, 0.66), 1.0), min_s, r.size.y - min_s)
		_split_rect_2d(Rect2(r.position.x, r.position.y, r.size.x, cz), rng, min_s, out, depth + 1)
		_split_rect_2d(Rect2(r.position.x, r.position.y + cz, r.size.x, r.size.y - cz), rng, min_s, out, depth + 1)


## Заполняет видимые грани башни модулями-«кирпичиками» по 3D-шуму Симплекса (Almeida Figure 1 right & Figure 3).
static func _populate_tetris_tower_bricks(
	batch,
	b: Rect2,
	sec_rect: Rect2,
	y0: float,
	h_tow: float,
	brick_w: float,
	noise: FastNoiseLite,
	rng: RandomNumberGenerator,
	fast_megascale: bool
) -> void:
	var cdark: Material = _Mats.concrete_dark()
	var conc: Material = _Mats.concrete()
	var steel: Material = _Mats.steel()
	var dsteel: Material = _Mats.dark_steel()
	var win_dark: Material = _Mats.window_dark()
	var amber: Material = _Mats.emissive_amber()
	var amber_d: Material = _Mats.emissive_amber_dim()
	var cyan: Material = _Mats.emissive_cyan()
	var floor_step := 4.0 if not fast_megascale else 8.0
	var relief := 2.4 if fast_megascale else 1.0
	var rows := maxi(1, int(floor(h_tow / floor_step)))

	# Четыре грани башни: проверяем, выходит ли грань наружу секции.
	var faces := [
		{"normal": Vector3(0, 0, 1), "along_x": true, "span": b.size.x, "c": Vector3(b.get_center().x, 0, b.end.y), "vis": b.end.y >= sec_rect.end.y - 0.5},
		{"normal": Vector3(0, 0, -1), "along_x": true, "span": b.size.x, "c": Vector3(b.get_center().x, 0, b.position.y), "vis": b.position.y <= sec_rect.position.y + 0.5},
		{"normal": Vector3(1, 0, 0), "along_x": false, "span": b.size.y, "c": Vector3(b.end.x, 0, b.get_center().y), "vis": b.end.x >= sec_rect.end.x - 0.5},
		{"normal": Vector3(-1, 0, 0), "along_x": false, "span": b.size.y, "c": Vector3(b.position.x, 0, b.get_center().y), "vis": b.position.x <= sec_rect.position.x + 0.5},
	]
	for f in faces:
		if not bool(f["vis"]):
			continue
		var normal: Vector3 = f["normal"]
		var along_x: bool = f["along_x"]
		var span: float = f["span"]
		var tang := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
		var cols := maxi(1, int(floor(span / brick_w)))
		var cell_w := span / float(cols)
		for r in rows:
			var by := y0 + (float(r) + 0.5) * floor_step
			# Межэтажный пояс-карниз каждого яруса.
			batch.box(f["c"] + Vector3(0, y0 + float(r + 1) * floor_step - 0.15, 0) + normal * (0.18 * relief), _rot_dir_size(normal, span, 0.28, 0.36 * relief), cdark, false)
			for col in cols:
				var off_t := -span * 0.5 + (float(col) + 0.5) * cell_w
				var bp: Vector3 = f["c"] + tang * off_t + Vector3(0, by, 0)
				# Вертикальная пилястра между кирпичиками.
				if col > 0:
					var p_pos: Vector3 = f["c"] + tang * (-span * 0.5 + float(col) * cell_w) + Vector3(0, by, 0) + normal * (0.16 * relief)
					batch.box(p_pos, _rot_dir_size(normal, 0.28, floor_step, 0.32 * relief), cdark, false)
				var nv := noise.get_noise_3d(bp.x, bp.y, bp.z)
				var lit := rng.randf() < 0.16
				if nv < -0.28:
					# Кирпичик типа A: выступающая консольная жилая капсула / эркер («тетрис-кубик» на фасаде).
					var cap_d := 0.85 if not fast_megascale else 1.8
					batch.box(bp + normal * (cap_d * 0.5), _rot_dir_size(normal, cell_w * 0.84, floor_step * 0.78, cap_d), conc, false)
					batch.box(bp + normal * (cap_d + 0.05 * relief), _rot_dir_size(normal, cell_w * 0.58, floor_step * 0.36, 0.12 * relief), amber if lit else win_dark, false)
				elif nv < 0.02:
					# Кирпичик типа B: сдвоенная глубокая оконная ячейка с перемычкой и подоконником.
					for s_w: float in [-0.22, 0.22]:
						var wp := bp + tang * (s_w * cell_w)
						batch.box(wp + normal * (0.06 * relief), _rot_dir_size(normal, cell_w * 0.32, floor_step * 0.52, 0.12 * relief), amber_d if lit else win_dark, false)
					batch.box(bp + Vector3(0, floor_step * 0.28, 0) + normal * 0.22, _rot_dir_size(normal, cell_w * 0.82, 0.22, 0.44), cdark, false)
				elif nv < 0.28:
					# Кирпичик типа C: индустриальная вентиляционная решётка / жалюзийный блок.
					batch.box(bp + normal * (0.08 * relief), _rot_dir_size(normal, cell_w * 0.76, floor_step * 0.64, 0.16 * relief), dsteel, false)
					for s_fin: float in [-0.24, 0.0, 0.24]:
						batch.box(bp + tang * (s_fin * cell_w) + normal * (0.18 * relief), _rot_dir_size(normal, 0.18, floor_step * 0.66, 0.28 * relief), steel, false)
				else:
					# Кирпичик типа D: балконная лоджия с ограждением и ленточным светом.
					var bal_d := 0.70 if not fast_megascale else 1.4
					batch.box(bp + Vector3(0, -floor_step * 0.36, 0) + normal * (bal_d * 0.5), _rot_dir_size(normal, cell_w * 0.90, 0.26, bal_d), cdark, false)
					batch.box(bp + Vector3(0, -floor_step * 0.16, 0) + normal * (bal_d - 0.08), _rot_dir_size(normal, cell_w * 0.90, 0.38, 0.12), steel, false)
					var g_mat: Material = cyan if (lit and nv > 0.52) else (amber_d if lit else win_dark)
					batch.box(bp + Vector3(0, floor_step * 0.10, 0) + normal * (0.06 * relief), _rot_dir_size(normal, cell_w * 0.72, floor_step * 0.34, 0.12 * relief), g_mat, false)


# ---------------------------------------------------------------- City-Scale Megastructure («Человек как муравей»)

## Связный верхний город на трёх уровнях, с прежним кластером улиц у основания.
static func build_megacity(parent: Node3D, seed_value: int, origin: Vector3 = Vector3.ZERO) -> Dictionary:
	var root_node := Node3D.new()
	root_node.name = "MegaCity_%d" % seed_value
	root_node.position = origin
	parent.add_child(root_node)
	var cluster := build_cluster(root_node, seed_value, Vector3.ZERO, false)
	var city := _PlayableCity.build(root_node, seed_value)
	var skyline := _Skyline.build(root_node, seed_value, true, city["skyline_reservations"])
	var tower_tops: Array[Vector3] = city["tower_tops"]
	return {
		"node": root_node,
		"cluster": cluster,
		"megatowers": tower_tops.size(),
		"tower_tops": tower_tops,
		"stats": city["stats"],
		"size": city["size"],
		"upper_city": city,
		"skyline": skyline,
	}


## Ставит чётко читаемую фигуру курьера (рост 1.85 м) с заплечным почтовым контейнером,
## сигнальным маячком и тележкой mail_push_cart для наглядного контраста масштаба («человек как муравей»).
static func _place_human_courier_reference(batch, pos: Vector3) -> void:
	var dsteel: Material = _Mats.dark_steel()
	var steel: Material = _Mats.steel()
	var amber: Material = _Mats.emissive_amber()
	var cyan: Material = _Mats.emissive_cyan()
	# Ноги (0..0.88 м)
	batch.box(pos + Vector3(-0.13, 0.44, 0.0), Vector3(0.16, 0.88, 0.18), dsteel, false)
	batch.box(pos + Vector3(0.13, 0.44, 0.0), Vector3(0.16, 0.88, 0.18), dsteel, false)
	# Торс в плаще курьера (0.88..1.52 м) + руки
	batch.box(pos + Vector3(0.0, 1.20, 0.0), Vector3(0.46, 0.64, 0.26), steel, false)
	batch.box(pos + Vector3(-0.31, 1.16, -0.04), Vector3(0.14, 0.56, 0.16), dsteel, false)
	batch.box(pos + Vector3(0.31, 1.16, -0.04), Vector3(0.14, 0.56, 0.16), dsteel, false)
	# Голова в шлеме курьера (1.52..1.85 м) с бирюзовым козырьком
	batch.box(pos + Vector3(0.0, 1.69, 0.0), Vector3(0.26, 0.28, 0.26), steel, false)
	batch.box(pos + Vector3(0.0, 1.71, -0.14), Vector3(0.22, 0.09, 0.04), cyan, false)
	# Высокий экзо-рюкзак курьера с янтарной посылкой и световой полосой на спине (+Z)
	batch.box(pos + Vector3(0.0, 1.32, 0.24), Vector3(0.42, 0.68, 0.28), dsteel, false)
	batch.box(pos + Vector3(0.0, 1.78, 0.24), Vector3(0.38, 0.26, 0.26), amber, false)
	batch.box(pos + Vector3(0.0, 1.28, 0.39), Vector3(0.30, 0.46, 0.04), amber, false)
	# Почтовая тележка и сигнальный столбик рядом с курьером
	batch.model(_CB.MODEL_CART, pos + Vector3(-1.25, 0.0, -0.6), 1.0, Vector3(0, 0, 1), Vector3(0, 0, -1), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	batch.box(pos + Vector3(-1.25, 0.95, -0.6), Vector3(0.45, 0.35, 0.45), amber, false)


# ---------------------------------------------------------------- True Monolithic Megastructure («Цельная ужасающая установка ПОЧТА»)

## Строит ЦЕЛЬНУЮ УЖАСАЮЩУЮ МЕГАСТРУКТУРУ-УСТАНОВКУ («ПОЧТА», габарит 320 × 540 × 260 м):
##  * НЕ город из отдельных башен, а ЕДИНЫЙ циклопический ступенчатый монолит-бастион (пирамидально
##    сужающийся кверху по законам физики: основание 280 м -> 220 м -> 168 м -> 118 м -> шпиль 72 м).
##  * В основании по центру (z = -90 м) — гигантское светящееся тёплым янтарным светом чрево-портал
##    (ширина 72 м, высота 98 м, глубина 120 м) «ПРИЁМ • СОРТИРОВКА • ДОСТАВКА» с внутренними мостами,
##    шахтами, пандусами и въезжающими почтовыми фургонами.
##  * На груди монолита (y = 148..212 м) — колоссальное табло в красной неоновой раме с 3D-символом
##    почтового конверта [✉] и 32-метровыми буквами «ПОЧТА».
##  * По боковым пилонам висят гигантские 86-метровые полотна-баннеры и тянутся вертикальные красные
##    световые линии от подножия до облаков; в нишах — тысячи мелких оконных ячеек (шаг этажа 3.2 м).
##  * На переднем плане (z = +68 м, y = 0 м) на мокрой тёмной площади между двумя бруталистскими стенами
##    стоит крошечный человек в куртке с рюкзаком (рост 1.80 м), смотрящий снизу вверх на установку.
static func build_megastructure(parent: Node3D, seed_value: int, origin: Vector3 = Vector3.ZERO) -> Dictionary:
	var root_node := Node3D.new()
	root_node.name = "Megastructure_Monolith_%d" % seed_value
	root_node.position = origin
	parent.add_child(root_node)

	var batch := _Batch.new()
	batch.near_range = 1600.0

	var c_dark: Material = _Mats.mega_concrete_dark()
	var c_board: Material = _Mats.mega_concrete_board()
	var c_stain: Material = _Mats.mega_concrete_stained()
	var f_void: Material = _Mats.mega_fracture_void()
	var r_steel: Material = _Mats.mega_rust_steel()
	var r_pipe: Material = _Mats.mega_rust_pipe()
	var hive: Material = _Mats.mega_hive_grate()
	var dsteel: Material = _Mats.dark_steel()
	var wet_plaza: Material = _Mats.wet_rooftop()
	var amber: Material = _Mats.emissive_amber()
	var amber_d: Material = _Mats.emissive_amber_dim()

	var m_stat: Dictionary = _Cat.info("mega_station")
	var m_tow: Dictionary = _Cat.info("mega_tower")
	var m_pil: Dictionary = _Cat.info("mega_pillar")
	var m_abp: Dictionary = _Cat.info("mega_abyss_pillar")
	var blk_a: Dictionary = _Cat.info("block_a")
	var blk_b: Dictionary = _Cat.info("block_b")
	var blk_l: Dictionary = _Cat.info("block_l")
	var blk_u: Dictionary = _Cat.info("block_util")
	var lift_m: Dictionary = _Cat.info("lift_core")
	var hub_m: Dictionary = _Cat.info("hub_round")
	var span_g: Dictionary = _Cat.info("span_gantry")
	var span_t: Dictionary = _Cat.info("span_truss")
	var brk_m: Dictionary = _Cat.info("bracket")
	var p_gal: Dictionary = _Cat.info("panel_gallery")
	var p_door: Dictionary = _Cat.info("panel_door")
	var cab_m: Dictionary = _Cat.info("cables_3d")
	var pipe_m: Dictionary = _Cat.info("pipe_3d")
	var strut_m: Dictionary = _Cat.info("strut_3d")
	var mach_a: Dictionary = _Cat.info("mach_a")
	var mach_b: Dictionary = _Cat.info("mach_b")

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 6173 + 19

	# ---------------------------------------------------------------- 1. СКОШЕННЫЙ ПОД УГЛАМИ ЦИКЛОПИЧЕСКИЙ БАСТИОН БЕЗ КИБЕРПАНК-ОГНЕЙ (Z = -135 м, Y = 0..640 м)
	# Весь бастион развёрнут под косым углом (-18° yaw), а его боковые крылья расходятся клином под углами -46° и +24°!
	var core_yaw := deg_to_rad(-18.0)
	var core_b := Basis(Vector3.UP, core_yaw)
	var mz := -135.0

	for sx: float in [-1.0, 1.0]:
		var wing_yaw := core_yaw + deg_to_rad(sx * -28.0)
		var wb := Basis(Vector3.UP, wing_yaw)
		var wx := sx * 68.0
		var wz := mz - absf(sx) * 18.0
		# Расширяющиеся мегаопоры flared_megapillar и abyss_pillar в основании крыльев
		for p_i in 3:
			var px_off := wb * Vector3((float(p_i) - 1.0) * 28.0, 0.0, 26.0)
			batch.model(str(m_pil["path"]), Vector3(wx, -6.0, wz) + px_off, 1.35, Vector3(1, 0, 0), wb.z, _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
			batch.model(str(m_abp["path"]), Vector3(wx, 28.0, wz) + px_off * 0.85, 1.15, Vector3(0, 0, 1), wb.z, _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)

		# Многогранное ступенчатое ядро крыла с косыми рёбрами, глубокими трещинами и 3D-модулями (без плоских кубов и огоньков!)
		_draw_obsessive_angled_cliff(
			batch, Vector3(wx, 0.0, wz), 84.0, 220.0, 56.0, wb,
			c_stain, c_board, c_dark, f_void, r_steel, r_pipe, hive,
			m_tow, blk_a, blk_b, blk_l, blk_u, lift_m, p_gal, p_door, brk_m, strut_m, cab_m, pipe_m, rng
		)
		# Глубокие диагональные трещины и разломы на бетонных крыльях бастиона
		_draw_structural_crack(batch, Vector3(wx, 95.0, wz) + wb * Vector3(-12.0, 0.0, 28.5), 42.0, 68.0, wb, f_void, c_dark, r_steel, r_pipe, cab_m, rng)
		_draw_structural_crack(batch, Vector3(wx, 165.0, wz) + wb * Vector3(14.0, 0.0, 26.5), 34.0, 54.0, wb, f_void, c_dark, r_steel, r_pipe, cab_m, rng)

		# Второй и третий сужающиеся ярусы крыла (Y = 210..480 м) под повернутыми углами
		var wb2 := Basis(Vector3.UP, wing_yaw + deg_to_rad(sx * 11.0))
		_draw_obsessive_angled_cliff(
			batch, Vector3(wx * 0.76, 205.0, wz - 12.0), 62.0, 185.0, 44.0, wb2,
			c_board, c_stain, c_dark, f_void, r_steel, r_pipe, hive,
			m_tow, blk_a, blk_b, blk_l, blk_u, lift_m, p_gal, p_door, brk_m, strut_m, cab_m, pipe_m, rng
		)
		# Полуразрушенные нависающие карнизы с обвалившимися углами и свисающими кабелями
		_draw_collapsed_jaw_bottom(batch, Vector3(wx * 0.82, 202.0, wz + 16.0), 38.0, 24.0, wb2, sx, c_dark, c_board, f_void, r_steel, r_pipe, cab_m, rng)

	# ---------------------------------------------------------------- 2. МРАЧНОЕ РАЗВЕРСТОЕ УЩЕЛЬЕ-ЧРЕВО И НАДВРАТНЫЙ КОЛОСС (Y = 0..620 м)
	# Вместо яркого неонового портала — глубокая закопчённая индустриальная бездна с арочными сводами, кранами и тусклым горном в глубине
	for z_step in 5:
		var zp := mz + 18.0 - float(z_step) * 18.0
		var arch_p := Vector3(0.0, 0.0, zp)
		var arch_b := Basis(Vector3.UP, core_yaw + deg_to_rad(float(z_step % 2) * 4.0 - 2.0))
		for sx_a: float in [-1.0, 1.0]:
			batch.box(arch_p + arch_b * Vector3(sx_a * 28.0, 54.0, 0.0), Vector3(10.0, 108.0, 12.0), c_dark, false, arch_b)
			batch.model(str(m_tow["path"]), arch_p + arch_b * Vector3(sx_a * 23.0, 12.0, 2.0), 1.15, Vector3(1, 0, 0), arch_b * Vector3(-sx_a, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
		batch.box(arch_p + arch_b * Vector3(0.0, 102.0, 0.0), Vector3(64.0, 12.0, 14.0), c_dark, false, arch_b)
		batch.model(str(span_g["path"]), arch_p + arch_b * Vector3(0.0, 74.0, 0.0), float(span_g["scale"]) * 2.1, Vector3(0, 0, 1), arch_b.x, _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
		batch.model(str(cab_m["path"]), arch_p + arch_b * Vector3(-8.0, 72.0, 2.0), 2.4, Vector3(0, 0, 1), arch_b.z, _Batch.Lod.NEAR, Vector3(0.5, 1.0, 0.5), false)
	# Единственный тусклый закопчённый отсвет плавильного горна на самом дне ущелья (Z = mz - 70 м)
	batch.box(Vector3(0.0, 38.0, mz - 72.0), Vector3(38.0, 76.0, 6.0), f_void, false, core_b)
	batch.box(Vector3(-4.0, 34.0, mz - 68.0), Vector3(2.2, 58.0, 2.0), amber_d, false, core_b)
	var deep_glow := OmniLight3D.new()
	deep_glow.position = Vector3(0.0, 32.0, mz - 48.0)
	deep_glow.light_color = Color(0.92, 0.48, 0.18)
	deep_glow.light_energy = 1.8
	deep_glow.omni_range = 85.0
	root_node.add_child(deep_glow)

	# Центральный надвратный массив и верхний 620-метровый ступенчатый шпиль-цитадель под косыми углами
	batch.model(str(m_stat["path"]), Vector3(0.0, 108.0, mz + 8.0), 1.45, Vector3(0, 0, 1), core_b.z, _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
	batch.model(str(hub_m["path"]), Vector3(0.0, 168.0, mz + 16.0), float(hub_m["scale"]) * 1.45, Vector3(0, 0, 1), core_b.z, _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
	_draw_obsessive_angled_cliff(
		batch, Vector3(0.0, 145.0, mz - 8.0), 96.0, 210.0, 64.0, core_b,
		c_board, c_stain, c_dark, f_void, r_steel, r_pipe, hive,
		m_tow, blk_a, blk_b, blk_l, blk_u, lift_m, p_gal, p_door, brk_m, strut_m, cab_m, pipe_m, rng
	)
	_draw_structural_crack(batch, Vector3(8.0, 235.0, mz + 24.0), 48.0, 82.0, core_b, f_void, c_dark, r_steel, r_pipe, cab_m, rng)
	var spire_b := Basis(Vector3.UP, core_yaw + deg_to_rad(14.0))
	_draw_obsessive_angled_cliff(
		batch, Vector3(-6.0, 345.0, mz - 16.0), 68.0, 195.0, 48.0, spire_b,
		c_stain, c_board, c_dark, f_void, r_steel, r_pipe, hive,
		m_tow, blk_a, blk_b, blk_l, blk_u, lift_m, p_gal, p_door, brk_m, strut_m, cab_m, pipe_m, rng
	)
	_draw_obsessive_angled_cliff(
		batch, Vector3(-8.0, 520.0, mz - 22.0), 42.0, 125.0, 36.0, Basis(Vector3.UP, core_yaw - deg_to_rad(9.0)),
		c_dark, c_board, c_stain, f_void, r_steel, r_pipe, hive,
		m_tow, blk_a, blk_b, blk_l, blk_u, lift_m, p_gal, p_door, brk_m, strut_m, cab_m, pipe_m, rng
	)

	# ---------------------------------------------------------------- 3. ПЕРЕДНИЙ ПЛАН: ПОТРЕСКАВШАЯСЯ МОКРАЯ ЭСПЛАНАДА, СКОШЕННЫЕ РУИНЫ И КУРЬЕР (1.80 м)
	batch.box(Vector3(0.0, -0.5, 12.0), Vector3(240.0, 1.0, 240.0), wet_plaza, true)
	for sx_fg: float in [-1.0, 1.0]:
		var fg_b := Basis(Vector3.UP, deg_to_rad(sx_fg * -24.0))
		var fg_p := Vector3(sx_fg * 28.0, 0.0, 46.0)
		batch.box(fg_p + fg_b * Vector3(0.0, 11.0, 0.0), Vector3(18.0, 22.0, 38.0), c_board, true, fg_b)
		batch.model(str(p_gal["path"]), fg_p + fg_b * Vector3(-sx_fg * 9.2, 0.0, 6.0), float(p_gal["scale"]) * 1.15, Vector3(0, 0, 1), fg_b * Vector3(-sx_fg, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
		batch.model(str(p_door["path"]), fg_p + fg_b * Vector3(-sx_fg * 9.2, 8.0, -6.0), float(p_door["scale"]) * 1.15, Vector3(0, 0, 1), fg_b * Vector3(-sx_fg, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.0, 0.5), false)
		batch.model(str(brk_m["path"]), fg_p + fg_b * Vector3(-sx_fg * 9.5, 14.0, 2.0), float(brk_m["scale"]) * 1.2, Vector3(-1, 0, 0), fg_b * Vector3(-sx_fg, 0, 0), _Batch.Lod.NEAR, Vector3(0.5, 0.5, 0.5), false)
		batch.model(str(cab_m["path"]), fg_p + fg_b * Vector3(-sx_fg * 8.5, 16.0, 8.0), 1.8, Vector3(0, 0, 1), fg_b.z, _Batch.Lod.NEAR, Vector3(0.5, 1.0, 0.5), false)
		_draw_structural_crack(batch, fg_p + fg_b * Vector3(-sx_fg * 9.1, 8.0, 12.0), 8.0, 14.0, fg_b * Basis(Vector3.UP, deg_to_rad(sx_fg * -90.0)), f_void, c_dark, r_steel, r_pipe, cab_m, rng)

	var plaza_light := OmniLight3D.new()
	plaza_light.position = Vector3(-2.0, 12.0, 56.0)
	plaza_light.light_color = Color(0.82, 0.86, 0.92)
	plaza_light.light_energy = 1.2
	plaza_light.omni_range = 55.0
	root_node.add_child(plaza_light)

	_place_silhouette_human_180cm(batch, Vector3(-2.6, 0.0, 68.5))

	var stats: Dictionary = batch.commit(root_node)
	return {
		"node": root_node,
		"stats": stats,
		"size": Vector3(340.0, 640.0, 320.0),
	}


## Ставит скульптурную 3D-фигуру человека-курьера ростом ровно 1.80 м в плаще с капюшоном и рюкзаком (raw_1a72877194.glb).
static func _place_silhouette_human_180cm(batch, pos: Vector3) -> void:
	var npc_info: Dictionary = _Cat.info("npc_courier")
	if bool(npc_info.get("ok", false)):
		batch.model(
			str(npc_info["path"]),
			pos,
			float(npc_info["scale"]),
			Vector3(0, 0, -1),
			Vector3(0, 0, -1),
			_Batch.Lod.NEAR,
			Vector3(0.5, 0.0, 0.5),
			false,
			Color(0.24, 0.26, 0.30)
		)
	else:
		var coat: Material = _Mats.mega_concrete_dark()
		batch.box(pos + Vector3(0.0, 0.90, 0.0), Vector3(0.45, 1.80, 0.28), coat, false)


# ---------------------------------------------------------------- Мега-детализация: тетрис-кирпичи, косые углы, трещины, руины

## Набор материалов и 3D-модулей каталога для детализации Мегаструктур.
static func _kit() -> Dictionary:
	return {
		"mats": [_Mats.mega_concrete_stained(), _Mats.mega_concrete_board(), _Mats.mega_concrete_dark()],
		"void": _Mats.mega_fracture_void(),
		"steel": _Mats.mega_rust_steel(),
		"pipe": _Mats.mega_rust_pipe(),
		"hive": _Mats.mega_hive_grate(),
		"dsteel": _Mats.dark_steel(),
		"amber": _Mats.emissive_amber(),
		"amber_d": _Mats.emissive_amber_dim(),
		"wet": _Mats.wet_rooftop(),
		"win_dark": _Mats.window_glass(),
		"mods": [_Cat.info("block_a"), _Cat.info("block_b"), _Cat.info("block_l"), _Cat.info("block_util")],
		"gal": _Cat.info("panel_gallery"),
		"door": _Cat.info("panel_door"),
		"brk": _Cat.info("bracket"),
		"strut": _Cat.info("strut_3d"),
		"cab": _Cat.info("cables_3d"),
		"pipe3d": _Cat.info("pipe_3d"),
		"lift": _Cat.info("lift_core"),
		"tow": _Cat.info("mega_tower"),
		"span_g": _Cat.info("span_gantry"),
		"span_l": _Cat.info("span_light"),
	}


static func _place_mod(batch, info: Dictionary, wp: Vector3, sc: float, b: Basis, lod: int, anchor: Vector3 = Vector3(0.5, 0.0, 0.5)) -> void:
	if not bool(info.get("ok", false)):
		return
	var fr: Vector3 = info.get("front", Vector3(0, 0, 1))
	batch.model(str(info["path"]), wp, float(info["scale"]) * sc, fr, b * Vector3(0, 0, 1), lod, anchor, false)


## Коробка в локальных координатах (o + tb * local) с дополнительным локальным поворотом.
static func _bx(batch, o: Vector3, tb: Basis, local: Vector3, size: Vector3, mat: Material, extra: Basis = Basis.IDENTITY) -> void:
	batch.box(o + tb * local, size, mat, false, tb * extra)


## Совместимая обёртка: длинная сигнатура старых вызовов -> набор детализации.
static func _draw_obsessive_angled_cliff(
	batch, pos: Vector3, width: float, height: float, depth: float, basis: Basis,
	m_a: Material, m_b: Material, m_c: Material, _m_void: Material, _m_steel: Material, _m_pipe: Material, _m_hive: Material,
	_m_tow: Dictionary, _blk_a: Dictionary, _blk_b: Dictionary, _blk_l: Dictionary, _blk_u: Dictionary, _lift_m: Dictionary,
	_p_gal: Dictionary, _p_door: Dictionary, _brk_m: Dictionary, _strut_m: Dictionary, _cab_m: Dictionary, _pipe_m: Dictionary,
	rng: RandomNumberGenerator
) -> void:
	var k := _kit()
	k["mats"] = [m_a, m_b, m_c]
	_cliff(batch, pos, width, height, depth, basis, k, rng, 0)


## ГЛАВНЫЙ СТРОИТЕЛЬ: ступенчатый косо повёрнутый массив из «кирпичей-тетриса»:
## 4 сужающихся яруса (каждый чуть довёрнут на ±3° и целиком стоит на нижнем), на фасадах — сетка отсеков со случайной
## начинкой (провалы, выступающие блоки, модули-здания из каталога, балконы, обрушенные плиты, окна), поверху — трещины,
## ржавые трубопроводы, свисающие кабели, мусор и обломанные углы. pos — центр основания, +Z — «лицо».
static func _cliff(batch, pos: Vector3, width: float, height: float, depth: float, basis: Basis, k: Dictionary, rng: RandomNumberGenerator, order: int = 0, flush: float = 0.0) -> void:
	var mats: Array = k["mats"]
	var mods: Array = k["mods"]
	var m_void: Material = k["void"]
	var m_steel: Material = k["steel"]
	var m_pipe: Material = k["pipe"]
	var m_ds: Material = k["dsteel"]
	var m_dark: Material = mats[2]
	var frac := [0.37, 0.28, 0.20, 0.15]
	var y0 := 0.0
	var tw := width
	var td := depth
	var cx := 0.0
	var cz := 0.0
	for t in 4:
		var th: float = height * float(frac[t])
		var yaw := 0.0 if t == 0 else rng.randf_range(-3.0, 3.0)
		var tb := basis * Basis(Vector3.UP, deg_to_rad(yaw))
		var o := pos + basis * Vector3(cx, y0 + th * 0.5, cz)
		var mt: Material = mats[(t + order) % 3]
		batch.box(o, Vector3(tw, th, td), mt, false, tb)
		_bx(batch, o, tb, Vector3(0, -th * 0.5 + 0.8, 0), Vector3(tw + 2.6, 1.6, td + 2.6), m_dark)
		var fz := td * 0.5
		var cols := maxi(2, int(tw / maxf(6.5, tw / 22.0)))
		var rows := maxi(2, int(th / maxf(5.6, th / 17.0)))
		var cw := tw / float(cols)
		var rh := th / float(rows)
		# Столбцы трещин: в них отсеки не выступают (трещина всегда читается)
		var crack_xs: Array = []
		for ci_c in 2:
			crack_xs.append(rng.randf_range(-tw * 0.38, tw * 0.38))
		var mod_budget := 7
		for ri in rows:
			var ly := -th * 0.5 + (float(ri) + 0.5) * rh
			for ci in cols:
				var lx := -tw * 0.5 + (float(ci) + 0.5) * cw
				var in_crack := false
				for cxk in crack_xs:
					if absf(lx - float(cxk)) < cw * 0.75:
						in_crack = true
				var roll := rng.randf()
				if in_crack:
					roll = 0.9
				if roll < 0.10:
					# Глубокий провал-пустота в рамке
					_bx(batch, o, tb, Vector3(lx, ly, fz + 0.12), Vector3(cw * 0.84, rh * 0.82, 0.3), m_void)
					_bx(batch, o, tb, Vector3(lx, ly + rh * 0.43, fz + 0.5), Vector3(cw * 0.92, 0.5, 1.2), m_dark)
					_bx(batch, o, tb, Vector3(lx, ly - rh * 0.43, fz + 0.5), Vector3(cw * 0.92, 0.5, 1.2), m_dark)
					for sgn_f: float in [-1.0, 1.0]:
						_bx(batch, o, tb, Vector3(lx + sgn_f * cw * 0.45, ly, fz + 0.5), Vector3(0.5, rh * 0.9, 1.2), m_dark)
				elif roll < 0.30:
					# Выступающий «кирпич-тетрис» с козырьком и тёмным окном
					var dd := rng.randf_range(1.8, 7.0)
					var bw := cw * rng.randf_range(0.55, 0.98)
					var bh := rh * rng.randf_range(0.6, 1.0)
					var jyaw := Basis(Vector3.UP, deg_to_rad(rng.randf_range(-3.5, 3.5)))
					var bxp := lx + rng.randf_range(-0.12, 0.12) * cw
					_bx(batch, o, tb, Vector3(bxp, ly, fz + dd * 0.5), Vector3(bw, bh, dd), mats[rng.randi() % 3], jyaw)
					_bx(batch, o, tb, Vector3(bxp, ly + bh * 0.5 + 0.2, fz + dd * 0.5), Vector3(bw + 0.6, 0.4, dd + 0.6), m_dark, jyaw)
					_bx(batch, o, tb, Vector3(bxp, ly, fz + dd + 0.1), Vector3(bw * 0.6, bh * 0.4, 0.2), m_void, jyaw)
				elif roll < 0.38 and mod_budget > 0:
					# Целый модуль-здание из каталога, «врезанный» в стену
					mod_budget -= 1
					_place_mod(batch, mods[rng.randi() % mods.size()], o + tb * Vector3(lx, ly - rh * 0.5, fz + 1.6), rng.randf_range(0.28, 0.46), tb, _Batch.Lod.PROXY)
				elif roll < 0.48:
					# Балкон с ограждением
					var bl := cw * rng.randf_range(0.7, 1.0)
					_bx(batch, o, tb, Vector3(lx, ly - rh * 0.38, fz + 1.6), Vector3(bl, 0.5, 3.2), m_dark)
					for pi_b in 4:
						_bx(batch, o, tb, Vector3(lx - bl * 0.45 + float(pi_b) * bl * 0.3, ly - rh * 0.38 + 0.7, fz + 3.0), Vector3(0.12, 1.2, 0.12), m_steel)
					_bx(batch, o, tb, Vector3(lx, ly - rh * 0.38 + 1.3, fz + 3.0), Vector3(bl, 0.1, 0.1), m_steel)
					_bx(batch, o, tb, Vector3(lx, ly + rh * 0.05, fz + 0.12), Vector3(cw * 0.5, rh * 0.5, 0.25), m_void)
				elif roll < 0.53:
					# Обрушенная повисшая плита
					var sg := 1.0 if rng.randf() < 0.5 else -1.0
					_bx(batch, o, tb, Vector3(lx, ly, fz + 1.4), Vector3(cw * 0.9, 0.8, 3.6), m_dark, Basis(Vector3.BACK, deg_to_rad(sg * rng.randf_range(18.0, 32.0))))
					_bx(batch, o, tb, Vector3(lx + sg * 0.6, ly + 0.2, fz + 0.2), Vector3(cw * 0.5, rh * 0.5, 0.3), m_void)
				else:
					# Окно с подоконником
					_bx(batch, o, tb, Vector3(lx, ly, fz + 0.1), Vector3(cw * 0.5, rh * 0.46, 0.25), m_void)
					_bx(batch, o, tb, Vector3(lx, ly - rh * 0.28, fz + 0.4), Vector3(cw * 0.62, 0.3, 0.8), m_dark)
					if rng.randf() < 0.35:
						_bx(batch, o, tb, Vector3(lx, ly, fz + 0.3), Vector3(0.14, rh * 0.5, 0.2), m_ds)
		# Карнизы-пояса
		for ri_b in range(rows + 1):
			if rng.randf() < 0.55:
				_bx(batch, o, tb, Vector3(0, -th * 0.5 + float(ri_b) * rh, fz + 0.7), Vector3(tw + 0.8, 0.7, 1.4), m_dark)
		# Трещины
		for cxk in crack_xs:
			_draw_structural_crack(batch, o + tb * Vector3(float(cxk), 0.0, fz), tw * 0.10, th * 0.97, tb, m_void, m_dark, m_steel, m_pipe, k["cab"], rng)
		# Боковые грани
		var zc := maxi(1, int(td / 8.0))
		for sgn: float in [-1.0, 1.0]:
			for ri2 in rows:
				var ly2 := -th * 0.5 + (float(ri2) + 0.5) * rh
				for zi in zc:
					var lz := -td * 0.5 + (float(zi) + 0.5) * (td / float(zc))
					var r2 := rng.randf()
					if r2 < 0.30:
						var dd2 := rng.randf_range(1.5, 5.5)
						_bx(batch, o, tb, Vector3(sgn * (tw * 0.5 + dd2 * 0.5), ly2, lz), Vector3(dd2, rh * rng.randf_range(0.5, 0.95), td / float(zc) * rng.randf_range(0.5, 0.9)), mats[rng.randi() % 3], Basis(Vector3.UP, deg_to_rad(rng.randf_range(-3.0, 3.0))))
					elif r2 < 0.50:
						_bx(batch, o, tb, Vector3(sgn * (tw * 0.5 + 0.12), ly2, lz), Vector3(0.3, rh * 0.46, td / float(zc) * 0.45), m_void)
		# Ржавые вертикальные трубопроводы с фланцами и коленами
		for pi in 3:
			var px := rng.randf_range(-tw * 0.42, tw * 0.42)
			var pr := rng.randf_range(0.9, 1.7)
			_bx(batch, o, tb, Vector3(px, 0.0, fz + pr * 0.5 + 0.3), Vector3(pr, th * 0.97, pr), m_pipe)
			for fi in int(th / 9.0):
				_bx(batch, o, tb, Vector3(px, -th * 0.5 + 4.0 + float(fi) * 9.0, fz + pr * 0.5 + 0.3), Vector3(pr * 1.8, 0.5, pr * 1.8), m_steel)
			if rng.randf() < 0.5:
				var eln := rng.randf_range(6.0, 14.0)
				_bx(batch, o, tb, Vector3(px + eln * 0.45, th * 0.5 - 3.0, fz + pr * 0.5 + 0.3), Vector3(eln, pr * 0.9, pr * 0.9), m_pipe, Basis(Vector3.BACK, deg_to_rad(rng.randf_range(-22.0, 22.0))))
		# Свисающие кабели
		for ci2 in 2:
			_place_mod(batch, k["cab"], o + tb * Vector3(rng.randf_range(-tw * 0.4, tw * 0.4), th * 0.5 - 0.5, fz + 1.5), rng.randf_range(1.6, 3.0), tb, _Batch.Lod.PROXY, Vector3(0.5, 1.0, 0.5))
		# Кровля: хаотичный хлам, обломанные углы
		for ri3 in 4:
			var rb := Basis(Vector3.UP, deg_to_rad(rng.randf_range(-35.0, 35.0)))
			_bx(batch, o, tb, Vector3(rng.randf_range(-tw * 0.35, tw * 0.35), th * 0.5 + 1.0, rng.randf_range(-td * 0.35, td * 0.35)), Vector3(rng.randf_range(3.0, 8.0), rng.randf_range(1.5, 4.0), rng.randf_range(3.0, 8.0)), mats[rng.randi() % 3], rb)
		for corner: float in [-1.0, 1.0]:
			_bx(batch, o, tb, Vector3(corner * tw * 0.44, th * 0.5 + 0.2, fz - td * 0.14), Vector3(tw * 0.18, 1.6, td * 0.3), m_dark, Basis(Vector3.BACK, deg_to_rad(corner * rng.randf_range(14.0, 26.0))))
		if t == 3:
			for si in 3:
				_bx(batch, o, tb, Vector3(rng.randf_range(-tw * 0.3, tw * 0.3), th * 0.5 + 14.0, rng.randf_range(-td * 0.25, td * 0.25)), Vector3(0.9, 28.0, 0.9), m_ds, Basis(Vector3.BACK, deg_to_rad(rng.randf_range(-6.0, 6.0))))
		# Переход к следующему ярусу: строго уже и целиком на опоре
		y0 += th
		var ntw := tw * rng.randf_range(0.80, 0.90)
		var ntd := td * rng.randf_range(0.82, 0.92)
		var mox := maxf(0.0, (tw - ntw) * 0.5 - 2.5)
		var moz := maxf(0.0, (td - ntd) * 0.5 - 2.5)
		if flush != 0.0:
			cx += flush * (tw - ntw) * 0.5
		else:
			cx += rng.randf_range(-mox, mox)
		cz += rng.randf_range(-moz, moz)
		tw = ntw
		td = ntd


## Рваная диагональная трещина-разлом: зигзаг из тёмных полос, вывороченные края, арматура, кабели.
## pos — точка на плоскости фасада (центр трещины), +Z — наружу.
static func _draw_structural_crack(batch, pos: Vector3, width: float, height: float, b: Basis, m_void: Material, m_dark: Material, m_steel: Material, _m_pipe: Material, cab_m: Dictionary, rng: RandomNumberGenerator) -> void:
	var segs := maxi(4, int(height / 5.0))
	var seg_h := height / float(segs)
	var x := rng.randf_range(-width * 0.15, width * 0.15)
	for i in segs:
		var ly := -height * 0.5 + (float(i) + 0.5) * seg_h
		var nx := clampf(x + rng.randf_range(-width * 0.25, width * 0.25), -width * 0.6, width * 0.6)
		var ang := atan2(nx - x, seg_h)
		var cw := lerpf(0.8, 3.4, sin(float(i) / float(segs) * PI)) * rng.randf_range(0.7, 1.3)
		var cxm := (x + nx) * 0.5
		_bx(batch, pos, b, Vector3(cxm, ly, 0.45), Vector3(cw, seg_h * 1.2, 1.0), m_void, Basis(Vector3.BACK, -ang))
		if rng.randf() < 0.5:
			var sg := 1.0 if rng.randf() < 0.5 else -1.0
			_bx(batch, pos, b, Vector3(cxm + sg * (cw * 0.5 + 1.2), ly, 1.0), Vector3(rng.randf_range(1.2, 2.8), seg_h * rng.randf_range(0.4, 0.8), 1.8), m_dark, Basis(Vector3.BACK, rng.randf_range(-0.25, 0.25)))
		if rng.randf() < 0.3:
			_bx(batch, pos, b, Vector3(cxm + rng.randf_range(-1.0, 1.0), ly, 1.4), Vector3(rng.randf_range(3.0, 7.0), 0.18, 0.18), m_steel, Basis(Vector3.BACK, rng.randf_range(-0.5, 0.5)))
		x = nx
	_place_mod(batch, cab_m, pos + b * Vector3(x, height * 0.45, 1.2), rng.randf_range(1.4, 2.4), b, _Batch.Lod.PROXY, Vector3(0.5, 1.0, 0.5))


## Нависающая ЧЕЛЮСТЬ-КОНСОЛЬ (ступенчатый корбелинг: верхняя плита длиннее нижних, всё опирается на стену):
## pos — точка на линии стены у основания, w — вылет внутрь, h — высота стека, sx — сторона стены (знак X).
static func _draw_collapsed_jaw_bottom(batch, pos: Vector3, w: float, h: float, b: Basis, sx: float, c_dark: Material, c_board: Material, m_void: Material, m_steel: Material, _m_pipe: Material, cab_m: Dictionary, rng: RandomNumberGenerator) -> void:
	var steps := 5
	var sh := h / float(steps)
	for i in steps:
		var li := w * (1.0 - 0.17 * float(i))
		var ly := h - (float(i) + 0.5) * sh
		var tilt := 0.0 if i < 3 else deg_to_rad(rng.randf_range(-5.0, 5.0))
		_bx(batch, pos, b, Vector3(-sx * (li * 0.5 - 6.0), ly, 0.0), Vector3(li + 12.0, sh + 0.3, 40.0), c_board if i % 2 == 0 else c_dark, Basis(Vector3.BACK, tilt))
		_bx(batch, pos, b, Vector3(-sx * (li - 6.0), ly - sh * 0.5, 20.2), Vector3(li * 0.5, 0.5, 0.5), m_steel)
	# Рваные свисающие обломки у конца вылета и диагональный подкос
	for j in 3:
		var jx := -sx * (w - 6.0 - float(j) * 4.0)
		_bx(batch, pos, b, Vector3(jx, 0.0, rng.randf_range(-12.0, 12.0)), Vector3(rng.randf_range(3.0, 6.0), rng.randf_range(4.0, 9.0), rng.randf_range(12.0, 28.0)), c_dark, Basis(Vector3.BACK, deg_to_rad(sx * rng.randf_range(10.0, 25.0))))
		_place_mod(batch, cab_m, pos + b * Vector3(jx, 0.0, 14.0), rng.randf_range(1.8, 3.0), b, _Batch.Lod.PROXY, Vector3(0.5, 1.0, 0.5))
	_bx(batch, pos, b, Vector3(-sx * (w * 0.4 - 6.0), -2.0, 19.0), Vector3(w * 0.9, 1.4, 1.4), m_steel, Basis(Vector3.BACK, deg_to_rad(sx * 28.0)))
	_bx(batch, pos, b, Vector3(-sx * (w * 0.7 - 6.0), h * 0.5, 20.4), Vector3(w * 0.28, h * 0.4, 0.3), m_void)




# ---------------------------------------------------------------- Megastructure 1: «Улей-Бездна» над бесконечным городом (Референс 1)

## Эталон Референса 1: вдалеке на горизонте исполинская косая гора из «кирпичей-тетриса», рассечённая вертикальной
## огненной расщелиной с заросшими ржавыми трубами; под ней бескрайнее море зданий; на переднем плане мокрая крыша
## с ржавыми перилами и маленький курьер. Всё под косыми углами, с трещинами, провалами, обрушенными плитами.
static func build_megastructure_hive_abyss(parent: Node3D, seed_value: int, origin: Vector3 = Vector3.ZERO) -> Dictionary:
	var root_node := Node3D.new()
	root_node.name = "Megastructure_HiveAbyss_%d" % seed_value
	root_node.position = origin
	parent.add_child(root_node)

	var batch := _Batch.new()
	batch.near_range = 1800.0
	var k := _kit()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 31
	var mats: Array = k["mats"]
	var m_dark: Material = mats[2]
	var m_board: Material = mats[1]
	var m_void: Material = k["void"]
	var m_steel: Material = k["steel"]
	var m_pipe: Material = k["pipe"]
	var m_ds: Material = k["dsteel"]
	var amber: Material = k["amber"]
	var amber_d: Material = k["amber_d"]
	var wet_roof: Material = k["wet"]

	var mz := -300.0
	# ---------------------------------------------------------------- 1. ГОРА: задняя масса + две косые челюсти вокруг расщелины
	_cliff(batch, Vector3(10.0, 0.0, mz - 96.0), 330.0, 540.0, 120.0, Basis(Vector3.UP, deg_to_rad(-5.0)), k, rng, 1)
	_cliff(batch, Vector3(-128.0, 0.0, mz), 172.0, 640.0, 150.0, Basis(Vector3.UP, deg_to_rad(9.0)), k, rng, 0)
	_cliff(batch, Vector3(122.0, 0.0, mz + 10.0), 150.0, 500.0, 130.0, Basis(Vector3.UP, deg_to_rad(-7.0)), k, rng, 2)
	# Асимметричные короны: левый шпиль-цитадель и висящий правый бастион на мостах
	_cliff(batch, Vector3(-120.0, 640.0, mz - 4.0), 74.0, 190.0, 82.0, Basis(Vector3.UP, deg_to_rad(16.0)), k, rng, 1)
	_cliff(batch, Vector3(124.0, 500.0, mz + 8.0), 64.0, 150.0, 72.0, Basis(Vector3.UP, deg_to_rad(-13.0)), k, rng, 0)
	# Боковые низкие бастионы-контрфорсы (пирамидальность: широко внизу)
	_cliff(batch, Vector3(-262.0, 0.0, mz + 40.0), 120.0, 300.0, 110.0, Basis(Vector3.UP, deg_to_rad(-12.0)), k, rng, 2)
	_cliff(batch, Vector3(250.0, 0.0, mz + 50.0), 110.0, 230.0, 100.0, Basis(Vector3.UP, deg_to_rad(14.0)), k, rng, 1)

	# Нависающие корбелинги-челюсти: наружные и над расщелиной
	_draw_collapsed_jaw_bottom(batch, Vector3(-214.0, 262.0, mz + 8.0), 34.0, 26.0, Basis(Vector3.UP, deg_to_rad(9.0)), 1.0, m_dark, m_board, m_void, m_steel, m_pipe, k["cab"], rng)
	_draw_collapsed_jaw_bottom(batch, Vector3(198.0, 214.0, mz + 18.0), 30.0, 24.0, Basis(Vector3.UP, deg_to_rad(-7.0)), -1.0, m_dark, m_board, m_void, m_steel, m_pipe, k["cab"], rng)
	_draw_collapsed_jaw_bottom(batch, Vector3(-38.0, 392.0, mz + 6.0), 26.0, 22.0, Basis(Vector3.UP, deg_to_rad(9.0)), -1.0, m_dark, m_board, m_void, m_steel, m_pipe, k["cab"], rng)

	# ---------------------------------------------------------------- 2. ОГНЕННАЯ РАСЩЕЛИНА: глубокая бездна, горны, колосники, клубок ржавых труб
	var fx := 2.0
	batch.box(Vector3(fx, 270.0, mz - 78.0), Vector3(70.0, 560.0, 10.0), m_void, false)
	for fs: float in [-14.0, 0.0, 15.0]:
		batch.box(Vector3(fx + fs, 255.0, mz - 70.0), Vector3(rng.randf_range(2.6, 5.0), 500.0, 2.0), amber_d, false)
		batch.box(Vector3(fx + fs, 210.0, mz - 68.0), Vector3(1.1, 380.0, 1.2), amber, false)
	for fy in range(50, 540, 24):
		var fyf := float(fy)
		batch.box(Vector3(fx, fyf, mz - 30.0), Vector3(82.0, 2.6, 7.0), m_ds, false, Basis(Vector3.BACK, deg_to_rad(rng.randf_range(-3.0, 3.0))))
		batch.box(Vector3(fx, fyf - 1.6, mz - 30.0), Vector3(80.0, 0.5, 0.5), m_steel, false)
	# Рваный клубок ржавых труб: вертикальные артерии с изгибами и перемычками
	for pi in 22:
		var px := rng.randf_range(-34.0, 36.0)
		var pz := mz - rng.randf_range(10.0, 52.0)
		var y_bot := rng.randf_range(20.0, 160.0)
		var y_top := rng.randf_range(260.0, 520.0)
		var pr := rng.randf_range(1.6, 4.2)
		var bend := Basis(Vector3.BACK, deg_to_rad(rng.randf_range(-6.0, 6.0)))
		batch.box(Vector3(px, (y_bot + y_top) * 0.5, pz), Vector3(pr, y_top - y_bot, pr), m_pipe, false, bend)
		for fl_i in int((y_top - y_bot) / 22.0):
			batch.box(Vector3(px + 0.0, y_bot + 8.0 + float(fl_i) * 22.0, pz), Vector3(pr * 1.8, 0.7, pr * 1.8), m_steel, false)
		if rng.randf() < 0.6:
			var ey := rng.randf_range(y_bot + 30.0, y_top - 30.0)
			var el := rng.randf_range(14.0, 34.0)
			batch.box(Vector3(px + el * 0.4, ey, pz), Vector3(el, pr * 0.9, pr * 0.9), m_pipe, false, Basis(Vector3.BACK, deg_to_rad(rng.randf_range(-26.0, 26.0))))
	# Круглые жерла-барабаны и висящие кабели в верхней трети
	for dy: float in [300.0, 380.0, 450.0]:
		batch.box(Vector3(fx + rng.randf_range(-14.0, 14.0), dy, mz - 6.0), Vector3(26.0, 20.0, 22.0), m_steel, false, Basis(Vector3.UP, deg_to_rad(rng.randf_range(-20.0, 20.0))))
		batch.box(Vector3(fx, dy, mz + 6.0), Vector3(16.0, 13.0, 8.0), m_void, false)
	for ci in 8:
		_place_mod(batch, k["cab"], Vector3(rng.randf_range(-30.0, 32.0), rng.randf_range(300.0, 520.0), mz + 2.0), rng.randf_range(2.5, 5.0), Basis.IDENTITY, _Batch.Lod.PROXY, Vector3(0.5, 1.0, 0.5))
	for l_f in 5:
		var fl := OmniLight3D.new()
		fl.position = Vector3(fx, 70.0 + float(l_f) * 100.0, mz - 22.0)
		fl.light_color = Color(1.0, 0.58, 0.22)
		fl.light_energy = 5.0
		fl.omni_range = 150.0
		root_node.add_child(fl)

	# ---------------------------------------------------------------- 3. ГИГАНТСКИЙ ВИАДУК справа + подкосы + цепи + башня
	var vb := Basis(Vector3.UP, deg_to_rad(-24.0)) * Basis(Vector3.BACK, deg_to_rad(4.0))
	var vo := Vector3(318.0, 312.0, mz + 78.0)
	batch.box(vo, Vector3(230.0, 14.0, 28.0), m_dark, false, vb)
	batch.box(vo + vb * Vector3(0, 9.0, 0), Vector3(230.0, 5.0, 32.0), m_board, false, vb)
	for ri in range(-108, 112, 12):
		batch.box(vo + vb * Vector3(float(ri), -9.0, 0), Vector3(1.4, 9.0, 26.0), m_dark, false, vb)
		if (ri / 12) % 2 == 0:
			batch.box(vo + vb * Vector3(float(ri), -16.0, 0), Vector3(1.0, 9.0, 1.0), m_steel, false, vb)
	for rail_z: float in [-14.0, 14.0]:
		batch.box(vo + vb * Vector3(0, 14.5, rail_z), Vector3(230.0, 0.5, 0.5), m_steel, false, vb)
	_bx(batch, vo, vb, Vector3(70.0, 36.0, 0.0), Vector3(48.0, 58.0, 36.0), mats[1], Basis(Vector3.UP, deg_to_rad(5.0)))
	_bx(batch, vo, vb, Vector3(70.0, 70.0, 0.0), Vector3(30.0, 14.0, 24.0), m_dark)
	_place_mod(batch, k["span_g"], vo + vb * Vector3(-30.0, -14.0, 0.0), 2.6, vb, _Batch.Lod.PROXY)
	for st: float in [-1.0, 1.0]:
		var p0 := Vector3(196.0, 214.0, mz + 8.0 + st * 22.0)
		var p1 := vo + vb * Vector3(-86.0, -10.0, st * 10.0)
		var sv := p1 - p0
		var sb := Basis.looking_at(sv.normalized(), Vector3.UP)
		batch.box((p0 + p1) * 0.5, Vector3(7.0, 7.0, sv.length()), m_steel, false, sb)
		batch.box((p0 + p1) * 0.5 - Vector3(0, 7.0, 0), Vector3(4.0, 4.0, sv.length() * 0.9), m_pipe, false, sb)
	for ci in 22:
		var cp := vo + vb * Vector3(-100.0 + float(ci) * 9.2, -14.0, rng.randf_range(-12.0, 12.0))
		var cl := rng.randf_range(16.0, 56.0)
		batch.box(cp - Vector3(0, cl * 0.5, 0), Vector3(0.5, cl, 0.5), m_steel, false)

	# ---------------------------------------------------------------- 4. ГОРОД: бескрайнее море перекошенных ступенчатых корпусов + виадуки
	_city_sea(batch, k, rng, -250, 78)
	for vx_side: float in [-80.0, 94.0]:
		var vz_br := -52.0 if vx_side > 0.0 else -96.0
		var vy_br := 26.0 if vx_side > 0.0 else 30.0
		var vbb := Basis(Vector3.UP, deg_to_rad(8.0 if vx_side > 0.0 else -6.0))
		var vp := Vector3(vx_side, vy_br, vz_br)
		batch.box(vp, Vector3(150.0, 5.0, 11.0), mats[1], false, vbb)
		for px_p in range(-60, 70, 24):
			batch.box(vp + vbb * Vector3(float(px_p), -vy_br * 0.5 - 6.0, 0.0), Vector3(6.6, vy_br + 18.0, 8.6), m_dark, false, vbb)
		for ri in range(-70, 74, 10):
			batch.box(vp + vbb * Vector3(float(ri), -3.4, 0.0), Vector3(1.0, 2.6, 10.0), m_dark, false, vbb)

	# ---------------------------------------------------------------- 5. ПЕРЕДНИЙ ПЛАН: МОКРАЯ КРЫША (Y = 28 м), ПЕРИЛА, СТЕНА СЛЕВА, КУРЬЕР
	var ry := 28.0
	batch.box(Vector3(-6.0, ry - 0.8, 106.1), Vector3(24.0, 1.6, 23.8), wet_roof, true)
	batch.box(Vector3(-6.0, ry - 2.6, 94.4), Vector3(24.4, 2.4, 1.4), m_dark, false)
	batch.box(Vector3(5.9, ry - 2.6, 106.1), Vector3(1.4, 2.4, 23.8), m_dark, false)
	batch.box(Vector3(5.0, ry - 4.2, 107.0), Vector3(14.0, 5.2, 22.0), m_dark, false)
	for sx_r2 in [6.6, 8.6, 10.6]:
		batch.box(Vector3(sx_r2, ry - 0.8, 101.5), Vector3(0.10, 1.25, 0.10), m_steel, false)
	batch.box(Vector3(8.6, ry - 0.2, 101.5), Vector3(6.2, 0.09, 0.09), m_steel, false, Basis(Vector3.UP, deg_to_rad(-28.0)))
	batch.box(Vector3(-2.4, ry + 1.05, 94.4), Vector3(16.6, 0.08, 0.08), m_pipe, false)
	batch.box(Vector3(-2.4, ry + 0.55, 94.4), Vector3(16.6, 0.07, 0.07), m_pipe, false)
	for xp_post: float in [-9.5, -7.2, -4.8, -2.4, 0.0, 2.4, 4.4, 5.8]:
		batch.box(Vector3(xp_post, ry + 0.55, 94.4), Vector3(0.09, 1.12, 0.09), m_steel, false)
	batch.box(Vector3(5.8, ry + 1.05, 100.2), Vector3(0.08, 0.08, 11.6), m_pipe, false)
	batch.box(Vector3(5.8, ry + 0.55, 100.2), Vector3(0.07, 0.07, 11.6), m_pipe, false)
	for zp_post: float in [96.5, 99.0, 101.5, 104.5]:
		batch.box(Vector3(5.8, ry + 0.55, zp_post), Vector3(0.09, 1.12, 0.09), m_steel, false)
	# Левая стена переднего плана: рёбра, трещина, ржавый стояк с фланцами, цепи
	batch.box(Vector3(-14.2, ry + 16.0, 104.0), Vector3(9.2, 36.0, 24.0), m_board, true)
	var lwb := Basis(Vector3.UP, deg_to_rad(90.0))
	_draw_structural_crack(batch, Vector3(-9.6, ry + 14.0, 108.0), 2.4, 22.0, lwb, m_void, m_dark, m_steel, m_pipe, k["cab"], rng)
	batch.box(Vector3(-9.4, ry + 14.0, 96.5), Vector3(1.4, 32.0, 3.2), m_dark, false)
	batch.box(Vector3(-8.8, ry + 6.5, 97.6), Vector3(0.65, 13.5, 0.65), m_pipe, false)
	for yf_p: float in [2.0, 5.5, 9.0, 12.0]:
		batch.box(Vector3(-8.8, ry + yf_p, 97.6), Vector3(0.88, 0.25, 0.88), m_steel, false)
	for c_seg in 8:
		var cy_s := ry + 9.5 + float(c_seg) * 2.2
		batch.box(Vector3(-8.4, cy_s, 95.2 + sin(float(c_seg) * 0.55) * 1.4), Vector3(0.12, 2.35, 0.12), m_steel, false, Basis(Vector3.RIGHT, deg_to_rad(14.0)))
	var roof_light := OmniLight3D.new()
	roof_light.position = Vector3(-1.5, ry + 8.0, 98.0)
	roof_light.light_color = Color(0.82, 0.88, 0.96)
	roof_light.light_energy = 1.4
	roof_light.omni_range = 36.0
	root_node.add_child(roof_light)
	_place_silhouette_human_180cm(batch, Vector3(-3.8, ry, 95.8))

	var stats: Dictionary = batch.commit(root_node)
	return {"node": root_node, "stats": stats, "size": Vector3(840.0, 830.0, 480.0)}


## Море зданий: каждый корпус перекошен (±14°), ступенчат и уже кверху, с окнами, балконами, обломанным углом и хламом.
static func _city_sea(batch, k: Dictionary, rng: RandomNumberGenerator, z_min: int, z_max: int) -> void:
	var mats: Array = k["mats"]
	var m_void: Material = k["void"]
	var m_dark: Material = mats[2]
	var m_steel: Material = k["steel"]
	for gz in range(z_min, z_max, 26):
		var x_ext := 230 if gz > -60 else 400
		for gx in range(-x_ext, x_ext + 1, 26):
			if rng.randf() < 0.07:
				continue
			var o := Vector3(float(gx) + rng.randf_range(-4.0, 4.0), 0.0, float(gz) + rng.randf_range(-4.0, 4.0))
			var w := rng.randf_range(15.0, 23.0)
			var d := rng.randf_range(15.0, 23.0)
			var h := rng.randf_range(10.0, 24.0) + (8.0 if gz < -120 else 0.0)
			var b := Basis(Vector3.UP, deg_to_rad(rng.randf_range(-14.0, 14.0)))
			var mat: Material = mats[rng.randi() % 3]
			var oy := Vector3(0, -16.0, 0)
			batch.box(o + oy + Vector3(0, (h + 16.0) * 0.5, 0), Vector3(w, h + 16.0, d), mat, false, b)
			# окна и балкон на лицевой стороне
			for wi in 3:
				_bx(batch, o, b, Vector3(-w * 0.33 + float(wi) * w * 0.33, h * 0.6, d * 0.5 + 0.05), Vector3(w * 0.18, 2.2, 0.2), m_void)
			if rng.randf() < 0.5:
				_bx(batch, o, b, Vector3(0, h * 0.3, d * 0.5 + 1.0), Vector3(w * 0.7, 0.4, 2.0), m_dark)
			# ярус 2 (всегда уже)
			var w2 := w * rng.randf_range(0.6, 0.82)
			var d2 := d * rng.randf_range(0.6, 0.82)
			var h2 := rng.randf_range(5.0, 12.0)
			var b2 := b * Basis(Vector3.UP, deg_to_rad(rng.randf_range(-5.0, 5.0)))
			batch.box(o + Vector3(rng.randf_range(-1.0, 1.0), h + h2 * 0.5, 0), Vector3(w2, h2, d2), mats[rng.randi() % 3], false, b2)
			_bx(batch, o + Vector3(0, h, 0), b2, Vector3(0, h2 * 0.55, d2 * 0.5 + 0.05), Vector3(w2 * 0.5, 1.8, 0.2), m_void)
			if rng.randf() < 0.30 and gz < -25:
				var h3 := rng.randf_range(10.0, 26.0)
				batch.box(o + Vector3(0, h + h2 + h3 * 0.5, 0), Vector3(w2 * 0.6, h3, d2 * 0.6), m_dark, false, b2 * Basis(Vector3.UP, deg_to_rad(rng.randf_range(-6.0, 6.0))))
				batch.box(o + Vector3(0, h + h2 + h3 + 7.0, 0), Vector3(0.7, 14.0, 0.7), m_steel, false)
			if rng.randf() < 0.45:
				batch.box(o + Vector3(rng.randf_range(-w * 0.3, w * 0.3), h + 0.8, rng.randf_range(-d * 0.3, d * 0.3)), Vector3(rng.randf_range(2.0, 5.0), 1.6, rng.randf_range(2.0, 5.0)), m_dark, false, Basis(Vector3.UP, rng.randf() * TAU))
			if rng.randf() < 0.25:
				batch.box(o + b * Vector3(w * 0.42, h + 0.5, -d * 0.3), Vector3(w * 0.2, 1.6, d * 0.3), m_dark, false, b * Basis(Vector3.BACK, deg_to_rad(rng.randf_range(15.0, 25.0))))


# ---------------------------------------------------------------- Megastructure 3: «Рассечённый Монолит-Арка» (Референс 3)

## Эталон Референса 3: две исполинские готическо-бруталистские громады из «кирпичей», слегка сходящиеся вглубь,
## расколотые узкой пропастью с нависающими челюстями-корбелингами; в тумане за аркой — запретный город;
## на переднем плане мокрый проспект между перекошенными корпусами и маленький курьер по оси.
static func build_megastructure_cleft_gate(parent: Node3D, seed_value: int, origin: Vector3 = Vector3.ZERO) -> Dictionary:
	var root_node := Node3D.new()
	root_node.name = "Megastructure_CleftGate_%d" % seed_value
	root_node.position = origin
	parent.add_child(root_node)

	var batch := _Batch.new()
	batch.near_range = 1800.0
	var k := _kit()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 8837 + 53
	var mats: Array = k["mats"]
	var m_dark: Material = mats[2]
	var m_board: Material = mats[1]
	var m_void: Material = k["void"]
	var m_steel: Material = k["steel"]
	var m_pipe: Material = k["pipe"]
	var m_ds: Material = k["dsteel"]
	var wet_road: Material = k["wet"]

	var gz := -230.0
	# ---------------------------------------------------------------- 1. ДВЕ ГРОМАДЫ (стены расщелины остаются ровными: flush) + внешние бастионы
	for sx: float in [-1.0, 1.0]:
		var wb := Basis(Vector3.UP, deg_to_rad(sx * 4.0))
		_cliff(batch, Vector3(sx * 98.0, 0.0, gz), 156.0, 580.0, 118.0, wb, k, rng, 0 if sx < 0.0 else 1, -sx)
		_cliff(batch, Vector3(sx * 206.0, 0.0, gz - 20.0), 120.0, 340.0, 100.0, Basis(Vector3.UP, deg_to_rad(sx * -11.0)), k, rng, 2)
		# нависающие челюсти-корбелинги по внутренней стене расщелины (стена flush, по ней вылеты)
		for jy: float in [88.0, 190.0, 292.0, 398.0]:
			_draw_collapsed_jaw_bottom(batch, Vector3(sx * 20.0, jy, gz + 4.0), 12.0 + rng.randf_range(0.0, 5.0), 24.0, Basis.IDENTITY, sx, m_dark, m_board, m_void, m_steel, m_pipe, k["cab"], rng)
		# готические шпили на уступах
		for sp in 4:
			var sb := Basis(Vector3.UP, deg_to_rad(rng.randf_range(-12.0, 12.0)))
			var spx := sx * (50.0 + float(sp) * 38.0)
			var spy := 585.0 - float(sp) * 70.0
			_bx(batch, Vector3(spx, spy, gz), sb, Vector3(0, 20.0, 0), Vector3(9.0, 40.0, 12.0), mats[rng.randi() % 3])
			_bx(batch, Vector3(spx, spy, gz), sb, Vector3(0, 50.0, 0), Vector3(1.6, 30.0, 1.6), m_ds, Basis(Vector3.BACK, deg_to_rad(rng.randf_range(-3.0, 3.0))))

	# Ржавые фермы-мосты поперёк пропасти (с провисшими тросами)
	for by: float in [242.0, 330.0, 418.0, 496.0]:
		var tb := Basis(Vector3.BACK, deg_to_rad(rng.randf_range(-3.5, 3.5)))
		batch.box(Vector3(0.0, by, gz + 6.0), Vector3(42.0, 2.8, 5.0), m_steel, false, tb)
		batch.box(Vector3(0.0, by + 3.4, gz + 6.0), Vector3(40.0, 0.4, 0.4), m_ds, false, tb)
		_place_mod(batch, k["span_l"], Vector3(0.0, by + 0.8, gz + 8.0), 1.3, Basis.IDENTITY, _Batch.Lod.PROXY, Vector3(0.5, 0.0, 0.5))
		batch.box(Vector3(0.0, by - 9.0, gz + 6.0), Vector3(46.0, 0.35, 0.35), m_ds, false, Basis(Vector3.BACK, deg_to_rad(24.0)))
		batch.box(Vector3(0.0, by - 9.0, gz + 6.0), Vector3(46.0, 0.35, 0.35), m_ds, false, Basis(Vector3.BACK, deg_to_rad(-24.0)))

	# ---------------------------------------------------------------- 2. ЧТО ЗА АРКОЙ: призрачные башни запретного города в тумане
	for hid_i in 9:
		_cliff(batch, Vector3(-30.0 + float(hid_i) * 7.5, 0.0, -310.0 - float((hid_i * 41) % 150)), rng.randf_range(11.0, 17.0), rng.randf_range(90.0, 250.0), rng.randf_range(11.0, 17.0), Basis(Vector3.UP, deg_to_rad(rng.randf_range(-12.0, 12.0))), k, rng, hid_i)

	# ---------------------------------------------------------------- 3. ПЕРЕДНИЙ ПЛАН: МОКРЫЙ ПРОСПЕКТ, ПЕРЕКОШЕННЫЕ КОРПУСА И КУРЬЕР
	batch.box(Vector3(0.0, -0.5, -80.0), Vector3(200.0, 1.0, 440.0), wet_road, true)
	for rx_track: float in [-13.5, -4.8, 4.8, 13.5]:
		batch.box(Vector3(rx_track, 0.02, -40.0), Vector3(0.24, 0.03, 280.0), m_ds, false)
	# трещины и выбоины в покрытии
	for ci in 10:
		batch.box(Vector3(rng.randf_range(-22.0, 22.0), 0.03, rng.randf_range(-120.0, 60.0)), Vector3(rng.randf_range(0.2, 0.5), 0.03, rng.randf_range(4.0, 14.0)), m_void, false, Basis(Vector3.UP, rng.randf() * PI))
	for sx_w: float in [-1.0, 1.0]:
		for wz_step in range(-120, 92, 34):
			var z_w := float(wz_step) + rng.randf_range(-4.0, 4.0)
			var w_h := rng.randf_range(34.0, 96.0)
			_cliff(batch, Vector3(sx_w * rng.randf_range(44.0, 58.0), 0.0, z_w), rng.randf_range(24.0, 34.0), w_h, rng.randf_range(26.0, 34.0), Basis(Vector3.UP, deg_to_rad(rng.randf_range(-12.0, 12.0))), k, rng, int(absf(z_w)))
		# ржавые магистрали вдоль стен
		batch.box(Vector3(sx_w * 26.0, 3.2, 40.0), Vector3(0.7, 0.7, 100.0), m_pipe, false)
		batch.box(Vector3(sx_w * 26.0, 5.6, 40.0), Vector3(0.45, 0.45, 100.0), m_steel, false)
		for zp_arch: float in [20.0, 46.0, 70.0]:
			batch.box(Vector3(sx_w * 26.0, 6.5, zp_arch), Vector3(0.4, 13.0, 0.4), m_ds, false)
	var avenue_light := OmniLight3D.new()
	avenue_light.position = Vector3(0.0, 16.0, 42.0)
	avenue_light.light_color = Color(0.86, 0.88, 0.94)
	avenue_light.light_energy = 1.5
	avenue_light.omni_range = 65.0
	root_node.add_child(avenue_light)
	_place_silhouette_human_180cm(batch, Vector3(0.0, 0.0, 68.0))

	var stats: Dictionary = batch.commit(root_node)
	return {"node": root_node, "stats": stats, "size": Vector3(460.0, 640.0, 520.0)}



# ---------------------------------------------------------------- shared pieces

## Несущая плита с рёбрами снизу и 4 пилонами на ярус вниз.
static func _base_deck(batch, rect: Rect2, y: float, pylons: bool) -> void:
	var c := rect.get_center()
	batch.box(Vector3(c.x, y - 0.5, c.y), Vector3(rect.size.x, 1.0, rect.size.y), _Mats.concrete(), true)
	for s: float in [-1.0, 1.0]:
		batch.box(Vector3(c.x + s * (rect.size.x * 0.5 - 0.6), y - 1.45, c.y), Vector3(1.2, 0.9, rect.size.y), _Mats.concrete_dark(), false)
		batch.box(Vector3(c.x, y - 1.45, c.y + s * (rect.size.y * 0.5 - 0.6)), Vector3(rect.size.x, 0.9, 1.2), _Mats.concrete_dark(), false)
	if pylons:
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				batch.box(Vector3(c.x + sx * (rect.size.x * 0.5 - 1.3), y - 13.0, c.y + sz * (rect.size.y * 0.5 - 1.3)), Vector3(PYLON, 24.0, PYLON), _Mats.concrete_dark(), true)
		# Связи между пилонами на середине высоты (рама вместо 4 отдельных столбов).
		var px := rect.size.x * 0.5 - 1.3
		var pz := rect.size.y * 0.5 - 1.3
		for s2: float in [-1.0, 1.0]:
			batch.box(Vector3(c.x, y - 13.0, c.y + s2 * pz), Vector3(px * 2.0, 1.4, 1.2), _Mats.concrete_dark(), false)
			batch.box(Vector3(c.x + s2 * px, y - 13.0, c.y), Vector3(1.2, 1.4, pz * 2.0), _Mats.concrete_dark(), false)


## Парапет по периметру прямоугольника с проёмом-портом 4 м в середине каждой стороны, плюс порт.
static func _edge_ports(batch, ctx: Dictionary, rect: Rect2, y: float) -> void:
	var half := rect.size.x * 0.5
	for s: float in [-1.0, 1.0]:
		_CB._parapet_run(batch, Vector3(s * (half - 0.14), y, 0), false, -half, half, [Vector2(-PORT_W * 0.5, PORT_W * 0.5)])
		_CB._parapet_run(batch, Vector3(0, y, s * (half - 0.14)), true, -half, half, [Vector2(-PORT_W * 0.5, PORT_W * 0.5)])
	for d in DIRS:
		(ctx["ports"] as Array).append({"pos": d * half + Vector3(0, y, 0), "dir": d, "level": y})


static func _roof_parapet(batch, rect: Rect2, y: float, holes: Array) -> void:
	var half := rect.size.x * 0.5
	for s: float in [-1.0, 1.0]:
		_CB._parapet_run(batch, Vector3(s * (half - 0.14), y, 0), false, -half, half, [])
		_CB._parapet_run(batch, Vector3(0, y, s * (half - 0.14)), true, -half, half, [])


static func _add_ladder(ctx: Dictionary, local_pos: Vector3, height: float) -> void:
	var lad := _LadderScene.instantiate()
	lad.height = height
	lad.position = local_pos
	(ctx["node"] as Node3D).add_child(lad)
	(ctx["ladders"] as Array).append(lad)


static func _add_elevator(ctx: Dictionary, local_pos: Vector3, travel: float) -> void:
	var elev := _ElevatorScene.instantiate()
	elev.travel_height = travel
	elev.requires_act2 = false
	elev.position = local_pos
	(ctx["node"] as Node3D).add_child(elev)
	(ctx["elevators"] as Array).append(elev)


## Ограждение вдоль консоли в направлении d: смещение perp_off поперёк оси, участок [from, to] от центра по оси d.
static func _rail_arm(batch, d: Vector3, perp_off: float, y: float, from_d: float, to_d: float) -> void:
	var along_x := absf(d.x) > 0.5
	var sgn := d.x + d.z
	var lo := minf(from_d * sgn, to_d * sgn)
	var hi := maxf(from_d * sgn, to_d * sgn)
	var perp := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	_CB._parapet_run(batch, Vector3(0, y, 0) + perp * perp_off, along_x, lo, hi, [])


## Бокс в локальных координатах модуля (повёрнутых basis) -> мировая коллизия без меша.
static func _local_box(batch, basis: Basis, local_center: Vector3, size: Vector3) -> void:
	batch.box(basis * local_center, size, null, true, basis)


## Размер AABB повёрнутого на кратный 90° бокса в мировых осях, высота подменяется.
static func _rot_size(basis: Basis, size: Vector3, height: float) -> Vector3:
	var w := absf((basis * Vector3(size.x, 0, 0)).x) + absf((basis * Vector3(0, 0, size.z)).x)
	var d := absf((basis * Vector3(size.x, 0, 0)).z) + absf((basis * Vector3(0, 0, size.z)).z)
	return Vector3(w, height, d)


## Размер бокса «длина вдоль стороны × высота × толщина» для стороны dir (толщина — вдоль dir).
static func _rot_dir_size(dir: Vector3, along: float, height: float, thick: float) -> Vector3:
	return Vector3(thick, height, along) if absf(dir.x) > 0.5 else Vector3(along, height, thick)


## Ставит модуль, вписывая в ширину×высоту (глубина — пропорционально ширине). Спина модуля — в pos,
## лицо смотрит в face_dir; низ — на pos.y.
static func _place_fit(batch, info: Dictionary, pos: Vector3, face_dir: Vector3, width: float, height: float) -> void:
	var path := str(info["path"])
	var e: Dictionary = MegaMeshLib.entry(path)
	if not e.get("ok", false):
		return
	var aabb: AABB = e["aabb"]
	var sx := width / aabb.size.x
	var sy := height / aabb.size.y
	var yaw: float = _Batch.yaw_to(Vector3(0, 0, 1), face_dir)
	var pivot := aabb.position + aabb.size * Vector3(0.5, 0.0, 0.0)
	var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(sx, sy, sx)), pos) * Transform3D(Basis.IDENTITY, -pivot)
	batch.model_xf(path, xf, _Batch.Lod.NEAR, false)
