class_name MegaFacade
extends RefCounted
## Мегафасад и башенные секции по Almeida et al., ICCC'25 «Ruled by Utopia».
## Чисто визуальный слой: без коллизии, слитые коробки + MultiMesh.
##
## Локальная система узла фасада: X — вдоль стены (ширина span.x, по центру origin), Y — вверх
## (высота span.y от origin), Z — глубина: рельеф выступает от плоскости стены z = 0 в сторону
## depth_sign·Z не дальше MAX_DEPTH.
##
## Алгоритм Almeida:
## 1. Основание секции рекурсивно делится split-грамматикой на основания башен.
## 2. Каждая башня вытягивается вверх на rand(MIN_H, MAX_H).
## 3. Башни, отстающие от самой высокой не больше чем на FILLER_TOLERANCE·tallest,
##    дотягиваются филлером (выравнивание кровли секции под следующую).
## 4. Огибающая верхушек масштабируется на rand(CONTRACT, EXPAND) — основание следующей секции.
## 5. Видимые грани башен бьются по человеческому шагу этажа (~4 м = пол-яруса) и простенка (~6 м):
##    пилястры, межэтажные пояса, глубокие ниши лоджий, тёмные окна и редкие тёплые огни.

const _Batch := preload("res://core/WorldBatch.gd")
const _Mats := preload("res://world/WorldMaterials.gd")
const _Modules := preload("res://world/gen/FacadeModules.gd")
const _MeshLib := preload("res://core/MegaMeshLib.gd")
const _Detail := preload("res://world/gen/FacadeDetailKit.gd")

const MAX_DEPTH := 14.0
const MIN_BASE := 10.0
const MAX_BASE := 24.0
const MIN_DEPTH_STEP := 4.0
const MIN_H := 10.0
const MAX_H := 24.0
const FILLER_TOLERANCE := 0.32
const CONTRACT := 0.68
const EXPAND := 1.22
const MAX_SECTIONS := 5
## Человеческий масштаб фасада: 6 м пролёт × 4 м этаж (ровно 2 этажа на 8-метровый ярус).
const GRID := Vector2(6.0, 4.0)
const FALLBACK := {"path": "", "kind": _Modules.FALLBACK_KIND, "cell_size": Vector2i.ONE}


static func build(parent: Node3D, origin: Vector3, seed_value: int, span: Vector2, depth_sign: float, district: String = "", detail: bool = true, micro_detail: bool = true, incremental: bool = false) -> Dictionary:
	var node := Node3D.new()
	node.name = "MegaFacade"
	node.position = origin
	parent.add_child(node)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.055
	var dz := -1.0 if depth_sign < 0.0 else 1.0
	var batch := _Batch.new()
	batch.batch_detail = detail
	batch.micro_detail = micro_detail
	var stats := {"sections": 0, "towers": 0, "fillers": 0, "modules": 0, "glb_modules": 0}
	var base := Rect2(-span.x * 0.5, 0.0, span.x, MAX_DEPTH)
	var y := 0.0
	while int(stats["sections"]) < MAX_SECTIONS and span.y - y >= MIN_H * 0.5 and base.size.x >= MIN_BASE * 0.5:
		var bases: Array[Rect2] = []
		_split(base, rng, bases)
		var remaining := span.y - y
		var heights: Array[float] = []
		var tallest := 0.0
		for b in bases:
			var h := minf(snappedf(rng.randf_range(MIN_H, MAX_H), GRID.y), remaining)
			heights.append(h)
			tallest = maxf(tallest, h)
		var top := Rect2()
		var has_top := false
		for i in bases.size():
			var h := heights[i]
			var filled := h < tallest and tallest - h <= tallest * FILLER_TOLERANCE
			if filled:
				_filler_cap(batch, bases[i], y + h, tallest - h, dz)
				stats["fillers"] = int(stats["fillers"]) + 1
			var covered := _covered_front(bases, heights, i)
			_tower(batch, bases[i], y, h, dz, noise, rng, stats, covered)
			if filled or h >= tallest:
				top = top.merge(bases[i]) if has_top else bases[i]
				has_top = true
		# Несущая плита-карниз между секциями + косые подкосы при расширении следующей секции.
		var k := rng.randf_range(CONTRACT, EXPAND)
		var next_w := minf(top.size.x * k, span.x)
		var next_d := clampf(top.end.y * k, MIN_DEPTH_STEP, MAX_DEPTH)
		var next_cx := clampf(top.get_center().x, -span.x * 0.5 + next_w * 0.5, span.x * 0.5 - next_w * 0.5)
		var next_base := Rect2(next_cx - next_w * 0.5, 0.0, next_w, next_d)
		_section_transfer_slab(batch, top, next_base, y + tallest, dz)
		# Крупный технический ярус разрывает повторяющуюся сетку окон и раскрывает функцию биома.
		if batch.batch_detail and district != "" and remaining - tallest >= 11.0 and (int(stats["sections"]) + seed_value) % 2 == 0:
			var band_rng := RandomNumberGenerator.new()
			band_rng.seed = hash(Vector2i(seed_value, int(stats["sections"])))
			technical_band(batch, next_base, y + tallest, dz, district, band_rng)
		stats["towers"] = int(stats["towers"]) + bases.size()
		stats["sections"] = int(stats["sections"]) + 1
		y += tallest
		base = next_base
	stats["node"] = node
	if incremental:
		stats["job"] = batch.begin_commit(node)
	else:
		var committed: Dictionary = batch.commit(node)
		stats["shapes"] = int(committed.get("shapes", 0))
		stats["batch"] = committed
	return stats


