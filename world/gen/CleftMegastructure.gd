class_name CleftMegastructure
extends Node3D
## Автономная модель «Рассечённого Монолита-Арки». Основной генератор не изменяется.

const Mats = preload("res://world/WorldMaterials.gd")
const Batch = preload("res://core/WorldBatch.gd")
const Detail = preload("res://tools/hive_detail_kit.gd")

var boxes
var meshes: Dictionary = {}
var mats: Dictionary = {}
var rng := RandomNumberGenerator.new()
var world: Node3D
var detail = Detail.new()

func build_scene(include_staging: bool = true, defer_meshes: bool = false) -> void:
	rng.seed = 620318
	world = Node3D.new()
	add_child(world)
	boxes = Batch.new()
	boxes.near_range = 1800
	mats = {"concrete": Mats.mega_concrete_stained(), "board": Mats.mega_concrete_board(), "dark": Mats.mega_concrete_dark(), "void": Mats.mega_fracture_void(), "rust": Mats.mega_rust_pipe(), "steel": Mats.mega_rust_steel(), "black": Mats.window_glass(), "amber": Mats.emissive_amber(), "dim": Mats.emissive_amber_dim(), "wet": Mats.wet_rooftop()}
	# Локальная палитра: светлые силовые рёбра отделены от угольного тела.
	# Общие материалы города не изменяются.
	for key in ["board", "dark", "void"]:
		mats[key] = mats[key].duplicate()
	Mats.mul_albedo(mats["board"], Color(1.12, 1.08, 0.98))
	Mats.mul_albedo(mats["dark"], Color(0.65, 0.70, 0.77))
	Mats.mul_albedo(mats["void"], Color(0.42, 0.45, 0.49))
	if include_staging:
		lighting()
	detail.setup(self, 53381)
	gate()
	postal_transit_crown()
	if include_staging:
		avenue()
		for gz in range(-1050, 801, 85):
			for gx in range(-950, 951, 85):
				var xx := float(gx) + rng.randf_range(-20, 20)
				var zz := float(gz) + rng.randf_range(-20, 20)
				if absf(xx) < 125.0 and zz > -340.0 and zz < 180.0:
					continue
				var hh := rng.randf_range(35, 145)
				var ww := rng.randf_range(42, 75)
				var dd := rng.randf_range(42, 75)
				box(Vector3(xx, -60 + hh * 0.5, zz), Vector3(ww, hh, dd), "dark" if (gx + gz) % 3 != 0 else "concrete")
				for tier in 2:
					box(Vector3(xx, -60 + hh + 10 + float(tier) * 19, zz), Vector3(ww * (0.78 - tier * 0.15), 18, dd * (0.78 - tier * 0.15)), "board")
	if defer_meshes:
		return
	boxes.commit(world)
	for mat in meshes:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for item in meshes[mat]:
			st.append_from(item[0], 0, item[1])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = MegaMeshLib.anti_tile_from(mat)
		world.add_child(mi)
	print("GATE DETAILS ", detail.stats)


func box(p: Vector3, s: Vector3, key: String = "concrete", b: Basis = Basis.IDENTITY) -> void:
	boxes.box(p, s, mats[key], false, b)

func cylinder(p: Vector3, radius: float, height: float, key: String, b: Basis = Basis.IDENTITY, segments: int = 12) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	var mat: Material = mats[key]
	if not meshes.has(mat):
		meshes[mat] = []
	meshes[mat].append([mesh, Transform3D(b, p)])

func tube(a: Vector3, b: Vector3, radius: float, key: String = "steel") -> void:
	var delta := b - a
	cylinder((a + b) * 0.5, radius, delta.length(), key, Basis(Quaternion(Vector3.UP, delta.normalized())))

func lighting() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.065, 0.077, 0.09)
	sm.sky_horizon_color = Color(0.40, 0.41, 0.40)
	sm.sky_curve = 0.22
	sm.ground_horizon_color = Color(0.18, 0.20, 0.22)
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.72
	e.reflected_light_source = 2
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.15
	e.fog_enabled = true
	e.fog_density = 0.00165
	e.fog_light_color = Color(0.29, 0.31, 0.32)
	e.fog_light_energy = 0.9
	e.fog_sky_affect = 0.4
	e.fog_height = -38.0
	e.fog_height_density = 0.14
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-26, -28, 0)
	sun.light_color = Color(0.84, 0.86, 0.86)
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 1200
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10, 155, 0)
	fill.light_color = Color(0.45, 0.51, 0.57)
	fill.light_energy = 0.36
	add_child(fill)

