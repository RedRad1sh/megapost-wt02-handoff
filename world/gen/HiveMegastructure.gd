class_name HiveMegastructure
extends Node3D
## Автономный художественный стенд «Улья-Бездны». Исходный генератор мира не изменяет.

const Mats = preload("res://world/WorldMaterials.gd")
const Batch = preload("res://core/WorldBatch.gd")

var boxes
var rng := RandomNumberGenerator.new()
var meshes: Dictionary = {}
var mats: Dictionary = {}
var world: Node3D
var detail_stats: Dictionary = {}
var detail = preload("res://tools/hive_detail_kit.gd").new()

func service_module(p: Vector3, width: float, height: float) -> void:
	if detail.host != self:
		detail.setup(self, 31277)
	detail.service_module(p, width, height)
	detail_stats = detail.stats.duplicate()

func human(p: Vector3) -> void:
	# Независимый силуэт: плащ, капюшон, ботинки и рюкзак; рост 1.80 м.
	box(p + Vector3(0, 0.91, 0), Vector3(0.50, 1.18, 0.32), "black")
	cylinder(p + Vector3(0, 1.55, 0), 0.18, 0.32, "black", Basis.IDENTITY, 12)
	for side in [-1.0, 1.0]:
		box(p + Vector3(float(side) * 0.14, 0.24, 0), Vector3(0.16, 0.48, 0.19), "black")
		box(p + Vector3(float(side) * 0.34, 0.98, 0), Vector3(0.15, 0.69, 0.18), "black", Basis(Vector3.FORWARD, float(side) * 0.10))
	box(p + Vector3(0, 1.00, 0.24), Vector3(0.39, 0.55, 0.22), "dark")

func build_scene(include_staging: bool = true, defer_meshes: bool = false) -> void:
	rng.seed = 913771
	world = Node3D.new()
	add_child(world)
	boxes = Batch.new()
	boxes.near_range = 1800.0
	mats = {
		"concrete": Mats.mega_concrete_stained(),
		"board": Mats.mega_concrete_board(),
		"dark": Mats.mega_concrete_dark(),
		"void": Mats.mega_fracture_void(),
		"rust": Mats.mega_rust_pipe(),
		"steel": Mats.mega_rust_steel(),
		"black": Mats.window_glass(),
		"amber": Mats.emissive_amber(),
		"dim": Mats.emissive_amber_dim(),
		"wet": Mats.wet_rooftop(),
	}
	if include_staging:
		lighting()
	detail.setup(self, 31277)
	if include_staging:
		city_sea()
	hive()
	if include_staging:
		roof()
	detail_stats = detail.stats.duplicate()
	if defer_meshes:
		return
	print("DETAIL STATS ", detail_stats)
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


func box(p: Vector3, s: Vector3, key: String = "concrete", b: Basis = Basis.IDENTITY) -> void:
	boxes.box(p, s, mats[key], false, b)

func primitive(mesh: Mesh, p: Vector3, key: String, b: Basis = Basis.IDENTITY) -> void:
	var mat: Material = mats[key]
	if not meshes.has(mat):
		meshes[mat] = []
	meshes[mat].append([mesh, Transform3D(b, p)])

func cylinder(p: Vector3, radius: float, height: float, key: String, b: Basis = Basis.IDENTITY, segments: int = 16) -> void:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = segments
	primitive(m, p, key, b)

func tube(a: Vector3, z: Vector3, radius: float, key: String = "rust") -> void:
	var d := z - a
	var b := Basis(Quaternion(Vector3.UP, d.normalized()))
	cylinder((a + z) * 0.5, radius, d.length(), key, b, 12)

func pipe(points: Array, radius: float, key: String = "rust") -> void:
	for i in range(points.size() - 1):
		tube(points[i], points[i + 1], radius, key)
		cylinder(points[i], radius * 1.22, radius * 0.55, "steel", Basis.IDENTITY, 12)

