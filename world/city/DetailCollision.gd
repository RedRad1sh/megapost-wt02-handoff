extends RefCounted
## Коллизия деталей (рельеф, трубы, консоли, барабаны) — только рядом с курьером.
## Near-чанк массы раскладывает свои детали по ячейкам CELL м (ChunkJob, meta "detail_cells").
## Здесь ячейки в радиусе RADIUS получают одну сетку коллизии (ConcavePolygonShape3D) на ячейку;
## сборка граней — порциями в бюджете кадра, удаление — один queue_free. Основные объёмы башен,
## галереи и мосты — по-прежнему боксы чанка (ChunkJob._solids), они от этого не зависят.

const CELL := 48.0
const RADIUS := 150.0
const EXIT := 200.0
const NEAR_LEVEL := 1

var mass                        # ChunkLayer массы
var active: Dictionary = {}     # id -> StaticBody3D
var stats := {"cells": 0, "built": 0, "max_ms": 0.0, "faces": 0, "scan_ms": 0.0, "scans": 0}

var _queue: Array = []          # [dist, id, node, cell]
var _scan_pos := Vector3(INF, INF, INF)
var _scan_built := -1
# Текущая сборка.
var _b_id := ""
var _b_node: Node3D
var _b_xfs: Array = []
var _b_types: Array = []
var _b_body: StaticBody3D
var _b_i := 0

static var _box := PackedVector3Array()
static var _cyl := PackedVector3Array()


func _init(mass_layer) -> void:
	mass = mass_layer
	if _box.is_empty():
		_make_units()


## Работа в пределах deadline (usec).
func step(pos: Vector3, deadline: int) -> void:
	var built: int = mass.stats.built
	if pos.distance_to(_scan_pos) > 12.0 or built != _scan_built:
		var ts := Time.get_ticks_usec()
		_scan(pos)
		stats.scan_ms = maxf(stats.scan_ms, float(Time.get_ticks_usec() - ts) / 1000.0)
		stats.scans += 1
		_scan_pos = pos
		_scan_built = built
	while Time.get_ticks_usec() < deadline:
		if _b_id == "":
			if _queue.is_empty():
				return
			var q: Array = _queue.pop_front()
			var node: Node3D = q[2]
			if not is_instance_valid(node) or active.has(q[1]):
				continue
			var cells: Dictionary = node.get_meta("detail_cells", {})
			var c: Array = cells.get(q[3], [])
			if c.is_empty():
				continue
			_b_id = q[1]
			_b_node = node
			_b_xfs = c[0]
			_b_types = c[1]
			_b_body = StaticBody3D.new()
			_b_body.name = "DetailCol"
			_b_i = 0
		var t0 := Time.get_ticks_usec()
		while _b_i < _b_xfs.size():
			var xf: Transform3D = _b_xfs[_b_i]
			var sc := xf.basis.get_scale()
			var cs := CollisionShape3D.new()
			if _b_types[_b_i]:
				var cyl := CylinderShape3D.new()
				cyl.radius = sc.x * 0.5
				cyl.height = sc.y
				cs.shape = cyl
			else:
				var box := BoxShape3D.new()
				box.size = sc
				cs.shape = box
			cs.transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
			_b_body.add_child(cs)
			_b_i += 1
			if (_b_i & 15) == 0 and Time.get_ticks_usec() >= deadline:
				return
		if is_instance_valid(_b_node):
			_b_body.top_level = true
			_b_node.add_child(_b_body)
			_b_body.global_transform = Transform3D.IDENTITY
			active[_b_id] = _b_body
			stats.built += 1
			stats.faces += _b_xfs.size()
		else:
			_b_body.free()
		stats.max_ms = maxf(stats.max_ms, float(Time.get_ticks_usec() - t0) / 1000.0)
		_b_id = ""
		_b_body = null
		_b_xfs = []
		_b_types = []
	stats.cells = active.size()


## Нужна ли ещё сборка рядом с точкой (старт/телепорт ждут её).
func busy_near(pos: Vector3, radius := 40.0) -> bool:
	if _b_id != "":
		return true
	for q in _queue:
		if float(q[0]) < radius:
			return true
	return false


func _scan(pos: Vector3) -> void:
	var want := {}
	for key in mass.current:
		var e: Dictionary = mass.current[key]
		if int(e.level) != NEAR_LEVEL:
			continue
		var node: Node3D = e.node
		if not is_instance_valid(node) or not node.has_meta("detail_cells"):
			continue
		if _dist(node.get_meta("detail_aabb"), pos) > EXIT:
			continue
		var cells: Dictionary = node.get_meta("detail_cells")
		var nid := node.get_instance_id()
		# Прямой перебор ячеек сетки вокруг точки (детали ячейки могут торчать за её границу — +1 ячейка).
		var c0 := Vector3i(((pos - Vector3.ONE * (EXIT + CELL)) / CELL).floor())
		var c1 := Vector3i(((pos + Vector3.ONE * (EXIT + CELL)) / CELL).floor())
		for cz in range(c0.z, c1.z + 1):
			for cy in range(c0.y, c1.y + 1):
				for cx in range(c0.x, c1.x + 1):
					var ck := Vector3i(cx, cy, cz)
					var cell = cells.get(ck)
					if cell == null:
						continue
					var d := _dist(cell[2], pos)
					var id := "%d:%d:%d:%d" % [nid, cx, cy, cz]
					if d < (EXIT if active.has(id) else RADIUS):
						want[id] = [d, id, node, ck]
	for id in active.keys():
		var body: Node = active[id]
		if not want.has(id) or not is_instance_valid(body):
			if is_instance_valid(body):
				body.queue_free()
			active.erase(id)
	if _b_id != "" and not want.has(_b_id):
		_b_id = ""
		if is_instance_valid(_b_body):
			_b_body.free()
		_b_body = null
	_queue.clear()
	for id in want:
		if not active.has(id) and id != _b_id:
			_queue.append(want[id])
	_queue.sort_custom(func(a, b): return a[0] < b[0])


static func _dist(ab: AABB, p: Vector3) -> float:
	return p.distance_to(p.clamp(ab.position, ab.end))


## Единичный бокс (12 треугольников) и 8-гранная призма (28) — грани для сетки коллизии.
static func _make_units() -> void:
	var c := [Vector3(-0.5, -0.5, -0.5), Vector3(0.5, -0.5, -0.5), Vector3(0.5, -0.5, 0.5), Vector3(-0.5, -0.5, 0.5),
		Vector3(-0.5, 0.5, -0.5), Vector3(0.5, 0.5, -0.5), Vector3(0.5, 0.5, 0.5), Vector3(-0.5, 0.5, 0.5)]
	for q in [[0, 1, 2, 3], [7, 6, 5, 4], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]]:
		_box.append_array([c[q[0]], c[q[1]], c[q[2]], c[q[0]], c[q[2]], c[q[3]]])
	var n := 8
	var ring: Array[Vector3] = []
	for i in n:
		var a := TAU * float(i) / n
		ring.append(Vector3(cos(a) * 0.5, 0.0, sin(a) * 0.5))
	var top := Vector3.UP * 0.5
	var bot := Vector3.DOWN * 0.5
	for i in n:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % n]
		_cyl.append_array([a + bot, b + bot, b + top, a + bot, b + top, a + top])
		_cyl.append_array([bot, b + bot, a + bot, top, a + top, b + top])