func gate() -> void:
	var z := -235.0
	# Два крыла собраны из вертикальных нефов; их внутренние края расступаются у земли.
	for side in [-1.0, 1.0]:
		var s := float(side)
		var wings := [
			[38.0, 42.0, 110.0, 578.0],
			[77.0, 42.0, 124.0, 536.0],
			[119.0, 48.0, 136.0, 466.0],
			[164.0, 48.0, 148.0, 382.0],
		]
		for data in wings:
			var x := s * float(data[0])
			var w := float(data[1])
			var d := float(data[2])
			var h := float(data[3])
			wing(x, w, d, h, z, s)
		# Челюсти нависают НАД проходом, с открытым нижним створом 0–82 м.
		var jaws := [
			[82.0, 64.0, 31.0, 24.0, 56.0],
			[150.0, 70.0, 25.0, 26.0, 64.0],
			[225.0, 76.0, 21.0, 25.0, 56.0],
			[306.0, 78.0, 23.0, 26.0, 48.0],
			[389.0, 70.0, 27.0, 22.0, 44.0],
		]
		for data in jaws:
			var y := float(data[0])
			var h := float(data[1])
			var inner := float(data[2])
			var w := float(data[3])
			var d := float(data[4])
			var x := s * (inner + w * 0.5)
			box(Vector3(x, y + h * 0.5, z + 50), Vector3(w, h, d), "concrete")
			# Облицовка наружной и торцевой плоскости консоли.
			facade(Vector3(x, y + 5, z + 50 + d * 0.5), w, h - 9, 3, int(h / 12.0))
			for row in range(1, int(h / 12.0)):
				var yy := y + float(row) * 12.0
				box(Vector3(s * (inner - 0.5), yy, z + 49), Vector3(2.4, 1.2, d + 4), "dark")
				for k in 4:
					box(Vector3(s * (inner - 1.6), yy + 3.5, z + 30 + float(k) * 11.0), Vector3(0.4, 5.8, 0.45), "rust")
			# Под консолью кессоны, рёбра и крепёж; кабели привязаны к балкам.
			for j in 4:
				var xx := s * (inner + 3.0 + float(j) * 5.0)
				box(Vector3(xx, y - 0.9, z + 52), Vector3(2.0, 1.8, d + 1), "dark")
				if j % 2 == 0:
					detail.hanging_cable(Vector3(xx, y - 1.7, z + 70), Vector3(xx - s * 2.0, y - 35, z + 67), 3.0, 0.14)
			for zz in [z + 31.0, z + 67.0]:
				tube(Vector3(s * (inner + w), y + 2, zz), Vector3(s * (inner + w + 17), y - 20, zz - 15), 1.35, "steel")
				box(Vector3(s * (inner + w), y + 2, zz), Vector3(4.4, 5.2, 0.85), "steel")
				box(Vector3(s * (inner + w + 17), y - 20, zz - 15), Vector3(4.4, 5.2, 0.85), "steel")
			# Концевая ниша каждой челюсти содержит собственные служебные двери и площадку.
			var throat_x := s * (inner - 0.9)
			for k in 3:
				var zz := z + 35.0 + float(k) * 14.0
				box(Vector3(throat_x, y + h * 0.45, zz), Vector3(1.2, h * 0.60, 7.0), "black")
				for dy in range(5, int(h * 0.65), 4):
					box(Vector3(throat_x - s * 0.9, y + float(dy), zz), Vector3(0.45, 0.25, 7.4), "steel")
			box(Vector3(s * (inner - 2.0), y + 1.0, z + 50), Vector3(4.5, 2.0, d), "dark")
			for zz in range(int(z + 27), int(z + 75), 6):
				tube(Vector3(s * (inner - 4.0), y + 2, zz), Vector3(s * (inner - 4.0), y + 3.2, zz), 0.07, "rust")
			tube(Vector3(s * (inner - 4.0), y + 3.2, z + 27), Vector3(s * (inner - 4.0), y + 3.2, z + 75), 0.07, "rust")
	# Высокие фермы соединяют крылья, оставляя длинную вертикальную пропасть.
	for y in [242.0, 330.0, 417.0, 500.0]:
		truss_bridge(Vector3(-43, y, z + 55), Vector3(43, y, z + 55), 24.0)
		for side in [-1.0, 1.0]:
			var sx := float(side)
			# Лобовые анкерные рамы и направленные вниз подкосы воспринимают вес моста.
			for dy in [-1.5, 25.5]:
				box(Vector3(sx * 36.5, y + dy, z + 55), Vector3(3.0, 4.2, 11.0), "concrete")
			tube(Vector3(sx * 34, y + 1.0, z + 51), Vector3(sx * 53, y - 32, z + 46), 2.2, "steel")
			tube(Vector3(sx * 34, y + 1.0, z + 59), Vector3(sx * 53, y - 32, z + 64), 2.2, "steel")
			box(Vector3(sx * 50, y - 20, z + 55), Vector3(8.0, 29.0, 25.0), "dark")
			detail.hanging_cable(Vector3(sx * 28, y + 28, z + 53), Vector3(sx * 14, y + 1, z + 55), 4.0, 0.16)
	# За открытым створом — молчаливый город в тумане.
	for i in 19:
		var x := rng.randf_range(-55, 55)
		var zz := rng.randf_range(-510, -350)
		var h := rng.randf_range(40, 150)
		box(Vector3(x, h * 0.5 - 15, zz), Vector3(rng.randf_range(7, 16), h, rng.randf_range(8, 18)), "dark")
		cylinder(Vector3(x, h + rng.randf_range(0, 25), zz), 0.55, rng.randf_range(20, 65), "steel", Basis.IDENTITY, 8)