func ring(p: Vector3, radius: float, thickness: float, key: String) -> void:
	var m := TorusMesh.new()
	m.inner_radius = radius - thickness
	m.outer_radius = radius + thickness
	m.rings = 32
	m.ring_segments = 8
	primitive(m, p, key, Basis(Vector3.RIGHT, PI * 0.5))

func lighting() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.055, 0.07, 0.09)
	sm.sky_horizon_color = Color(0.38, 0.40, 0.41)
	sm.sky_curve = 0.22
	sm.ground_bottom_color = Color(0.035, 0.04, 0.045)
	sm.ground_horizon_color = Color(0.19, 0.21, 0.22)
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.55
	e.reflected_light_source = 2
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.15
	e.fog_enabled = true
	e.fog_light_color = Color(0.28, 0.30, 0.31)
	e.fog_light_energy = 0.85
	e.fog_density = 0.00185
	e.fog_sky_affect = 0.45
	e.fog_height = 5.0
	e.fog_height_density = 0.24
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-24, -32, 0)
	sun.light_color = Color(0.82, 0.85, 0.88)
	sun.light_energy = 1.7
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 1200.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-8, 148, 0)
	fill.light_color = Color(0.40, 0.48, 0.57)
	fill.light_energy = 0.32
	add_child(fill)

