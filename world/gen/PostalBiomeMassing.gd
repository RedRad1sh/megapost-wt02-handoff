extends RefCounted
## Крупные блоки, которые остаются видимыми при любом LOD.

const B := preload("res://world/gen/PostalBiome.gd")
const K = B.Kind
const METAL := Color("#363c44")
const STONE := Color("#83827f")

var boxes: Array
var pipes: Array
var id: B.Kind
var basis: Basis
var origin: Vector3
var w: float
var d: float
var h: float
var hand: float
var tint: Color
var signal_color: Color


static func emit(out: Array, tubes: Array, site: Dictionary, detailed: bool) -> void:
	var shape := new()
	shape.boxes = out
	shape.pipes = tubes
	shape.id = site.biome
	shape.basis = site.basis
	shape.origin = site.base
	shape.w = site.width
	shape.d = site.depth
	shape.h = site.height
	shape.hand = site.hand
	shape.tint = site.color
	shape.signal_color = B.SIGNALS[shape.id]
	if detailed:
		shape._frames()
	else:
		shape._shell()


func _shell() -> void:
	# Непрерывная шахта в центре служит опорой для внешних секций и узлом стыковки мостов.
	_block(Vector3(0, 0.5, 0), Vector3(0.29, 1, 0.43), tint.darkened(0.13))
	match id:
		K.LIVING:
			_living()
		K.SORTING:
			_sorting()
		K.ARCHIVE, K.INCIDENT:
			_archives()
		K.PNEUMATIC, K.GHOST:
			_pneumatic()
		K.MACHINE:
			_machine()
		K.MONOLITH:
			_monolith()
		K.WELL:
			_well()


func _living() -> void:
	_block(Vector3(-0.29, 0.36, -0.18), Vector3(0.25, 0.72, 0.53), tint, 1.0)
	_block(Vector3(0.29, 0.30, 0.19), Vector3(0.25, 0.60, 0.52), tint, 1.0)
	for i in 5:
		var y := 0.12 + float(i) * 0.174
		var side := -0.13 if i % 2 == 0 else 0.12
		_block(Vector3(side, y, 0.035), Vector3(0.88, 0.086, 0.92), tint.lerp(STONE, 0.27), 1.0)
		_block(Vector3(side, y - 0.048, 0.035), Vector3(0.91, 0.013, 0.96), METAL)
		_block(Vector3(side + 0.07, y - 0.035, 0.504), Vector3(0.31, 0.004, 0.018), signal_color, 0.0, 0.38)
	_block(Vector3(0.05, 0.943, 0.02), Vector3(0.49, 0.103, 0.54), tint, 1.0)


func _sorting() -> void:
	for side in [-0.33, 0.32]:
		_block(Vector3(side, 0.37, -0.09), Vector3(0.18, 0.74, 0.72), tint)
	for y in [0.18, 0.46, 0.69]:
		_block(Vector3(0.0, y, -0.10), Vector3(1.13, 0.126, 0.91), tint.lerp(STONE, 0.38), 0.5)
		_block(Vector3(0.0, y - 0.072, 0.24), Vector3(1.18, 0.021, 0.43), METAL)
		_block(Vector3(0.0, y - 0.032, 0.364), Vector3(0.79, 0.009, 0.051), signal_color, 0.0, 0.51)
		for side in [-0.39, 0.39]:
			_brace(Vector3(side * 0.54, y - 0.171, -0.11), Vector3(side, y - 0.07, 0.23), 0.073, tint)
	_block(Vector3(-0.18, 0.865, -0.13), Vector3(0.58, 0.24, 0.66), tint, 0.5)