func postal_transit_crown() -> void:
	## «Нулевой транзит»: адреса исчезают в шахтах, курьеры идут по внешним галереям.
	## Огромная разомкнутая корона — несущий механизм, а не декоративный небоскрёб.
	var z := -235.0
	for side in [-1.0, 1.0]:
		var s := float(side)
		# Грузовые контрфорсы уходят вниз без общего пола или цокольной подставки.
		for bay in 3:
			var x := s * (108.0 + float(bay) * 57.0)
			var top := 298.0 - float(bay) * 48.0
			box(Vector3(x, (top - 360.0) * 0.5, z - 44), Vector3(23, top + 360.0, 74), "board")
			tube(Vector3(x, top, z + 4), Vector3(s * 66, top + 117, z - 10), 6.2, "dark")
			for y in range(-300, int(top), 48):
				box(Vector3(x, y, z - 4), Vector3(29, 3.0, 9), "steel")
		# Два разновысоких позвоночника удерживают сортировочную корону.
		var peak := 854.0 if s > 0.0 else 790.0
		box(Vector3(s * 70, 651, z - 40), Vector3(36, 322, 108), "dark")
		for rib in 4:
			var xx := s * (53.0 + float(rib) * 11.0)
			box(Vector3(xx, 653, z + 18), Vector3(3.5, 328, 12), "board")
		for level in 6:
			var y := 575.0 + float(level) * 35.0
			box(Vector3(s * 70, y, z + 28), Vector3(46, 5, 27), "concrete")
			detail.catwalk(Vector3(s * 70, y + 3, z + 43), 18.0)
			detail.door(Vector3(s * 70, y + 3, z + 24))
			if level < 5:
				detail.ladder(Vector3(s * 78, y + 3, z + 44), 35.0)
			for lane in 3:
				box(Vector3(s * (58 + lane * 10), y + 16, z + 21), Vector3(5, 19, 2), "black")
				box(Vector3(s * (58 + lane * 10), y + 9, z + 23), Vector3(2.6, 0.5, 0.7), "dim")
		# Телескопические терминалы — силуэт обрывается не на общей горизонтали.
		for stage in 4:
			var height := 27.0 + float(stage) * 8.0
			box(Vector3(s * 70, peak - 65 + stage * 23, z - 40), Vector3(30 - stage * 6, height, 82 - stage * 15), "board")
		# Лифтовые каналы: глухие тёмные щели с направляющими и редкими кабинами.
		for shaft in 3:
			var xx := s * (112.0 + float(shaft) * 31.0)
			var h := 412.0 - float(shaft) * 48.0
			box(Vector3(xx, h * 0.5 - 60, z + 84), Vector3(10, h, 8), "void")
			for dx in [-5.7, 5.7]:
				box(Vector3(xx + dx, h * 0.5 - 60, z + 90), Vector3(0.8, h, 1.4), "steel")
			for y in range(-45, int(h - 60), 18):
				box(Vector3(xx, y, z + 90), Vector3(13, 1.4, 4), "dark")
			var cabin_y := 66.0 + float(shaft) * 74.0
			box(Vector3(xx, cabin_y, z + 91), Vector3(8.4, 12, 7), "rust")
			box(Vector3(xx, cabin_y + 3, z + 95), Vector3(5, 0.7, 0.5), "amber")
	# Между несущими башнями не сплошной блок: огромный просвет с зубьями сортировщика.
	for level in 3:
		var y := 581.0 + float(level) * 64.0
		truss_bridge(Vector3(-77, y, z - 23), Vector3(77, y, z - 23), 18.0)
		for tooth in 7:
			var xx := -54.0 + float(tooth) * 18.0
			var drop := 21.0 + float((tooth + level) % 3) * 9.0
			box(Vector3(xx, y - drop * 0.5, z - 23), Vector3(9.5, drop, 29), "board")
			box(Vector3(xx, y - drop + 3, z - 7), Vector3(5.5, 1.2, 2), "dim")
	# Почтовые магистрали входят с тыла в настоящие опорные башни.
	for side in [-1.0, 1.0]:
		var s := float(side)
		var end := Vector3(s * 330, 356, z - 165)
		box(end - Vector3(0, 260, 0), Vector3(30, 540, 55), "dark")
		for lane in 2:
			var offset := Vector3(0, float(lane) * 21, 0)
			var a := Vector3(s * 128, 356, z - 12) + offset
			var b := end + offset
			tube(a, b, 5.0, "steel")
			for brace in 12:
				var p := a.lerp(b, float(brace) / 11.0)
				box(p, Vector3(3, 15, 15), "rust")
				if brace < 11:
					var q := a.lerp(b, float(brace + 1) / 11.0)
					tube(p + Vector3(0, -6, 5), q + Vector3(0, 6, 5), 0.65, "dark")