func city_sea() -> void:
	# Крыши 50–180 м: город является масштабным основанием, а не набором мелких кубиков.
	# Никакой общей плоскости-подставки: нижний город непрерывно закрывает глубину и края.
	# Дальний пояс продолжает город в сторону обзорной камеры; основной Улей остаётся единственной доминантой.
	for ring in 3:
		var radius := 1500.0 + float(ring) * 650.0
		for i in 64:
			var ang := TAU * float(i) / 64.0
			var xx := cos(ang) * (radius + rng.randf_range(-90, 90))
			var zz := sin(ang) * (radius + rng.randf_range(-90, 90)) - 300
			var hh := rng.randf_range(70, 240) + float(2 - ring) * 80
			var ww := rng.randf_range(30, 80)
			var dd := rng.randf_range(30, 80)
			box(Vector3(xx, -70 + hh * 0.5, zz), Vector3(ww, hh, dd), "dark" if i % 3 != 0 else "concrete")
			for tier in 3:
				var shrink := 1.0 - float(tier) * 0.18
				box(Vector3(xx, -70 + hh + float(tier) * 22 + 10, zz), Vector3(ww * shrink, 20, dd * shrink), "board" if tier % 2 == 0 else "dark")
			for band in range(20, int(hh), 34):
				box(Vector3(xx, -70 + float(band), zz), Vector3(ww + 1.2, 1.5, dd + 1.2), "rust")
	# Нижний город заполняет всю округу: никакого видимого периметра у дальней доминанты.
	for gz in range(-1800, 1801, 85):
		for gx in range(-1800, 1801, 85):
			var xx := float(gx) + rng.randf_range(-20, 20)
			var zz := float(gz) + rng.randf_range(-20, 20) - 300.0
			# Центральная площадь уже занята более детальными кварталами.
			if absf(xx) < 480.0 and zz > -1050.0 and zz < 140.0:
				continue
			var hh := rng.randf_range(45, 190)
			var ww := rng.randf_range(44, 79)
			var dd := rng.randf_range(44, 79)
			box(Vector3(xx, -70 + hh * 0.5, zz), Vector3(ww, hh, dd), "dark" if (gx + gz) % 3 != 0 else "concrete")
			for tier in 2:
				box(Vector3(xx, -70 + hh + 10 + float(tier) * 19, zz), Vector3(ww * (0.78 - tier * 0.15), 18, dd * (0.78 - tier * 0.15)), "board")
	for row in 52:
		var z := 75.0 - float(row) * 37.0
		for col in range(-24, 25):
			var x := float(col) * 34.0 + rng.randf_range(-5.0, 5.0)
			var zz := z + rng.randf_range(-6.0, 6.0)
			# Кварталы, транспортные разрывы и меняющаяся высотная грамматика вместо доски с одинаковыми шипами.
			if (col + row * 2) % 7 == 0 or (absi(col) % 6 == 0 and row % 4 != 0):
				continue
			if absf(x) < 235.0 and zz < -190.0 and zz > -430.0:
				continue
			var cluster := Vector2i(floori(float(col) / 3.0), floori(float(row) / 4.0))
			var cluster_lift := float((cluster.x * 17 + cluster.y * 13) % 65)
			var w := rng.randf_range(19.0, 29.0)
			var d := rng.randf_range(20.0, 30.0)
			var h := rng.randf_range(36.0, 118.0) + float(row) * 2.0 + cluster_lift
			if rng.randf() < 0.15:
				h += 70.0
			h *= rng.randf_range(0.75, 1.35)
			var base := -55.0
			box(Vector3(x, base + h * 0.5, zz), Vector3(w, h, d), "dark" if rng.randf() < 0.45 else "concrete")
			var tiers := rng.randi_range(4, 7)
			var tw := w
			var td := d
			var yy := base + h
			for t in tiers:
				var th := rng.randf_range(9.0, 21.0)
				tw *= rng.randf_range(0.72, 0.90)
				td *= rng.randf_range(0.72, 0.90)
				box(Vector3(x, yy + th * 0.5, zz), Vector3(tw, th, td), "board" if t % 2 == 0 else "dark")
				yy += th
			for fx in range(-1, 2):
				box(Vector3(x + float(fx) * w * 0.30, base + h * 0.50, zz + d * 0.5 + 0.22), Vector3(0.65, h * 0.94, 0.55), "board")
			for fy in range(3, int(h), 9):
				box(Vector3(x, base + float(fy), zz + d * 0.5 + 0.35), Vector3(w * 0.82, 0.42, 0.65), "rust")
				if rng.randf() < 0.26:
					box(Vector3(x + rng.randf_range(-w * 0.3, w * 0.3), base + float(fy) + 2.5, zz + d * 0.5 + 0.38), Vector3(2.2, 0.55, 0.3), "dim")
			if rng.randf() < 0.48:
				cylinder(Vector3(x, yy + 12.0, zz), 0.45, 24.0, "steel", Basis.IDENTITY, 8)
			for unit in rng.randi_range(2, 4):
				detail.roof_unit(Vector3(x + rng.randf_range(-tw * 0.24, tw * 0.24), yy, zz + rng.randf_range(-td * 0.24, td * 0.24)), rng.randf_range(1.2, 2.2))
	# Городские виадуки с опорами, фермами и палубами.
	for z in [-15.0, -112.0, -475.0]:
		for side in [-1.0, 1.0]:
			var cx := float(side) * 180.0
			box(Vector3(cx, 63.0, z), Vector3(260, 3.2, 10), "dark")
			for j in range(-4, 5):
				var x := cx + float(j) * 29.0
				box(Vector3(x, 3.0, z), Vector3(4.8, 122, 7), "concrete")
				if j < 4:
					tube(Vector3(x, 51, z + 5), Vector3(x + 29, 63, z + 5), 0.65, "steel")
					tube(Vector3(x, 63, z + 5), Vector3(x + 29, 51, z + 5), 0.65, "steel")
			box(Vector3(cx, 65.0, z + 5.5), Vector3(260, 0.5, 0.45), "rust")

