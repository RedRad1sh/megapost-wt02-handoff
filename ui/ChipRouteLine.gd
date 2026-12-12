extends Control
## ChipRouteLine — линия маршрута в поле зрения: не подсказка, а приказ чипа.
##
## Рисует ломаную от центра экрана к цели в мире, с изломом на «узле программы».
## Официальный путь — ровная линия и ромб на цели. Обход программы — рваная
## ломаная, дрожащая и с разрывом: чип знает, что вы сошли с маршрута.

var state: ChipState = null
var camera: Camera3D = null
## Мировая точка цели (паллета приёма, окно выдачи).
var target_world: Vector3 = Vector3.ZERO
var has_target: bool = false

@export var official_color: Color = Color(0.44, 0.86, 1.0, 0.55)
@export var illegal_color: Color = Color(1.0, 0.42, 0.30, 0.75)
@export var node_color: Color = Color(1.0, 0.92, 0.55, 0.85)
@export var line_width: float = 2.0
@export var dash_length: float = 14.0
@export var dash_gap: float = 10.0

var _t: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Шрифт для подписи у маркера: дистанция и перепад высоты.
var _font: Font = null
@export var edge_margin: float = 56.0
@export var offscreen_distance: float = 0.0
@export var offscreen_dy: float = 0.0
## Дополнительное дрожание от надзора: чем нестабильнее чип, тем рванее приказ.
@export var fault_amp: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_rng.seed = 20261130
	_font = ThemeDB.fallback_font


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	if state == null or camera == null or not has_target:
		return
	var origin: Vector3 = camera.global_position
	offscreen_distance = origin.distance_to(target_world)
	offscreen_dy = target_world.y - origin.y
	# Экранная проекция цели: чип видит адрес, а не место. Если адрес вне кадра
	# (мегаструктура: цель может быть на 500 м ниже), точка прижимается к краю
	# экрана — приказ всегда указывает направление.
	var target_2d: Vector2 = camera.unproject_position(target_world)
	var clamped: bool = false
	if camera.is_position_behind(target_world):
		var dir3: Vector3 = (target_world - origin).normalized()
		target_2d = size * 0.5 + Vector2(dir3.x, -dir3.y).normalized() * maxf(size.x, size.y)
		clamped = true
	else:
		var inside: Rect2 = Rect2(Vector2(edge_margin, edge_margin),
			size - Vector2(edge_margin, edge_margin) * 2.0)
		if not inside.has_point(target_2d):
			# Тянем точку к центру, пока не попадёт в допустимую рамку.
			var center: Vector2 = size * 0.5
			var dir: Vector2 = (target_2d - center)
			if dir.length() < 0.001:
				dir = Vector2.DOWN
			var scale: float = 1.0
			var found: bool = false
			for _i in 12:
				var probe: Vector2 = center + dir * scale
				if inside.has_point(probe):
					target_2d = probe
					found = true
					break
				scale *= 0.75
			if not found:
				target_2d = center + dir.normalized() * 10.0
			clamped = true
	var center: Vector2 = size * 0.5
	var illegal: bool = state.route_mode == &"illegal"
	var col: Color = illegal_color if illegal else official_color
	# Чем выше аномалия, тем сильнее чип «плывёт»: приказ теряет чёткость.
	var integrity: float = state.integrity()
	col.a *= lerpf(0.55, 1.0, integrity)

	var points: PackedVector2Array = _polyline(center, target_2d, illegal)
	if illegal:
		_draw_broken(points, col)
	else:
		_draw_dashed(points, col)
	_draw_target_marker(target_2d, col, illegal, clamped)


## Ломаная чипа: официальный путь — через один узел-излом, обход — через три.
func _polyline(from: Vector2, to: Vector2, illegal: bool) -> PackedVector2Array:
	var dir: Vector2 = (to - from)
	var dist: float = dir.length()
	if dist < 1.0:
		return PackedVector2Array()
	var n: Vector2 = dir / dist
	var perp: Vector2 = Vector2(-n.y, n.x)
	var pts := PackedVector2Array()
	pts.append(from)
	var nodes: int = 3 if illegal else 1
	var jitter: float = 1.0 if illegal else 0.0
	for i in range(1, nodes + 1):
		var k: float = float(i) / float(nodes + 1)
		var base: Vector2 = from.lerp(to, k)
		# Официальный узел смещён по вертикали экрана: маршрут «идёт по ярусам».
		var off: float = (dist * 0.10 if not illegal else dist * 0.16) * (1.0 if i % 2 == 1 else -1.0)
		if illegal:
			off += sin(_t * 9.0 + float(i) * 2.1) * jitter * 6.0
		# Надзор ломает и официальную линию: она перестаёт быть ровной.
		off += sin(_t * 14.0 + float(i) * 3.3) * fault_amp
		pts.append(base + perp * off)
	pts.append(to)
	# Финальная точка — ровно цель, без дрожания: маркер должен стоять на адресе.
	pts[pts.size() - 1] = to
	return pts


func _draw_dashed(pts: PackedVector2Array, col: Color) -> void:
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var seg: float = a.distance_to(b)
		if seg < 0.5:
			continue
		var dir: Vector2 = (b - a) / seg
		var travelled: float = 0.0
		while travelled < seg:
			var s0: float = travelled
			var s1: float = minf(travelled + dash_length, seg)
			draw_line(a + dir * s0, a + dir * s1, col, line_width, true)
			travelled += dash_length + dash_gap


## Обход программы: линия с разрывами и дрожанием — чип не знает этого пути.
func _draw_broken(pts: PackedVector2Array, col: Color) -> void:
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var seg: float = a.distance_to(b)
		if seg < 0.5:
			continue
		var dir: Vector2 = (b - a) / seg
		var perp: Vector2 = Vector2(-dir.y, dir.x)
		var steps: int = int(seg / 26.0) + 1
		var prev: Vector2 = a
		for s in range(1, steps + 1):
			var k: float = float(s) / float(steps)
			var p: Vector2 = a + dir * (seg * k)
			p += perp * sin(_t * 26.0 + float(s) * 1.7) * 2.4
			# Каждый третий отрезок выпадает: интерфейс теряет путь.
			if (s + i) % 3 != 0:
				draw_line(prev, p, col, line_width, true)
			prev = p
	_draw_target_marker(pts[pts.size() - 1], col, false, false)


func _draw_target_marker(p: Vector2, col: Color, illegal: bool, clamped: bool) -> void:
	var r: float = 7.0 + sin(_t * 3.0) * 1.5
	var c: Color = col
	c.a = minf(1.0, col.a * 1.4)
	if illegal:
		draw_arc(p, r, 0.0, TAU, 16, c, 1.5, true)
		# Перечёркнутая цель: адрес вне программы.
		draw_line(p + Vector2(-r, -r), p + Vector2(r, r), c, 1.5, true)
	else:
		var pts := PackedVector2Array([
			p + Vector2(0.0, -r), p + Vector2(r, 0.0), p + Vector2(0.0, r), p + Vector2(-r, 0.0)
		])
		draw_polyline(pts + PackedVector2Array([pts[0]]), c, 1.5, true)
	if clamped:
		# Цель вне кадра: чип сообщает дистанцию и перепад высоты — ярусы не видны на глаз.
		var label: String = "%d м" % int(offscreen_distance)
		if absf(offscreen_dy) >= 4.0:
			label += ("  ▲%d" if offscreen_dy > 0.0 else "  ▼%d") % int(absf(offscreen_dy))
		if _font != null:
			draw_string(_font, p + Vector2(12.0, 5.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, c)