static func profile_for_district(district: String) -> String:
	match district:
		"ЖИЛОЙ": return "terraced_habitation"
		"СОРТИРОВКА": return "broad_processing_decks"
		"АРХИВ": return "narrow_stack_towers"
		"ПНЕВМОМАГИСТРАЛЬ": return "vertical_manifold"
		"КОЛОДЕЦ": return "canyon_buttresses"
		"МОНОЛИТ": return "heavy_stepped_mass"
		"МАШИННЫЙ ЗАЛ": return "machine_cathedral"
	return "generic"

static func palette_for_district(district: String) -> Material:
	match district:
		"ЖИЛОЙ": return _Mats.facade_warm()
		"СОРТИРОВКА": return _Mats.panel_painted()
		"АРХИВ": return _Mats.wall_dark()
		"ПНЕВМОМАГИСТРАЛЬ": return _Mats.corrugated()
		"КОЛОДЕЦ": return _Mats.mega_concrete_stained()
		"МОНОЛИТ": return _Mats.mega_concrete_board()
		"МАШИННЫЙ ЗАЛ": return _Mats.girder()
	return _Mats.facade()

static func technical_band(batch, base: Rect2, y: float, dz: float, district: String, rng: RandomNumberGenerator) -> void:
	var center := Vector3(base.get_center().x, y + 2.0, dz * (base.end.y + 0.4))
	var width := maxf(6.0, base.size.x)
	var depth := minf(4.0, base.size.y)
	var frame: Material = _Mats.dark_steel()
	var trim: Material = _Mats.mega_rust_steel()
	var body: Material = palette_for_district(district)
	# Пояс высотой 4 м: несущие кромки, углублённая машинная камера и крупные кронштейны.
	batch.box(center, Vector3(width + 0.8, 4.0, depth + 1.0), frame, false)
	batch.box(center + Vector3(0, 0, dz * (depth * 0.5 + 0.6)), Vector3(width - 0.5, 3.1, 0.35), body, false)
	for side in [-1.0, 1.0]:
		batch.box(center + Vector3(0, float(side) * 2.1, dz * 0.3), Vector3(width + 1.5, 0.42, depth + 1.8), trim, false)
	match district:
		"ПНЕВМОМАГИСТРАЛЬ":
			for i in 3:
				var x := center.x + (float(i) - 1.0) * width * 0.26
				batch.box(Vector3(x, y + 6.5, center.z), Vector3(1.5, 9.0, 1.5), _Mats.mega_rust_pipe(), false)
				for yy in [y + 3.0, y + 7.0, y + 10.0]:
					batch.box(Vector3(x, yy, center.z), Vector3(2.0, 0.35, 2.0), frame, false)
		"АРХИВ":
			for i in maxi(2, int(width / 3.5)):
				var x := center.x - width * 0.45 + float(i) * width * 0.90 / float(maxi(1, int(width / 3.5) - 1))
				batch.box(Vector3(x, y + 4.5, center.z + dz * 1.0), Vector3(1.2, 5.0, 1.2), body, false)
		"ЖИЛОЙ":
			for i in maxi(2, int(width / 6.0)):
				var x := center.x - width * 0.42 + float(i) * width * 0.84 / float(maxi(1, int(width / 6.0) - 1))
				batch.box(Vector3(x, y + 0.3, center.z + dz * 2.0), Vector3(3.5, 0.35, 3.0), _Mats.concrete(), false)
				batch.box(Vector3(x, y + 1.35, center.z + dz * 3.35), Vector3(3.5, 0.12, 0.12), trim, false)
		"МАШИННЫЙ ЗАЛ", "СОРТИРОВКА":
			for i in maxi(2, int(width / 4.0)):
				var x := center.x - width * 0.43 + float(i) * width * 0.86 / float(maxi(1, int(width / 4.0) - 1))
				batch.box(Vector3(x, y + 2.0, center.z + dz * 1.4), Vector3(2.2, 2.2, 1.5), body, false)
				for slit in 4:
					batch.box(Vector3(x, y + 1.25 + float(slit) * 0.45, center.z + dz * 2.2), Vector3(1.8, 0.12, 0.2), trim, false)
		_:
			for i in maxi(2, int(width / 7.0)):
				var x := center.x - width * 0.43 + float(i) * width * 0.86 / float(maxi(1, int(width / 7.0) - 1))
				batch.box(Vector3(x, y - 1.6, center.z + dz * 1.2), Vector3(0.65, 3.8, 1.0), trim, false, Basis(Vector3.RIGHT, dz * rng.randf_range(0.25, 0.48)))

