extends RefCounted
## Инженерные модули мегаструктуры: человеческие размеры внутри циклопических ярусов.

var host
var mats: Dictionary = {}
var rng := RandomNumberGenerator.new()
var stats: Dictionary = {}
var distant_lod := false

func setup(scene_host, seed_value: int) -> void:
	host = scene_host
	mats = host.mats
	rng.seed = seed_value
	stats = {"service_modules": 0, "doors": 0, "ladder_rungs": 0, "catwalk_posts": 0, "cables": 0, "roof_units": 0}

func count(key: String, amount: int = 1) -> void:
	stats[key] = int(stats.get(key, 0)) + amount

func box(p: Vector3, s: Vector3, key: String = "concrete", b: Basis = Basis.IDENTITY) -> void:
	host.box(p, s, key, b)

func cylinder(p: Vector3, radius: float, height: float, key: String, b: Basis = Basis.IDENTITY, segments: int = 12) -> void:
	host.cylinder(p, radius, height, key, b, segments)

func tube(a: Vector3, z: Vector3, radius: float, key: String = "rust") -> void:
	var d := z - a
	if d.length_squared() < 0.000001:
		return
	var b := Basis(Quaternion(Vector3.UP, d.normalized()))
	cylinder((a + z) * 0.5, radius, d.length(), key, b)

func door(p: Vector3) -> void:
	# Дверь 2.4×3.2 м в стальном проёме, свет только над перемычкой.
	box(p + Vector3(0, 1.6, 0), Vector3(2.4, 3.2, 0.25), "black")
	for side in [-1.0, 1.0]:
		box(p + Vector3(float(side) * 1.32, 1.65, 0.22), Vector3(0.24, 3.5, 0.45), "steel")
	box(p + Vector3(0, 3.35, 0.22), Vector3(2.9, 0.28, 0.45), "concrete")
	box(p + Vector3(0, 3.72, 0.35), Vector3(1.3, 0.18, 0.28), "dim")
	box(p + Vector3(0.82, 1.5, 0.26), Vector3(0.10, 0.38, 0.12), "steel")
	count("doors")

func ladder(p: Vector3, height: float) -> void:
	# Поручни и ступени с постоянным шагом 0.30 м.
	for side in [-1.0, 1.0]:
		box(p + Vector3(float(side) * 0.42, height * 0.5, 0), Vector3(0.09, height, 0.10), "steel")
	var rungs := floori(height / 0.30) + 1
	var rung_step := 8 if distant_lod else 1
	for i in range(0, rungs, rung_step):
		box(p + Vector3(0, float(i) * 0.30, 0.06), Vector3(0.90, 0.055, 0.12), "rust")
	for y in range(2, int(height), 16 if distant_lod else 4):
		# Защитные дуги клетки лестницы.
		for side in [-1.0, 1.0]:
			tube(p + Vector3(float(side) * 0.44, y, 0), p + Vector3(float(side) * 0.66, y, 0.8), 0.045, "steel")
		tube(p + Vector3(-0.66, y, 0.8), p + Vector3(0.66, y, 0.8), 0.045, "steel")
	count("ladder_rungs", ceili(float(rungs) / rung_step))

func catwalk(p: Vector3, width: float) -> void:
	# Палуба, стойки каждые 2.4 м и два поручня 1.1 м.
	box(p + Vector3(0, -0.12, 0), Vector3(width, 0.24, 2.2), "dark")
	var posts := floori(width / 2.4) + 1
	for i in posts:
		var x := -width * 0.5 + float(i) * width / float(maxi(1, posts - 1))
		box(p + Vector3(x, 0.55, 1.0), Vector3(0.07, 1.1, 0.07), "steel")
	for h in [0.55, 1.1]:
		box(p + Vector3(0, h, 1.0), Vector3(width, 0.065, 0.065), "rust")
		box(p + Vector3(0, h, -1.0), Vector3(width, 0.065, 0.065), "rust")
	for i in posts:
		var x := -width * 0.5 + float(i) * width / float(maxi(1, posts - 1))
		box(p + Vector3(x, 0.55, -1.0), Vector3(0.07, 1.1, 0.07), "steel")
	for x in [-width * 0.36, width * 0.36]:
		tube(p + Vector3(x, -0.2, 0.9), p + Vector3(x, -3.8, -4.5), 0.20, "steel")
		box(p + Vector3(x, -3.9, -4.5), Vector3(1.2, 1.1, 0.35), "steel")
		for dx in [-0.4, 0.4]:
			for dy in [-0.35, 0.35]:
				cylinder(p + Vector3(x + dx, -3.9 + dy, -4.29), 0.075, 0.12, "rust", Basis(Vector3.RIGHT, PI * 0.5), 8)
	count("catwalk_posts", posts * 2)

func service_module(p: Vector3, width: float, height: float) -> void:
	var bottom := p.y - height * 0.5
	# Сплошная несущая рама связывает все элементы со стеной; никаких свободных площадок.
	box(Vector3(p.x, bottom - 0.4, p.z + 0.7), Vector3(width + 2.0, 0.8, 7.0), "concrete")
	for side in [-1.0, 1.0]:
		var x := p.x + float(side) * width * 0.40
		box(Vector3(x, bottom + height * 0.5, p.z - 0.25), Vector3(0.5, height, 0.65), "concrete")
		tube(Vector3(x, bottom - 0.8, p.z + 3.6), Vector3(x, bottom - 5.0, p.z - 1.8), 0.25, "steel")
		door(Vector3(p.x + float(side) * width * 0.24, bottom, p.z + 0.15))
	catwalk(Vector3(p.x, bottom, p.z + 3.1), width)
	var landing_y := bottom + height
	catwalk(Vector3(p.x, landing_y, p.z + 3.1), width)
	ladder(Vector3(p.x + width * 0.43, bottom, p.z + 3.8), height)
	box(Vector3(p.x - width * 0.24, bottom + 7.65, p.z + 0.10), Vector3(width * 0.42, 4.4, 0.3), "black")
	for i in 4:
		var y := bottom + 6.0 + float(i) * 1.1
		box(Vector3(p.x - width * 0.24, y, p.z + 0.45), Vector3(width * 0.38, 0.16, 0.7), "steel")
	count("service_modules")

func hanging_cable(a: Vector3, b: Vector3, sag: float, radius: float) -> void:
	var previous := a
	for i in range(1, 17):
		var t := float(i) / 16.0
		var p := a.lerp(b, t) + Vector3.DOWN * (4.0 * t * (1.0 - t) * sag)
		tube(previous, p, radius, "steel")
		previous = p
	count("cables")

func roof_unit(p: Vector3, scale_value: float = 1.0) -> void:
	# Вентиляция и машинный блок с ламелями и трубой.
	box(p + Vector3(0, 1.2, 0) * scale_value, Vector3(4.2, 2.4, 3.2) * scale_value, "dark")
	for i in 7:
		box(p + Vector3(-1.5 + float(i) * 0.5, 1.2, 1.64) * scale_value, Vector3(0.16, 1.7, 0.12) * scale_value, "steel")
	cylinder(p + Vector3(1.2, 3.2, -0.5) * scale_value, 0.42 * scale_value, 2.8 * scale_value, "rust")
	count("roof_units")