func hive() -> void:
	var z := -320.0
	# Масса не симметрична: широкий левый собор и более высокий правый шпиль.
	var towers := [
		[-170.0, 104.0, 152.0, 520.0, 132.0],
		[-92.0, 70.0, 154.0, 588.0, 150.0],
		[-39.0, 38.0, 128.0, 472.0, 126.0],
		[48.0, 52.0, 140.0, 538.0, 146.0],
		[112.0, 70.0, 160.0, 626.0, 158.0],
		[181.0, 66.0, 142.0, 488.0, 132.0],
	]
	for data in towers:
		tower_mass(float(data[0]), float(data[1]), float(data[2]), float(data[3]), float(data[4]), z)
	# Расщелина — глубокий, тёмный вертикальный каньон, а не яркая наклейка на фасаде.
	box(Vector3(3, 274, z - 58), Vector3(47, 548, 24), "void")
	for y in range(18, 510, 18):
		var yy := float(y)
		var glow_w := 12.0 + 6.0 * sin(yy * 0.061)
		box(Vector3(3 + sin(yy * 0.035) * 3, yy, z - 43), Vector3(glow_w, 15.0, 1.4), "dim" if y % 54 != 0 else "amber")
		for side in [-1.0, 1.0]:
			var x := 3.0 + float(side) * 25.0
			box(Vector3(x, yy, z + 16), Vector3(4.0, 2.2, 78), "dark")
			box(Vector3(x - float(side) * 3.0, yy + 5.5, z + 48), Vector3(1.0, 8.0, 2.0), "rust")
	for y in [92.0, 238.0, 397.0]:
		var glow := OmniLight3D.new()
		glow.position = Vector3(3, y, z + 52)
		glow.light_color = Color(1.0, 0.31, 0.065)
		glow.light_energy = 4.0
		glow.omni_range = 105.0
		world.add_child(glow)
	# Круглые жерла-барабаны: глубина, кольца, радиальные колосники.
	for p in [Vector3(-80, 312, z + 83), Vector3(90, 420, z + 88), Vector3(-163, 148, z + 74), Vector3(169, 265, z + 76)]:
		furnace(p, 14.0 if p.y < 400 else 18.0)
	# Пучки вертикальных артерий, смещённые по глубине.
	for x in [-207.0, -144.0, -116.0, -58.0, 63.0, 139.0, 202.0]:
		for j in 3:
			var xx: float = x + float(j) * 3.0
			var top := 470.0 + rng.randf_range(-50.0, 80.0)
			var front := z + 84.0 + float(j) * 2.2
			pipe([Vector3(xx, 12, front), Vector3(xx, top - 40, front), Vector3(xx + 8, top - 25, front), Vector3(xx + 8, top, front - 18)], 0.9 + float(j) * 0.18)
			for y in range(28, int(top), 28):
				box(Vector3(xx, y, front), Vector3(3.3, 1.1, 3.3), "steel")
				cylinder(Vector3(xx, y + 1.2, front), 1.30 + float(j) * 0.20, 0.40, "rust", Basis.IDENTITY, 16)
				box(Vector3(xx, y, front - 1.8), Vector3(4.6, 2.5, 0.45), "steel")
				for dx in [-1.8, 1.8]:
					cylinder(Vector3(xx + dx, y, front - 1.5), 0.19, 0.32, "rust", Basis(Vector3.RIGHT, PI * 0.5), 8)
	# Рамы и анкерные фланцы круглых жерл: силовая связь с фасадом видна сбоку.
	for p in [Vector3(-80, 312, z + 83), Vector3(90, 420, z + 88), Vector3(-163, 148, z + 74), Vector3(169, 265, z + 76)]:
		var r := 14.0 if p.y < 400 else 18.0
		for angle in [0.0, PI * 0.5, PI, PI * 1.5]:
			var v := Vector3(cos(angle), sin(angle), 0)
			var anchor: Vector3 = p + v * (r + 6.0) - Vector3(0, 0, 8.0)
			tube(anchor, p + v * (r + 1.0) + Vector3(0, 0, 3.0), 1.1, "steel")
			box(anchor, Vector3(4.0, 4.0, 0.8), "rust")
	# Правый висячий бастион и диагональный виадук.
	box(Vector3(224, 345, z + 36), Vector3(72, 92, 102), "dark")
	facade(Vector3(224, 299, z + 88), 68, 86, 5, 6)
	for x in [198.0, 224.0, 250.0]:
		tube(Vector3(x, 296, z + 74), Vector3(x - 44, 236, z + 26), 3.2, "steel")
	var a := Vector3(172, 400, z + 94)
	var b := Vector3(405, 525, z + 25)
	tube(a, b, 5.5, "dark")
	tube(a + Vector3(0, 9, 8), b + Vector3(0, 9, 8), 2.0, "rust")
	tube(a + Vector3(0, -9, 8), b + Vector3(0, -9, 8), 2.0, "rust")
	for i in 15:
		var t := float(i) / 14.0
		var p := a.lerp(b, t)
		tube(p + Vector3(0, -12, 0), p + Vector3(0, 12, 0), 1.0, "steel")
		if i < 14:
			var q := a.lerp(b, float(i + 1) / 14.0)
			tube(p + Vector3(0, -10, 0), q + Vector3(0, 10, 0), 0.9, "steel")
		if i % 3 == 0:
			pipe([p, p + Vector3(12, -25, 0), p + Vector3(18, -78, 4)], 0.42, "steel")
		if i % 2 == 0:
			detail.hanging_cable(p + Vector3(0, 10, 0), p + Vector3(32, -8, -18), 28.0, 0.22)
			detail.catwalk(p + Vector3(0, 0, 7), 12.0)
	for i in 8:
		var xx := -185.0 + float(i) * 52.0
		detail.hanging_cable(Vector3(xx, 540, z + 65), Vector3(xx + 65, 455, z + 72), 48.0, 0.30)
	# Крупный передний рабочий ярус: малые кабины и машинные отсеки читаются вблизи.
	for x in [-151.0, -106.0, 81.0, 142.0]:
		detail.service_module(Vector3(x, 174, z + 101), 16.0, 28.0)
		detail.roof_unit(Vector3(x + 8, 186, z + 102), 1.6)