static func _split(r: Rect2, rng: RandomNumberGenerator, out: Array[Rect2]) -> void:
	var can_cut_x := r.size.x >= 2.0 * MIN_BASE
	if can_cut_x and (r.size.x > MAX_BASE or rng.randf() < 0.52):
		var cut := clampf(snappedf(r.size.x * rng.randf_range(0.32, 0.68), 2.0), MIN_BASE, r.size.x - MIN_BASE)
		_split(Rect2(r.position.x, r.position.y, cut, r.size.y), rng, out)
		_split(Rect2(r.position.x + cut, r.position.y, r.size.x - cut, r.size.y), rng, out)
		return
	if r.size.y >= 2.0 * MIN_DEPTH_STEP and rng.randf() < 0.42:
		var dcut := snappedf(rng.randf_range(MIN_DEPTH_STEP, r.size.y - MIN_DEPTH_STEP), 1.0)
		out.append(Rect2(r.position.x, r.position.y, r.size.x, dcut))
		out.append(Rect2(r.position.x, r.position.y + dcut, r.size.x, r.size.y - dcut))
		return
	out.append(r)


static func _filler_cap(batch, r: Rect2, y0: float, fh: float, dz: float) -> void:
	if fh < 0.5:
		return
	var inset_d := maxf(1.5, r.size.y - 1.2)
	var center := Vector3(r.get_center().x, y0 + fh * 0.5, dz * r.get_center().y)
	batch.box(center, Vector3(maxf(2.0, r.size.x - 0.8), fh, inset_d), _Mats.concrete_dark(), false)


static func _section_transfer_slab(batch, cur_top: Rect2, next_base: Rect2, y_top: float, dz: float) -> void:
	var union := cur_top.merge(next_base)
	var d := union.end.y + 0.6
	var c := Vector3(union.get_center().x, y_top - 0.43, dz * d * 0.5)
	batch.box(c, Vector3(union.size.x + 0.8, 0.7, d), _Mats.concrete_dark(), false)
	# Если верхняя секция нависает консолью вперёд, ставим наклонные стальные раскосы под консоль.
	if next_base.end.y > cur_top.end.y + 1.2:
		var overhang := next_base.end.y - cur_top.end.y
		var n_struts := maxi(2, int(floor(next_base.size.x / 10.0)) + 1)
		for i in n_struts:
			var sx := next_base.position.x + 1.2 + (next_base.size.x - 2.4) * (float(i) / float(maxi(1, n_struts - 1)))
			var z_mid := dz * (cur_top.end.y + overhang * 0.5)
			var tilt := Basis(Vector3.RIGHT, dz * 0.58)
			var height := overhang * 1.75
			var half_y := (height * absf(tilt.y.y) + 0.45 * absf(tilt.z.y)) * 0.5
			batch.box(Vector3(sx, y_top - 0.3 - half_y, z_mid), Vector3(0.45, height, 0.45), _Mats.dark_steel(), false, tilt)