func wing(x: float, w: float, d: float, h: float, z: float, side: float) -> void:
	box(Vector3(x, h * 0.5 - 24, z), Vector3(w, h + 48, d), "dark")
	var front := z + d * 0.5
	facade(Vector3(x, -12, front + 0.8), w - 5, h - 8, 4, int(h / 15.0))
	for k in 5:
		var xx := x - w * 0.5 + float(k) * w / 4.0
		box(Vector3(xx, h * 0.5 - 15, front + 3.0), Vector3(2.5, h + 30, 7.0), "board")
	# Внутренние пилоны и глубокие ниши направлены в пропасть.
	var inward := Basis(Vector3.UP, -side * PI * 0.5)
	var inner_face := Vector3(x - side * w * 0.5, 0, z)
	for row in range(3, int(h / 17.0)):
		var y := float(row) * 15.0
		for k in 5:
			var zz := z - d * 0.36 + float(k) * d * 0.18
			box(inner_face + inward * Vector3(zz - z, y, 0.4), Vector3(d * 0.12, 9.5, 1.0), "black", inward)
			box(inner_face + inward * Vector3(zz - z, y - 5.3, 1.0), Vector3(d * 0.14, 0.8, 2.1), "rust", inward)
	# Торцы и боковые плиты тоже являются фасадами: раскреплённые ниши и вертикальные каналы.
	for side_face in [-1.0, 1.0]:
		var b := Basis(Vector3.UP, float(side_face) * PI * 0.5)
		var face := Vector3(x + float(side_face) * (w * 0.5 + 0.5), 0, z)
		for channel in 5:
			var zz := z - d * 0.4 + float(channel) * d * 0.2
			# Выступающий неф формирует рельеф всей боковой массы, а не накладную решётку.
			box(face + b * Vector3(zz - z, h * 0.5 - 20, 3.0), Vector3(d * 0.14, h + 20, 6.0), "board", b)
			for y in range(18, int(h), 30):
				box(face + b * Vector3(zz - z + d * 0.075, y, 7.4), Vector3(d * 0.09, 13.0, 3.8), "black", b)
				box(face + b * Vector3(zz - z + d * 0.075, y - 7.0, 7.3), Vector3(d * 0.11, 1.0, 3.4), "concrete", b)
				for offset in [-2.0, 2.0]:
					box(face + b * Vector3(zz - z + d * 0.075 + offset, y, 8.8), Vector3(0.28, 12.5, 0.40), "rust", b)
				if channel % 2 == 0:
					box(face + b * Vector3(zz - z + d * 0.075, y + 3.8, 9.0), Vector3(d * 0.06, 0.45, 0.6), "dim", b)
	# Корона: узкие ступени и стройные пилоны разной высоты.
	for level in 5:
		var ww := w * (0.84 - float(level) * 0.12)
		var dd := d * (0.82 - float(level) * 0.105)
		var hh := 22.0 + float(level % 2) * 12.0
		var y := h - 24.0 + float(level) * 23.0
		box(Vector3(x + side * float(level) * 1.5, y + hh * 0.5, z - float(level) * 3.0), Vector3(ww, hh, dd), "board" if level % 2 == 0 else "concrete")
		for k in 3:
			var xx := x + (float(k) - 1.0) * ww * 0.35
			box(Vector3(xx, y + hh + 14, z + dd * 0.28), Vector3(1.8, 32.0 + float(k) * 9, 3.0), "dark")
	for k in 5:
		detail.roof_unit(Vector3(x + rng.randf_range(-w * 0.24, w * 0.24), h + 18, z + rng.randf_range(-d * 0.16, d * 0.16)), 1.5)
	# Обслуживаемые площадки на внешнем фасаде, соединённые лестницами.
	var sx := x + side * w * 0.24
	for level in range(1, int(h / 70.0)):
		var y := float(level) * 62.0
		detail.catwalk(Vector3(sx, y, front + 8.0), 11.0)
		detail.door(Vector3(sx, y, front + 3.0))
		if level < int(h / 70.0):
			detail.ladder(Vector3(sx + 4.2, y, front + 8.8), 62.0)
		for off in [-3.8, 3.8]:
			detail.tube(Vector3(sx + off, y, front + 8), Vector3(sx + off, y - 8, front + 2), 0.22, "steel")