func _archives() -> void:
	var sealed := id == K.INCIDENT
	var glass := 0.0 if sealed else 1.0
	_block(Vector3(-0.29, 0.44, -0.12), Vector3(0.45, 0.88, 0.81), tint, glass)
	_block(Vector3(0.31, 0.34, 0.12), Vector3(0.38, 0.68, 0.85), tint.lerp(STONE, 0.29), glass)
	_block(Vector3(-0.23, 0.924, -0.18), Vector3(0.37, 0.131, 0.64), tint, glass)
	for line in [-0.44, -0.30, -0.16, 0.20, 0.34, 0.47]:
		var high := 0.855 if line < 0.0 else 0.66
		var front := 0.286 if line < 0.0 else 0.554
		_block(Vector3(line, high * 0.5, front), Vector3(0.048, high, 0.104), tint.lerp(STONE, 0.34))
	for y in [0.25, 0.52, 0.67]:
		_block(Vector3(0, y, 0.23), Vector3(0.87, 0.036, 0.38), METAL)
	if sealed:
		_block(Vector3(0.31, 0.562, 0.554), Vector3(0.35, 0.110, 0.075), METAL)
		for x in [0.19, 0.31, 0.43]:
			_block(Vector3(x, 0.586, 0.599), Vector3(0.026, 0.056, 0.020), signal_color, 0.0, 0.65)


func _pneumatic() -> void:
	var ghost := id == K.GHOST
	var shell := tint.lightened(0.085)
	_block(Vector3(-0.19, 0.393, -0.15), Vector3(0.50, 0.78, 0.67), tint)
	_block(Vector3(-0.16, 0.875, -0.15), Vector3(0.40, 0.212, 0.60), tint)
	_block(Vector3(0.17, 0.375, 0.02), Vector3(0.65, 0.106 if ghost else 0.074, 0.88), METAL)
	for side in ([-0.26, 0.26] if ghost else [-0.26, 0.02, 0.30]):
		var x := float(side)
		var high := 0.70 if x < 0.14 else 0.87
		var radius := (0.118 if ghost else 0.084) * w
		_pipe(Vector3(x, 0.02, 0.34), Vector3(x, high, 0.34), radius, shell)
		for y in [0.17, 0.35, 0.54, 0.67]:
			_pipe(Vector3(x, y - 0.005, 0.34), Vector3(x, y + 0.005, 0.34), radius * 1.16, METAL)
			_block(Vector3(x, y, 0.22), Vector3(0.12, 0.023, 0.46), METAL)
		_block(Vector3(x, 0.414, 0.34), Vector3(0.10, 0.029, 0.29), signal_color, 0.0, 0.44)
	if ghost:
		_block(Vector3(0.29, 0.64, -0.11), Vector3(0.30, 0.61, 0.51), tint.darkened(0.21))
	else:
		_block(Vector3(0.22, 0.846, 0.13), Vector3(0.54, 0.091, 0.70), tint, 0.5)


func _machine() -> void:
	for side in [-0.38, 0.37]:
		_brace(Vector3(side, 0.02, -0.12), Vector3(side * 0.78, 0.53, -0.12), 0.174, tint)
	_block(Vector3(0.0, 0.52, -0.08), Vector3(1.16, 0.24, 0.96), tint)
	_block(Vector3(0.0, 0.52, 0.427), Vector3(0.96, 0.142, 0.066), METAL)
	for i in range(-2, 3):
		_block(Vector3(i * 0.21, 0.532, 0.452), Vector3(0.047, 0.161, 0.077), tint.lerp(STONE, 0.29))
	_block(Vector3(-0.17, 0.765, -0.14), Vector3(0.59, 0.26, 0.68), tint)
	_block(Vector3(0.0, 0.406, 0.44), Vector3(0.76, 0.005, 0.04), signal_color, 0.0, 0.43)


func _monolith() -> void:
	for side in [-0.265, 0.255]:
		var high := 0.97 if side < 0.0 else 0.833
		var y := high * 0.5
		_block(Vector3(side, y, -0.05), Vector3(0.43, high, 1.02), tint)
		for band in [0.21, 0.49, 0.72]:
			_block(Vector3(side, band, 0.47), Vector3(0.398, 0.028, 0.046), METAL)
	_block(Vector3(0, 0.64, 0.318), Vector3(0.26, 0.064, 0.27), METAL)
	_block(Vector3(0, 0.654, 0.463), Vector3(0.20, 0.0045, 0.019), signal_color, 0.0, 0.42)