static func _tower(batch, r: Rect2, y0: float, h: float, dz: float, noise: FastNoiseLite, rng: RandomNumberGenerator, stats: Dictionary, covered: float) -> void:
	var body_mat: Material = _Mats.facade() if rng.randf() < 0.62 else _Mats.facade_warm()
	var center := Vector3(r.get_center().x, y0 + h * 0.5, dz * (r.position.y + r.size.y * 0.5))
	batch.box(center, Vector3(r.size.x, h, r.size.y), body_mat, false)
	if covered >= h:
		return
	var front_z := dz * r.end.y
	if not batch.batch_detail:
		_coarse_front(batch, r, y0 + covered, h - covered, front_z, dz, noise, stats)
		return
	# Вертикальные угловые пилястры башни — дают чёткий читаемый контур и путь нагрузки.
	for sx: float in [-1.0, 1.0]:
		var px := r.get_center().x + sx * (r.size.x * 0.5 - 0.32)
		batch.box(Vector3(px, y0 + (h + covered) * 0.5, front_z + dz * 0.18), Vector3(0.64, h - covered, 0.42), _Mats.concrete_dark(), false)
	var col_step := GRID.x if batch.micro_detail else 8.0
	var row_step := GRID.y if batch.micro_detail else 6.0
	var cols := maxi(1, floori(r.size.x / col_step))
	var rows := maxi(1, floori(h / row_step))
	var cw := r.size.x / float(cols)
	var ch := h / float(rows)
	# Межэтажные бетонные пояса (spandrel bands) на каждом ярусе.
	for row in range(1, rows + 1):
		var by := y0 + float(row) * ch - 0.18
		if by > y0 + covered:
			batch.box(Vector3(r.get_center().x, by, front_z + dz * 0.14), Vector3(r.size.x, 0.36, 0.32), _Mats.concrete(), false)
	# Промежуточные вертикальные стойки между колонками модулей.
	for col in range(1, cols):
		var mx := r.position.x + float(col) * cw
		batch.box(Vector3(mx, y0 + (h + covered) * 0.5, front_z + dz * 0.10), Vector3(0.32, h - covered, 0.24), _Mats.concrete_dark(), false)
	# Боковые грани выступающих башен: узкие щелевые окна по этажам, чтобы боковины не были глухими коробками.
	if r.size.y >= 6.0 and batch.micro_detail:
		_side_slits(batch, r, y0, rows, ch, dz, noise)
	var used := {}
	for row in rows:
		if (float(row) + 1.0) * ch <= covered:
			continue
		for col in cols:
			if used.has(Vector2i(col, row)):
				continue
			var x0 := r.position.x + col * cw
			var yb := y0 + row * ch
			var n := noise.get_noise_3d(x0 + cw * 0.5, yb + ch * 0.5, front_z * 2.5)
			var idx := clampi(floori((n * 0.5 + 0.5) * _Modules.MODULES.size()), 0, _Modules.MODULES.size() - 1)
			var m: Dictionary = _Modules.MODULES[idx]
			var cells: Vector2i = m.get("cell_size", Vector2i(1, 1))
			if not _fits(used, col, row, cells, cols, rows):
				m = FALLBACK
				cells = Vector2i(1, 1)
			for i in cells.x:
				for j in cells.y:
					used[Vector2i(col + i, row + j)] = true
			var w := cw * cells.x
			var mh := ch * cells.y
			var anchor := Vector3(x0 + w * 0.5, yb, front_z)
			var placed := false
			if str(m["path"]) != "":
				placed = _place_glb(batch, m, anchor, w, mh, dz)
				if placed:
					stats["glb_modules"] = int(stats["glb_modules"]) + 1
			if not placed:
				var kind := str(m["kind"]) if str(m["path"]) == "" else _Modules.FALLBACK_KIND
				_place_procedural(batch, kind, anchor, w, mh, dz, n)
			stats["modules"] = int(stats["modules"]) + 1