func tower_mass(x: float, w: float, d: float, h: float, _depth: float, z: float) -> void:
	var base := -32.0
	box(Vector3(x, base + h * 0.5, z), Vector3(w, h, d), "dark")
	# Несущие пилоны дробят большую массу на вертикальные нефы.
	var bays := maxi(3, int(w / 22.0))
	for i in range(bays + 1):
		var xx := x - w * 0.5 + float(i) * w / float(bays)
		box(Vector3(xx, base + h * 0.51, z + d * 0.5 + 3.2), Vector3(3.5, h * 1.02, 8.0), "board")
		box(Vector3(xx, base + h + 10, z + d * 0.5), Vector3(5.5, 20, 12), "concrete")
	var front := z + d * 0.5 + 0.6
	facade(Vector3(x, base + 6, front), w - 8, h - 14, bays, int(h / 17.0))
	# Бока — такие же inhabited facade, только повёрнутые; плоских «задников» нет.
	for side in [-1.0, 1.0]:
		var flank := Basis(Vector3.UP, float(side) * PI * 0.5)
		var c := Vector3(x + float(side) * (w * 0.5 + 0.6), 0, z)
		var bays_side := maxi(3, int(d / 24.0))
		var floors := int(h / 17.0)
		var cw := (d - 8.0) / float(bays_side)
		var rh := (h - 14.0) / float(floors)
		for col in bays_side:
			for row in floors:
				var lx := -(d - 8.0) * 0.5 + (float(col) + 0.5) * cw
				var ly := base + 6.0 + (float(row) + 0.5) * rh
				box(c + flank * Vector3(lx, ly, 1.4), Vector3(cw * 0.73, rh * 0.66, 2.8), "black", flank)
				box(c + flank * Vector3(lx, ly - rh * 0.40, 3.0), Vector3(cw * 0.95, 1.3, 4.0), "concrete", flank)
				for bar in range(-2, 3):
					box(c + flank * Vector3(lx + float(bar) * cw * 0.13, ly, 3.0), Vector3(0.38, rh * 0.70, 0.5), "rust", flank)
		for col in range(bays_side + 1):
			var lx := -d * 0.5 + float(col) * d / float(bays_side)
			box(c + flank * Vector3(lx, base + h * 0.5, 3.0), Vector3(3.0, h, 7.0), "board", flank)
	# Одна непрерывная шахта на секцию: площадки на обоих концах лестницы, входы на каждом уровне.
	for bay in range(0, bays, 2):
		var sx := x - w * 0.5 + (float(bay) + 0.5) * w / float(bays)
		var landing_z := front + 11.5
		var levels := int(h / 64.0)
		for level in range(1, levels + 1):
			var floor_y := base + float(level) * 58.0
			detail.catwalk(Vector3(sx, floor_y, landing_z), 13.0)
			detail.door(Vector3(sx, floor_y, front + 6.0))
			if level < levels:
				detail.ladder(Vector3(sx + 5.2, floor_y, landing_z + 0.7), 58.0)
			for side in [-1.0, 1.0]:
				var support_x := sx + float(side) * 4.8
				detail.tube(Vector3(support_x, floor_y - 0.2, landing_z), Vector3(support_x, floor_y - 8.0, front + 3.0), 0.30, "steel")
		# Вертикальные направляющие шахты и кронштейны к несущему фасаду.
		for side in [-1.0, 1.0]:
			var guide_x := sx + float(side) * 6.1
			box(Vector3(guide_x, base + h * 0.48, landing_z - 0.8), Vector3(0.35, h * 0.90, 0.35), "steel")
	# Мощные горизонтальные пояса проходят не через каждую «квартиру», а через 60–90 м.
	for y in range(65, int(h), 72):
		box(Vector3(x, base + float(y), front + 3.0), Vector3(w + 6, 3.0, 8.0), "concrete")
		box(Vector3(x, base + float(y) - 3.0, front + 1.5), Vector3(w + 2, 1.1, 3.0), "rust")
	# Ступенчатая корона с отдельными иглами, а не плоская крыша.
	for level in 4:
		var ww := w * (0.78 - float(level) * 0.13)
		var dd := d * (0.76 - float(level) * 0.11)
		var hh := 24.0 + float(level) * 5.0
		var yy := base + h + float(level) * 26.0
		box(Vector3(x + float(level) * 1.7, yy + hh * 0.5, z - float(level) * 4.0), Vector3(ww, hh, dd), "concrete" if level % 2 == 0 else "board")
		for j in maxi(2, int(ww / 16.0)):
			var xx: float = x - ww * 0.40 + float(j) * ww * 0.8 / float(maxi(1, int(ww / 16.0) - 1))
			box(Vector3(xx, yy + hh + 8.0, z + dd * 0.30), Vector3(2.4, 22.0, 4.0), "dark")
	for j in 4:
		var xx := x + rng.randf_range(-w * 0.35, w * 0.35)
		cylinder(Vector3(xx, base + h + 108 + rng.randf_range(0, 24), z), 0.75, 70.0, "steel", Basis.IDENTITY, 8)
	for j in 8:
		var xx := x + rng.randf_range(-w * 0.26, w * 0.26)
		detail.roof_unit(Vector3(xx, base + h + 44, z + rng.randf_range(-d * 0.18, d * 0.18)), rng.randf_range(1.4, 2.8))
		detail.ladder(Vector3(xx + 3.0, base + h + 1, z + d * 0.28), 28.0)