func facade(origin: Vector3, width: float, height: float, bays: int, floors: int) -> void:
	var cw := width / float(bays)
	var rh := height / float(maxi(1, floors))
	for col in bays:
		for row in floors:
			var p := origin + Vector3((float(col) + 0.5 - float(bays) * 0.5) * cw, (float(row) + 0.5) * rh, 0)
			var depth := rng.randf_range(2.0, 4.0)
			box(p + Vector3(0, 0, depth * 0.4), Vector3(cw * 0.75, rh * 0.73, depth), "black")
			for side in [-1.0, 1.0]:
				box(p + Vector3(float(side) * cw * 0.42, 0, depth + 0.4), Vector3(0.6, rh * 0.88, 1.6), "rust")
			box(p + Vector3(0, -rh * 0.4, depth + 0.6), Vector3(cw * 0.96, 0.7, 2.4), "concrete")
			for k in 4:
				box(p + Vector3((float(k) - 1.5) * cw * 0.17, 0, depth + 0.5), Vector3(0.22, rh * 0.7, 0.35), "steel")
			for k in 3:
				var xx := p.x + (float(k) - 1.0) * cw * 0.22
				box(Vector3(xx, p.y + rh * 0.23, p.z + depth + 0.6), Vector3(1.0, 1.6, 0.16), "dim" if (col + row + k) % 17 == 0 else "black")

func truss_bridge(a: Vector3, b: Vector3, height: float) -> void:
	# Двухпоясная пространственная ферма с двумя палубами, а не одиночная балка.
	for dz in [-4.0, 4.0]:
		for dy in [0.0, height]:
			tube(a + Vector3(0, dy, dz), b + Vector3(0, dy, dz), 1.35, "steel")
		for i in 9:
			var t := float(i) / 8.0
			var p := a.lerp(b, t) + Vector3(0, 0, dz)
			tube(p, p + Vector3.UP * height, 0.48, "rust")
			if i < 8:
				var q := a.lerp(b, float(i + 1) / 8.0) + Vector3(0, 0, dz)
				tube(p, q + Vector3.UP * height, 0.42, "steel")
	for i in 9:
		var p := a.lerp(b, float(i) / 8.0)
		# Коробчатый железобетонный пояс воспринимает пролёт; фермы работают как связи жёсткости.
		box(p + Vector3(0, -1.3, 0), Vector3(11.5, 2.6, 10.5), "concrete")
		box(p + Vector3(0, height + 0.5, 0), Vector3(11.5, 1.0, 10.0), "dark")
		for dz in [-4.6, 4.6]:
			box(p + Vector3(0, 2.5, dz), Vector3(11.0, 3.0, 0.7), "dark")
			box(p + Vector3(0, height - 2.5, dz), Vector3(11.0, 3.0, 0.7), "dark")
		tube(p + Vector3(0, 0, -4), p + Vector3(0, 0, 4), 0.8, "dark")
		tube(p + Vector3(0, height, -4), p + Vector3(0, height, 4), 0.7, "steel")
		box(p + Vector3(0, -0.65, 0), Vector3(11.5, 1.3, 10.0), "dark")
		if i < 8:
			var q := a.lerp(b, float(i + 1) / 8.0)
			tube(p + Vector3(0, 0, -4), q + Vector3(0, height, -4), 0.36, "steel")

