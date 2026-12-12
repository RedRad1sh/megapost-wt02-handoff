class_name FacadeDetailKit
extends RefCounted
## Оконный рельеф поверх сплошной стены. center лежит на лицевой плоскости стены.
## Локальные X/Y идут вдоль стены, положительный Z смотрит наружу.

const Mats = preload("res://world/WorldMaterials.gd")


static func window(batch, center: Vector3, normal: Vector3, width: float, height: float, variant: int) -> Dictionary:
	var n := Vector3(normal.x, 0.0, normal.z).normalized()
	if n == Vector3.ZERO:
		n = Vector3.BACK
	var rotation := Basis(Vector3.UP.cross(n), Vector3.UP, n)
	var w := maxf(0.65, width)
	var h := maxf(0.85, height)
	var shutter := variant == 2
	var dark: Material = Mats.mega_fracture_void()
	var glass: Material = Mats.window_glass_warm() if variant == 0 else Mats.window_glass()

	# Задник чуть выдаётся над стеной даже у боковых окон и окон колодца.
	part(batch, center, rotation, Vector3(0, 0, 0.039), Vector3(w + 0.22, h + 0.22, 0.054), dark)
	if not batch.batch_detail:
		var panel: Material = Mats.dark_steel() if shutter else glass
		if variant == 0:
			panel = Mats.emissive_amber_dim()
		part(batch, center, rotation, Vector3(0, 0, 0.095), Vector3(w - 0.12, h - 0.12, 0.046), panel)
		return {"depth": 0.118, "has_frame": true, "has_glazing": not shutter, "kind": variant}

	var stone: Material = Mats.concrete()
	var metal: Material = Mats.steel()
	var frame: Material = Mats.dark_steel()
	for side: float in [-1.0, 1.0]:
		part(batch, center, rotation, Vector3(side * (w * 0.5 + 0.08), 0, 0.13), Vector3(0.16, h, 0.26), stone)
	part(batch, center, rotation, Vector3(0, h * 0.5 + 0.075, 0.14), Vector3(w + 0.29, 0.15, 0.28), stone)
	part(batch, center, rotation, Vector3(0, -h * 0.5 - 0.075, 0.186), Vector3(w + 0.35, 0.15, 0.372), metal)

	if shutter:
		var slats := clampi(floori(h / 0.19), 4, 12) if batch.micro_detail else 3
		for i in slats:
			var y := lerpf(-h * 0.40, h * 0.40, float(i) / float(slats - 1))
			part(batch, center, rotation, Vector3(0, y, 0.145), Vector3(w - 0.12, 0.067, 0.102), metal, Basis(Vector3.RIGHT, deg_to_rad(-22)))
	else:
		var panes := 3 if batch.micro_detail and variant == 1 else 2
		if batch.micro_detail:
			for side: float in [-1.0, 1.0]:
				part(batch, center, rotation, Vector3(side * (w * 0.5 - 0.045), 0, 0.143), Vector3(0.072, h - 0.06, 0.075), frame)
				part(batch, center, rotation, Vector3(0, side * (h * 0.5 - 0.045), 0.143), Vector3(w - 0.06, 0.072, 0.075), frame)
			var pane_w := (w - 0.14) / float(panes)
			for i in panes:
				var px := -w * 0.5 + 0.07 + pane_w * (float(i) + 0.5)
				part(batch, center, rotation, Vector3(px, 0, 0.098), Vector3(pane_w - 0.055, h - 0.14, 0.044), glass)
		else:
			part(batch, center, rotation, Vector3(0, 0, 0.098), Vector3(w - 0.12, h - 0.12, 0.044), glass)
		for i in range(1, panes):
			var x := (w - 0.13) * (float(i) / float(panes) - 0.5)
			part(batch, center, rotation, Vector3(x, 0, 0.143), Vector3(0.072, h - 0.06, 0.075), frame)
		if variant == 0:
			part(batch, center, rotation, Vector3(-w * 0.22, h * 0.29, 0.151), Vector3(w * 0.35, 0.075, 0.04), Mats.window_lamp())
		elif variant == 3:
			part(batch, center, rotation, Vector3(-w * 0.22, -h * 0.18, 0.153), Vector3(w * 0.36, h * 0.34, 0.062), metal)
		part(batch, center, rotation, Vector3(0, h * 0.25, 0.153), Vector3(w - 0.11, 0.052, 0.084), frame)
	return {"depth": 0.372, "has_frame": true, "has_glazing": not shutter, "kind": variant}


static func part(batch, origin: Vector3, rotation: Basis, local: Vector3, size: Vector3, material: Material, extra: Basis = Basis.IDENTITY) -> void:
	batch.box(origin + rotation * local, size, material, false, rotation * extra)