func facade(origin: Vector3, width: float, height: float, bays: int, floors: int) -> void:
	var cw := width / float(bays)
	var rh := height / float(floors)
	for col in bays:
		for row in floors:
			var x := origin.x - width * 0.5 + (float(col) + 0.5) * cw
			var y := origin.y + (float(row) + 0.5) * rh
			var p := Vector3(x, y, origin.z)
			var depth := rng.randf_range(2.0, 6.0)
			box(p + Vector3(0, 0, depth * 0.35), Vector3(cw * 0.78, rh * 0.73, depth), "black")
			# Каждая ниша имеет раму, глубокий подоконник и металлические колосники.
			for side in [-1.0, 1.0]:
				box(p + Vector3(float(side) * cw * 0.43, 0, depth + 0.5), Vector3(0.9, rh * 0.90, 2.0), "rust")
			box(p + Vector3(0, -rh * 0.41, depth + 1.0), Vector3(cw * 0.95, 1.3, 3.2), "concrete")
			box(p + Vector3(0, rh * 0.40, depth + 0.6), Vector3(cw * 0.91, 0.9, 2.2), "dark")
			for bar in range(-2, 3):
				box(p + Vector3(float(bar) * cw * 0.125, 0, depth + 0.8), Vector3(0.32, rh * 0.70, 0.45), "steel")
			for sub in range(-1, 2):
				var wx := p.x + float(sub) * cw * 0.23
				box(Vector3(wx, p.y + rh * 0.22, p.z + depth + 1.1), Vector3(1.2, 1.8, 0.18), "black")
			if (row + col * 3) % 7 == 0:
				box(p + Vector3(0, -rh * 0.15, depth + 0.9), Vector3(cw * 0.60, 0.45, 0.35), "dim")
			if row % 4 == 0 and col % 2 == 0:
				box(p + Vector3(0, -rh * 0.33, depth + 4.0), Vector3(cw * 0.90, 0.8, 6.0), "dark")