func avenue() -> void:
	box(Vector3(0, -0.6, -90), Vector3(115, 1.2, 500), "wet")
	for x in [-15.0, -5.0, 5.0, 15.0]:
		box(Vector3(x, 0.02, -85), Vector3(0.16, 0.04, 480), "steel")
	for z in range(-300, 140, 48):
		box(Vector3(0, 0.012, z), Vector3(75, 0.020, 0.055), "dark")
	for x in range(-36, 37, 12):
		box(Vector3(x, 0.012, -80), Vector3(0.045, 0.020, 440), "dark")
	for side in [-1.0, 1.0]:
		var s := float(side)
		for i in 11:
			var z := 110.0 - float(i) * 31.0
			var x := s * (42.0 + float(i % 3) * 4.0)
			var h := 24.0 + float((i * 17) % 45)
			box(Vector3(x, h * 0.5, z), Vector3(25, h, 26), "dark")
			facade(Vector3(x, 2, z + 13.3), 22, h - 4, 3, int(h / 8.0))
			for channel in [-8.0, 0.0, 8.0]:
				tube(Vector3(x + channel, 1.0, z + 14.3), Vector3(x + channel, h + 2, z + 14.3), 0.36, "rust")
				for y in range(5, int(h), 10):
					box(Vector3(x + channel, y, z + 14.1), Vector3(1.4, 0.35, 0.8), "steel")
			var h2 := h + rng.randf_range(35, 90)
			box(Vector3(s * 76, h2 * 0.5, z - 8), Vector3(34, h2, 29), "concrete")
			facade(Vector3(s * 76, 3, z + 7.0), 31, h2 - 6, 4, int(h2 / 10.0))
			for k in 4:
				box(Vector3(s * (60.0 + float(k) * 10), h2 * 0.5, z + 7), Vector3(2.0, h2, 4.0), "board")
			for crown in 3:
				var cw := 29.0 - float(crown) * 6.0
				var ch := 11.0 + float(crown % 2) * 8.0
				var cy := h2 + float(crown) * 12.0
				box(Vector3(s * 76, cy + ch * 0.5, z - 8 - float(crown) * 3), Vector3(cw, ch, 26 - float(crown) * 5), "dark")
			cylinder(Vector3(s * 76, h2 + 54, z - 14), 0.48, 38, "steel", Basis.IDENTITY, 8)
			for y in [5.0, 8.0]:
				tube(Vector3(s * 28.0, y, z - 15), Vector3(s * 28.0, y, z + 15), 0.35, "rust")
			detail.roof_unit(Vector3(x, h, z), 1.5)
			if i % 3 == 0:
				truss_bridge(Vector3(s * 29, h * 0.68, z), Vector3(s * 66, h * 0.68, z), 3.0)
	# Одинокий человек, размер 1.8 м.
	box(Vector3(0, 0.87, 63), Vector3(0.5, 1.16, 0.32), "black")
	cylinder(Vector3(0, 1.55, 63), 0.18, 0.32, "black")
	for side in [-1.0, 1.0]:
		box(Vector3(float(side) * 0.14, 0.23, 63), Vector3(0.16, 0.46, 0.18), "black")
		box(Vector3(float(side) * 0.34, 0.93, 63), Vector3(0.14, 0.67, 0.17), "black")
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 9, 75)
	lamp.light_color = Color(0.76, 0.84, 0.9)
	lamp.light_energy = 1.3
	lamp.omni_range = 28
	world.add_child(lamp)