static func _covered_front(bases: Array[Rect2], heights: Array[float], index: int) -> float:
	var r := bases[index]
	for other in bases.size():
		var b := bases[other]
		if is_equal_approx(b.position.y, r.end.y) and b.position.x <= r.position.x and b.end.x >= r.end.x:
			return heights[other]
	return 0.0


static func _coarse_front(batch, r: Rect2, y0: float, h: float, z: float, dz: float, noise: FastNoiseLite, stats: Dictionary) -> void:
	var bands := maxi(1, floori(h / 9.0))
	var x := r.get_center().x
	for row in bands:
		var y := y0 + h * (float(row) + 0.53) / float(bands)
		var warm := noise.get_noise_3d(x, y, z) > 0.5
		batch.box(Vector3(x, y, z + dz * 0.075), Vector3(r.size.x * 0.76, clampf(h / float(bands) * 0.18, 0.25, 1.3), 0.14), _Mats.emissive_amber_dim() if warm else _Mats.window_dark(), false)
	stats["modules"] = int(stats["modules"]) + bands


static func _side_slits(batch, r: Rect2, y0: float, rows: int, ch: float, dz: float, noise: FastNoiseLite) -> void:
	var z_mid := dz * (r.position.y + r.size.y * 0.55)
	for sx: float in [-1.0, 1.0]:
		var x_face := r.get_center().x + sx * r.size.x * 0.5
		for row in rows:
			var wy := y0 + (float(row) + 0.52) * ch
			var lit := noise.get_noise_3d(x_face * 1.7, wy * 2.1, z_mid) > 0.48
			_Detail.window(batch, Vector3(x_face, wy, z_mid), Vector3(sx, 0, 0), minf(2.4, r.size.y * 0.4), ch * 0.46, 0 if lit else 1)


static func _fits(used: Dictionary, col: int, row: int, cells: Vector2i, cols: int, rows: int) -> bool:
	if col + cells.x > cols or row + cells.y > rows:
		return false
	for i in cells.x:
		for j in cells.y:
			if used.has(Vector2i(col + i, row + j)):
				return false
	return true


static func _place_glb(batch, m: Dictionary, anchor: Vector3, w: float, h: float, dz: float) -> bool:
	var path := str(m["path"])
	var e: Dictionary = _MeshLib.entry(path)
	if not e.get("ok", false):
		return false
	var aabb: AABB = e["aabb"]
	var front: Vector3 = m["front"]
	var width_axis := Vector3(0, 0, 1) if absf(front.x) > 0.5 else Vector3(1, 0, 0)
	var native_w := absf(aabb.size.dot(width_axis))
	var native_h := aabb.size.y
	var native_d := absf(aabb.size.dot(front))
	if minf(native_w, minf(native_h, native_d)) < 0.001:
		return false
	var sw := w / native_w
	var sh := h / native_h
	# Без анизотропного расплющивания > 2.1×: для одностворчатых модулей (delivery_door) не растягиваем по ширине,
	# а ставим в натуральных пропорциях по центру проёма.
	if sw > sh * 1.45:
		sw = sh
	if maxf(sw / sh, sh / sw) > 2.1:
		return false
	var sd := minf(minf(sw, sh), minf(1.65, h * 0.30) / native_d)
	var s := width_axis * sw + Vector3(0, sh, 0) + front.abs() * sd
	var pivot_anchor := Vector3(0.5, 0.0, 0.5) - front * 0.5
	anchor += Vector3(0, 0, dz * 0.025)
	var pivot := aabb.position + aabb.size * pivot_anchor
	var yaw: float = _Batch.yaw_to(front, Vector3(0, 0, dz))
	var root_xf := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(s), anchor) * Transform3D(Basis.IDENTITY, -pivot)
	var tint: Color = m.get("tint", Color(0.58, 0.63, 0.68))
	batch.model_xf(path, root_xf, _Batch.Lod.MID, false, tint)
	return true