func _well() -> void:
	for side in [-0.31, 0.31]:
		_block(Vector3(side, 0.425, -0.21), Vector3(0.18, 0.85, 0.36), tint)
		_brace(Vector3(side, 0.08, 0.45), Vector3(side, 0.79, -0.10), 0.12, tint.lerp(STONE, 0.22))
	for y in [0.16, 0.43, 0.73]:
		_block(Vector3(0, y, 0.04), Vector3(0.91, 0.04, 0.74), METAL)
		_block(Vector3(0, y + 0.02, 0.04), Vector3(0.78, 0.011, 0.67), tint, 0.5)
		_block(Vector3(0, y + 0.014, 0.427), Vector3(0.72, 0.004, 0.02), signal_color, 0.0, 0.35)
	_block(Vector3(0, 0.935, -0.10), Vector3(0.64, 0.095, 0.54), tint, 0.5)


func _frames() -> void:
	match id:
		K.LIVING, K.SORTING:
			var counts := 5 if id == K.LIVING else 3
			for i in counts:
				var y := 0.12 + float(i) * 0.174 if id == K.LIVING else float([0.18, 0.46, 0.69][i])
				var center := (-0.13 if i % 2 == 0 else 0.12) if id == K.LIVING else 0.0
				var front := 0.497 if id == K.LIVING else 0.363
				for k in range(-2, 3):
					_block(Vector3(center + k * 0.15, y, front), Vector3(0.022, 0.074, 0.061), tint.lightened(0.19))
		K.ARCHIVE, K.INCIDENT:
			for y in [0.20, 0.37, 0.52, 0.65, 0.81]:
				_block(Vector3(-0.28, y, 0.324), Vector3(0.42, 0.008, 0.077), STONE)
		K.PNEUMATIC, K.GHOST:
			for y in [0.18, 0.34, 0.52, 0.64]:
				_block(Vector3(0, y, 0.15), Vector3(0.78, 0.009, 0.21), METAL)
		K.MACHINE, K.MONOLITH:
			for k in range(-3, 4):
				var y := 0.52 if id == K.MACHINE else 0.654
				var front := 0.473 if id == K.MACHINE else 0.48
				_block(Vector3(k * 0.11, y, front), Vector3(0.042, 0.014, 0.012), tint.lightened(0.23))
		K.WELL:
			for y in [0.16, 0.43, 0.73]:
				for x in [-0.30, -0.10, 0.10, 0.30]:
					_block(Vector3(x, y + 0.027, 0.393), Vector3(0.024, 0.018, 0.046), tint.lightened(0.25))


func _point(p: Vector3) -> Vector3:
	return origin + basis * Vector3(p.x * w * hand, p.y * h, p.z * d)


func _block(at: Vector3, size: Vector3, color: Color, facade: float = 0.0, emission: float = 0.0) -> void:
	var scale := Vector3(w, h, d) * size
	boxes.append([Transform3D(basis.scaled_local(scale), _point(at)), color, Color(emission, 0.0, 0.0, facade)])


func _brace(start: Vector3, finish: Vector3, width: float, color: Color) -> void:
	var a := _point(start)
	var b := _point(finish)
	var offset := b - a
	var rotation := Basis.looking_at(offset.normalized(), basis.z, true)
	boxes.append([Transform3D(rotation.scaled_local(Vector3(width * w, width * d, offset.length())), a.lerp(b, 0.5)),
		color, Color(0.0, 0.0, 0.0, 0.0)])


func _pipe(start: Vector3, finish: Vector3, radius: float, color: Color) -> void:
	var a := _point(start)
	var b := _point(finish)
	pipes.append([Transform3D(basis.scaled_local(Vector3(radius, b.y - a.y, radius)), a.lerp(b, 0.5)),
		color, Color(0.0, 0.0, 0.0, 0.0)])