func furnace(p: Vector3, r: float) -> void:
	cylinder(p, r * 1.13, 8.0, "dark", Basis(Vector3.RIGHT, PI * 0.5), 32)
	cylinder(p + Vector3(0, 0, 4.2), r * 0.88, 0.8, "dim", Basis(Vector3.RIGHT, PI * 0.5), 32)
	for off in [0.0, 2.0, 4.5]:
		ring(p + Vector3(0, 0, 5.0 + off), r + off * 0.25, 1.3, "rust")
	for i in 16:
		var ang := TAU * float(i) / 16.0
		var v := Vector3(cos(ang), sin(ang), 0)
		tube(p + Vector3(0, 0, 9.5) + v * r * 0.20, p + Vector3(0, 0, 9.5) + v * r * 0.92, 0.55, "steel")
	cylinder(p + Vector3(0, 0, 10), r * 0.20, 2.0, "void", Basis(Vector3.RIGHT, PI * 0.5), 16)

func roof() -> void:
	var y := 28.0
	box(Vector3(0, y - 1.5, 130), Vector3(90, 3, 72), "wet")
	for x in range(-42, 43, 6):
		box(Vector3(x, y + 0.03, 99), Vector3(0.15, 0.08, 66), "dark")
	for z in range(102, 160, 8):
		box(Vector3(0, y + 0.035, z), Vector3(86, 0.06, 0.14), "dark")
	# Двухрядные круглые перила на реальных стойках.
	for x in range(-42, 43, 3):
		tube(Vector3(x, y, 96), Vector3(x, y + 1.25, 96), 0.045, "steel")
	for h in [0.58, 1.20]:
		tube(Vector3(-43, y + h, 96), Vector3(43, y + h, 96), 0.055, "rust")
	box(Vector3(-22, y + 19, 126), Vector3(13, 38, 34), "board")
	for x in [-16.5, -15.2, -13.9]:
		pipe([Vector3(x, y, 110), Vector3(x, y + 35, 110), Vector3(x + 3, y + 39, 112)], 0.30, "rust")
	for x in [-15.8, -14.2]:
		pipe([Vector3(x, y + 36, 112), Vector3(x + 1, y + 24, 108), Vector3(x + 2, y + 8, 110)], 0.055, "steel")
	human(Vector3(-4.5, y, 99.5))
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-8, y + 7, 112)
	lamp.light_color = Color(0.78, 0.84, 0.90)
	lamp.light_energy = 1.4
	lamp.omni_range = 28
	world.add_child(lamp)