## Архитектурные модули фасада в масштабе человека (окна ~1.2×1.8 м, балконное ограждение 1.1 м).
static func _place_procedural(batch, kind: String, anchor: Vector3, w: float, h: float, dz: float, n: float) -> void:
	var out := Vector3(0, 0, dz)
	match kind:
		"loggia":
			# Глубокая тёмная лоджия с бетонным парапетом 1.05 м и дверным проёмом внутри.
			batch.box(anchor + Vector3(0, h * 0.52, 0) + out * 0.08, Vector3(w * 0.82, h * 0.72, 0.22), _Mats.window_dark(), false)
			batch.box(anchor + Vector3(0, 0.55, 0) + out * 0.42, Vector3(w * 0.86, 1.05, 0.28), _Mats.concrete(), false)
			batch.box(anchor + Vector3(0, 1.12, 0) + out * 0.44, Vector3(w * 0.88, 0.08, 0.34), _Mats.steel(), false)
			if n > 0.22:
				batch.box(anchor + Vector3(-w * 0.18, h * 0.56, 0) + out * 0.21, Vector3(minf(1.1, w * 0.24), minf(1.6, h * 0.42), 0.06), _Mats.emissive_amber_dim(), false)
		"louver":
			# Вентиляционная шахтная решётка с горизонтальными ламелями.
			batch.box(anchor + Vector3(0, h * 0.48, 0) + out * 0.06, Vector3(w * 0.76, h * 0.68, 0.18), _Mats.dark_steel(), false)
			var slats := 4
			for i in slats:
				var sy := h * (0.22 + 0.52 * float(i) / float(slats - 1))
				batch.box(anchor + Vector3(0, sy, 0) + out * 0.20, Vector3(w * 0.74, 0.12, 0.22), _Mats.steel(), false)
		"niche":
			# Глухой технический блок с консольным кондиционером / почтовым коробом.
			batch.box(anchor + Vector3(0, h * 0.48, 0) + out * 0.08, Vector3(w * 0.78, h * 0.66, 0.24), _Mats.concrete_dark(), false)
			batch.box(anchor + Vector3(w * 0.16, h * 0.36, 0) + out * 0.42, Vector3(minf(1.6, w * 0.34), minf(1.2, h * 0.32), 0.65), _Mats.steel(), false)
		"grille":
			# Двухэтажная вертикальная шахтная решётка.
			batch.box(anchor + Vector3(0, h * 0.48, 0) + out * 0.06, Vector3(w * 0.76, h * 0.82, 0.16), _Mats.window_dark(), false)
			for i in 4:
				var x := -w * 0.27 + float(i) * w * 0.18
				batch.box(anchor + Vector3(x, h * 0.48, 0) + out * 0.20, Vector3(0.18, h * 0.82, 0.24), _Mats.steel(), false)
		"pipe_riser":
			# Вертикальные стояки пневмопочты по фасаду с хомутами.
			for sx: float in [-0.22, 0.22]:
				batch.box(anchor + Vector3(sx * w, h * 0.5, 0) + out * 0.34, Vector3(0.42, h * 0.96, 0.42), _Mats.steel(), false)
			for k in 3:
				var cy := h * (0.2 + 0.3 * float(k))
				batch.box(anchor + Vector3(0, cy, 0) + out * 0.32, Vector3(w * 0.68, 0.22, 0.52), _Mats.dark_steel(), false)
		"window_lit":
			_window_pair(batch, anchor, w, h, out, true, n)
		_:
			_window_pair(batch, anchor, w, h, out, n > 0.34, n)


static func _window_pair(batch, anchor: Vector3, w: float, h: float, out: Vector3, lit: bool, n: float) -> void:
	# Два независимых оконных объёма с откосами и стеклом; небольшой свет находится за ним.
	for i in 2:
		var sx := -1.0 if i == 0 else 1.0
		var wx := sx * w * 0.21
		var this_lit := lit and ((i == 0 and n > 0.0) or (i == 1 and n <= 0.0) or n > 0.66)
		var variant := 0 if this_lit else (3 if n < -0.42 else 1)
		var normal := Vector3(0, 0, signf(out.z))
		_Detail.window(batch, anchor + Vector3(wx, h * 0.51, 0), normal, minf(1.65, w * 0.36), minf(2.1, h * 0.54), variant)
