extends RefCounted
## Архитектура макроблока 96×48×96 м (контент, без логики стриминга).
## Все функции — чистые функции координат макроблока: одинаковый вход даёт одинаковую геометрию.
##
## * КОЛОДЕЦ — четыре мегафасада Almeida на стенах шахты + сквозной мегапилон по центру.
## * Остальные районы — центральное высотное ядро-башня с пилонами, ярусами и окнами.
## Ни у чего здесь нет коллизии: реальные переходы принадлежат ячейкам CellBuilder.

const _Grid := preload("res://world/gen/WorldGrid.gd")
const _Mats := preload("res://world/WorldMaterials.gd")
const _Batch := preload("res://core/WorldBatch.gd")
const _Facade := preload("res://world/gen/MegaFacade.gd")
const _FacadeDetail := preload("res://world/gen/FacadeDetailKit.gd")


static func _rng(h: int, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = h * 31 + salt
	return rng


static func origin(m: Vector3i) -> Vector3:
	return Vector3(m * _Grid.MACRO_SIZE) * _Grid.CELL_SIZE


static func size() -> Vector3:
	return Vector3(_Grid.MACRO_SIZE) * _Grid.CELL_SIZE


## Макроблоки за вертикальными границами мира не строятся.
static func exists(m: Vector3i) -> bool:
	var first := m * _Grid.MACRO_SIZE
	return first.y < _Grid.MAX_BACKBONE_TIER_Y and first.y >= _Grid.MIN_BACKBONE_TIER_Y


static func is_well(m: Vector3i) -> bool:
	return _Grid.district(m * _Grid.MACRO_SIZE) == _Grid.DISTRICT_WELL


## Стены колодца: [позиция, поворот Y] в мировых координатах.
static func well_walls(m: Vector3i) -> Array:
	var o := origin(m)
	var s := size()
	return [
		[Vector3(o.x + 6.0, o.y, o.z + s.z * 0.5), PI * 0.5],
		[Vector3(o.x + s.x - 6.0, o.y, o.z + s.z * 0.5), -PI * 0.5],
		[Vector3(o.x + s.x * 0.5, o.y, o.z + 6.0), 0.0],
		[Vector3(o.x + s.x * 0.5, o.y, o.z + s.z - 6.0), PI],
	]


static func well_wall_span() -> Vector2:
	return Vector2(size().x - 24.0, size().y)


## Сквозной решётчатый мегапилон с огнями в глубине колодца.
static func well_core(batch, m: Vector3i) -> void:
	var o := origin(m)
	var s := size()
	var cx := o.x + s.x * 0.5
	var cz := o.z + s.z * 0.5
	var cy := o.y + s.y * 0.5
	var cdark: Material = _Mats.concrete_dark()
	var dsteel: Material = _Mats.dark_steel()
	for sx: float in [-4.5, 4.5]:
		for sz: float in [-4.5, 4.5]:
			batch.box(Vector3(cx + sx, cy, cz + sz), Vector3(2.2, s.y, 2.2), cdark, false)
	for k in 3:
		var by := o.y + 8.0 + float(k) * 16.0
		batch.box(Vector3(cx, by, cz), Vector3(12.0, 1.4, 12.0), dsteel, false)
		batch.box(Vector3(cx, by + 1.0, cz), Vector3(2.4, 0.25, 2.4), _Mats.emissive_amber_dim(), false)
	batch.model("res://assets/models/raw_ingested/raw_40b8cad9a1.glb", Vector3(cx, o.y + 24.0, cz), 30.0, Vector3(0, 0, 1), Vector3(1, 0, 0), _Batch.Lod.MID, Vector3(0.5, 0.5, 0.5), false, Color(0.62, 0.67, 0.74))
	batch.model("res://assets/models/raw_ingested/raw_a9e8348240.glb", Vector3(cx, o.y + 40.0, cz), 28.0, Vector3(1, 0, 0), Vector3(0, 0, 1), _Batch.Lod.MID, Vector3(0.5, 0.0, 0.5), false, Color(0.66, 0.71, 0.78))


## Центральная несущая масса района: ядро, пилоны, капитальные ярусы, окна, верхний объём.
## Находится в пределах 12-метрового квартального сердечника, вне магистральных проходов.
static func solid_shell(batch, m: Vector3i) -> void:
	var o := origin(m)
	var s := size()
	var x0 := o.x
	var y0 := o.y
	var z0 := o.z
	var district := _Grid.district(m * _Grid.MACRO_SIZE)
	var cdark: Material = _Mats.concrete_dark()
	var fac: Material = _Facade.palette_for_district(district)
	var h := _Grid.hash3(m, 61)
	var tower_wall: Material = _Mats.painted_panel_variant(h & 3)
	var service: Material = _Mats.corrugated_grey_variant((h >> 3) & 2)
	var dsteel: Material = _Mats.dark_steel()
	var profile := _Facade.profile_for_district(district)
	var cx := x0 + s.x * 0.5
	var cz := z0 + s.z * 0.5
	var core_w := 14.0 if profile != "narrow_stack_towers" else 10.0
	var core_h := s.y + 16.0
	batch.box(Vector3(cx, y0 + core_h * 0.5 - 8.0, cz), Vector3(core_w, core_h, core_w), tower_wall, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var px := cx + float(sx) * 10.0
			var pz := cz + float(sz) * 10.0
			batch.box(Vector3(px, y0 + s.y * 0.5 - 6, pz), Vector3(3.4, s.y + 12, 3.4), cdark, false)
			batch.box(Vector3(px, y0 + s.y + 4, pz), Vector3(4.2, 8.0, 4.2), fac, false)
			batch.box(Vector3(px, y0 + s.y + 8.15, pz), Vector3(4.4, 0.3, 4.4), _Mats.roof_membrane(), false)
			batch.box(Vector3(px, y0 + s.y + 8.8, pz), Vector3(1.6, 1.0, 1.6), dsteel, false)
	for level in [12.0, 28.0, 44.0]:
		batch.box(Vector3(cx, y0 + level - 1.10, cz), Vector3(core_w + 9, 0.18, core_w + 9), service, false)
		batch.box(Vector3(cx, y0 + level, cz), Vector3(core_w + 9, 2.0, core_w + 9), _Mats.roof_membrane(), false)
		for seam in [-1.0, 0.0, 1.0]:
			batch.box(Vector3(cx + seam * core_w * 0.30, y0 + level + 1.04, cz), Vector3(0.12, 0.07, core_w + 7), dsteel, false)
		batch.box(Vector3(cx, y0 + level + 1.08, cz - core_w * 0.42), Vector3(core_w * 0.82, 0.14, 0.42), _Mats.mega_rust_pipe(), false)
		for unit_side in [-1.0, 1.0]:
			var up := Vector3(cx + float(unit_side) * core_w * 0.30, y0 + level + 1.55, cz + core_w * 0.18)
			batch.box(up, Vector3(2.4, 1.0, 2.8), dsteel, false)
			for slit in 4:
				batch.box(up + Vector3(0, -0.25 + float(slit) * 0.17, 1.43), Vector3(1.9, 0.06, 0.08), _Mats.mega_rust_steel(), false)
		# Сид фиксирован: пересборка (смена LOD) не должна менять вид технических ярусов.
		_Facade.technical_band(batch, Rect2(cx - core_w * 0.5, cz + core_w * 0.5 + 0.6, core_w, 3), y0 + level, 1.0, district, _rng(h, int(level) * 2))
		_Facade.technical_band(batch, Rect2(cx - core_w * 0.5, cz - core_w * 0.5 - 0.6, core_w, 3), y0 + level, -1.0, district, _rng(h, int(level) * 2 + 1))
	# Рифлёные сервисные этажи через 8 м на всех четырёх гранях ядра.
	for floor_y in range(2, int(core_h - 5), 8):
		var fy := y0 + float(floor_y)
		batch.box(Vector3(cx, fy, cz + core_w * 0.5 + 0.13), Vector3(core_w - 0.4, 0.90, 0.20), service, false)
		batch.box(Vector3(cx, fy, cz - core_w * 0.5 - 0.13), Vector3(core_w - 0.4, 0.90, 0.20), service, false)
		batch.box(Vector3(cx + core_w * 0.5 + 0.13, fy, cz), Vector3(0.20, 0.90, core_w - 0.4), service, false)
		batch.box(Vector3(cx - core_w * 0.5 - 0.13, fy, cz), Vector3(0.20, 0.90, core_w - 0.4), service, false)
	# Этажные пояса каждые 4 м и угловые стояки.
	for level in range(4, int(core_h - 6), 4):
		batch.box(Vector3(cx, y0 + float(level), cz), Vector3(core_w + 0.5, 0.32, core_w + 0.5), cdark, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			batch.box(Vector3(cx + float(sx) * (core_w * 0.5 + 0.12), y0 + core_h * 0.5 - 8.0, cz + float(sz) * (core_w * 0.5 + 0.12)), Vector3(0.3, core_h - 4.0, 0.3), _Mats.mega_rust_pipe(), false)
	# Плотная оконная сетка на всех четырёх сторонах ядра.
	for face_index in 4:
		var yaw := float(face_index) * PI * 0.5
		var basis := Basis(Vector3.UP, yaw)
		var normal := basis * Vector3.BACK
		for row in range(6, int(core_h - 8), 8):
			for col in [-0.36, -0.18, 0.0, 0.18, 0.36]:
				var local: Vector3 = Vector3(col * core_w, y0 + float(row), core_w * 0.5 + 0.35)
				_FacadeDetail.window(batch, Vector3(cx, 0, cz) + basis * local, normal, 1.9, 2.8, (row / 4 + face_index) % 3 as int)
	# Верхний объём сопряжён с ядром и пилонами.
	batch.box(Vector3(cx, y0 + s.y + 4.0, cz), Vector3(core_w + 12, 10.0, core_w + 10), fac, false)
	batch.box(Vector3(cx, y0 + s.y + 9.5, cz), Vector3(core_w + 14, 1.0, core_w + 12), _Mats.roof_membrane(), false)
	for offset in [-0.28, 0.28]:
		for side in [-1.0, 1.0]:
			batch.box(Vector3(cx + core_w * offset, y0 + s.y + 10.1, cz + core_w * side * 0.28), Vector3(2.6, 1.1, 3.2), dsteel, false)
			for slit in 4:
				batch.box(Vector3(cx + core_w * offset, y0 + s.y + 10.35 + float(slit) * 0.17, cz + core_w * side * 0.28 + 1.63), Vector3(2.1, 0.06, 0.08), _Mats.mega_rust_steel(), false)
	for seam in [-0.4, 0.0, 0.4]:
		batch.box(Vector3(cx + core_w * seam, y0 + s.y + 10.04, cz), Vector3(0.13, 0.08, core_w + 10), dsteel, false)
	batch.model("res://assets/models/raw_ingested/raw_c159e2c926.glb", Vector3(cx, y0 + 35.5, cz), 18.0, Vector3(1, 0, 0), Vector3(1, 0, 0), _Batch.Lod.MID, Vector3(0.5, 0.5, 0.5), false, Color(0.72, 0.76, 0.82))
