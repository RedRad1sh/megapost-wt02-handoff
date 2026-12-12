class_name WorldBatch
extends RefCounted
## Сборщик геометрии одного чанка.
##
## Вместо тысяч отдельных MeshInstance3D/StaticBody3D чанк накапливает:
##   * коробки — сливаются в один ArrayMesh на материал + один StaticBody3D со всеми формами;
##   * GLB-инстансы — группируются в MultiMeshInstance3D по (модель, LOD-режим, вертикальная полоса),
##     у ближнего режима есть пара «полный меш до N м / прокси дальше N м» через visibility_range.
## Итог: десятки draw call на чанк вместо сотен-тысяч.

## NEAR: полный меш вблизи, прокси дальше; MID: прокси вблизи, призрак дальше (повторяющийся рельеф).
enum Lod { NEAR, PROXY, GHOST, MID }

const BAND_DEPTH := 400.0
## Ближние экземпляры группируются по ячейкам: visibility_range у MultiMesh считается
## по всей группе, поэтому группа на весь чанк держала бы полный меш видимым на 100+ м.
const NEAR_CELL := 18.0
## Гистерезис переключения visibility_range (м).
const VISIBILITY_HYSTERESIS := 4.0

var _boxes: Dictionary = {}          # Material -> Array[[Transform3D, Vector3]]
var _shapes: Array = []              # [[Transform3D, Vector3]]
var _instances: Dictionary = {}      # key -> {path, lod, tint, xforms: Array[Transform3D]}
var support_links: Array[Dictionary] = []
var batch_detail: bool = true
var micro_detail: bool = true
var near_range: float = 40.0

func box(pos: Vector3, size: Vector3, mat: Material, collision: bool, basis: Basis = Basis.IDENTITY) -> void:
	var xf := Transform3D(basis, pos)
	if mat != null:
		if not _boxes.has(mat):
			_boxes[mat] = []
		_boxes[mat].append([xf, size])
	if collision:
		_shapes.append([xf, size])

func collider(pos: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	_shapes.append([Transform3D(basis, pos), size])

## Ставит модель так, что опорная точка её габарита (anchor: 0..1 по каждой оси AABB)
## оказывается в pos, а «лицо» (front, вектор в пространстве модели) смотрит в face_dir.
## Возвращает итоговый габарит в координатах чанка.
func model(path: String, pos: Vector3, scale: float, front: Vector3, face_dir: Vector3, lod: int = Lod.NEAR, anchor: Vector3 = Vector3(0.5, 0.0, 0.5), collision: bool = false, tint: Color = Color.WHITE) -> AABB:
	var e := MegaMeshLib.entry(path)
	if not e.get("ok", false):
		return AABB()
	var aabb: AABB = e["aabb"]
	var b := Basis(Vector3.UP, yaw_to(front, face_dir)).scaled(Vector3.ONE * scale)
	var pivot := aabb.position + aabb.size * anchor
	return model_xf(path, Transform3D(b, pos) * Transform3D(Basis.IDENTITY, -pivot), lod, collision, tint)

## Ставит модель произвольной трансформацией (как корень GLB-сцены).
func model_xf(path: String, root_xf: Transform3D, lod: int = Lod.NEAR, collision: bool = false, tint: Color = Color.WHITE) -> AABB:
	var e := MegaMeshLib.entry(path)
	if not e.get("ok", false):
		return AABB()
	var placed := root_xf * (e["xf"] as Transform3D)
	var world_box: AABB = placed * (e["mesh"] as Mesh).get_aabb()
	var cell := "%d" % floori(root_xf.origin.z / BAND_DEPTH)
	if lod == Lod.NEAR:
		var c := (world_box.get_center() / NEAR_CELL).floor()
		cell = "%d,%d,%d" % [c.x, c.y, c.z]
	elif lod == Lod.MID:
		# Средний слой — один прокси на модель: сотни микро-MultiMesh не ускоряют дальний фасад.
		cell = "mid"
	var key := "%s|%d|%s|%s" % [path, lod, cell, tint.to_html()]
	if not _instances.has(key):
		_instances[key] = {"path": path, "lod": lod, "tint": tint, "xforms": []}
	_instances[key]["xforms"].append(placed)
	if collision:
		_shapes.append([Transform3D(Basis.IDENTITY, world_box.get_center()), world_box.size])
	return world_box

## Угол поворота вокруг Y, который переводит направление front в face_dir.
static func yaw_to(front: Vector3, face_dir: Vector3) -> float:
	var a := Vector2(front.x, front.z)
	var b := Vector2(face_dir.x, face_dir.z)
	if a.length_squared() < 0.0001 or b.length_squared() < 0.0001:
		return 0.0
	# Basis(UP, t) переводит (x, z) в (x cos t + z sin t, -x sin t + z cos t).
	return atan2(a.y, a.x) - atan2(b.y, b.x)

class MeshCommit extends RefCounted:
	var stats: Dictionary = {}
	var _batch: RefCounted
	var _parent: Node3D
	var _materials: Array
	var _material := 0
	var _box := 0
	var _surface_boxes := 0
	var _mesh_count := 0
	var _surface_limit: int
	var _surface: SurfaceTool
	var _boxes := 0
	var _finished := false

	func _init(batch: RefCounted, parent: Node3D, surface_limit: int) -> void:
		_batch = batch
		_parent = parent
		_materials = batch._boxes.keys()
		_surface_limit = surface_limit

	func step(budget_usec: int) -> bool:
		if _finished:
			return true
		var started := Time.get_ticks_usec()
		while _material < _materials.size():
			if _surface == null:
				_surface = SurfaceTool.new()
				_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			var list: Array = _batch._boxes[_materials[_material]]
			while _box < list.size() and (_surface_limit <= 0 or _surface_boxes < _surface_limit):
				_batch._append_box(_surface, list[_box][0], list[_box][1])
				_box += 1
				_surface_boxes += 1
				if _box % 8 == 0 and Time.get_ticks_usec() - started >= budget_usec:
					return false
			_surface.generate_tangents()
			var mesh := MeshInstance3D.new()
			mesh.name = "MergedBoxes"
			mesh.mesh = _surface.commit()
			mesh.material_override = _materials[_material]
			_parent.add_child(mesh)
			_boxes += _surface_boxes
			_mesh_count += 1
			_surface_boxes = 0
			if _box == list.size():
				_material += 1
				_box = 0
			_surface = null
			if Time.get_ticks_usec() - started >= budget_usec:
				return false
		_batch._boxes.clear()
		stats = _batch.commit(_parent)
		stats["boxes"] = _boxes
		stats["box_meshes"] = _mesh_count
		_finished = true
		return true


func begin_commit(parent: Node3D, surface_limit: int = 0) -> MeshCommit:
	return MeshCommit.new(self, parent, surface_limit)


func commit(parent: Node3D) -> Dictionary:
	var stats := {"box_meshes": 0, "boxes": 0, "shapes": _shapes.size(), "multimesh": 0, "instances": 0}
	for mat in _boxes:
		var list: Array = _boxes[mat]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for item in list:
			_append_box(st, item[0], item[1])
		# Нормали-карты (CC0-материалы) требуют тангентов; UV у боксов мировые (_append_box).
		st.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.name = "MergedBoxes"
		mi.mesh = st.commit()
		mi.material_override = mat
		parent.add_child(mi)
		stats["box_meshes"] += 1
		stats["boxes"] += list.size()
	if not _shapes.is_empty():
		var body := StaticBody3D.new()
		body.name = "ChunkCollision"
		parent.add_child(body)
		for item in _shapes:
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = item[1]
			cs.shape = shape
			cs.transform = item[0]
			body.add_child(cs)
	for key in _instances:
		var g: Dictionary = _instances[key]
		var e := MegaMeshLib.entry(g["path"])
		var xforms: Array = g["xforms"]
		stats["instances"] += xforms.size()
		var mat := MegaMeshLib.tinted_material(g["path"], g["tint"])
		match int(g["lod"]):
			Lod.NEAR:
				if e["proxy"] == e["mesh"]:
					_add_mm(parent, e["mesh"], xforms, 0.0, 0.0, mat)
					stats["multimesh"] += 1
				else:
					_add_mm(parent, e["mesh"], xforms, 0.0, near_range, mat)
					_add_mm(parent, e["proxy"], xforms, near_range, 0.0, mat)
					stats["multimesh"] += 2
			Lod.MID:
				_add_mm(parent, e["proxy"], xforms, 0.0, near_range * 2.0, mat)
				_add_mm(parent, e["ghost"], xforms, near_range * 2.0, 0.0, mat)
				stats["multimesh"] += 2
			Lod.PROXY:
				_add_mm(parent, e["proxy"], xforms, 0.0, 0.0, mat)
				stats["multimesh"] += 1
			Lod.GHOST:
				_add_mm(parent, e["ghost"], xforms, 0.0, 0.0, mat)
				stats["multimesh"] += 1
	_boxes.clear()
	_shapes.clear()
	_instances.clear()
	return stats

func _add_mm(parent: Node3D, mesh: Mesh, xforms: Array, vis_begin: float, vis_end: float, mat: Material) -> void:
	# Узел ставится в центр группы: visibility_range меряется от его габарита.
	var center := Vector3.ZERO
	for xf in xforms:
		center += (xf as Transform3D).origin
	center /= float(xforms.size())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		var xf: Transform3D = xforms[i]
		xf.origin -= center
		mm.set_instance_transform(i, xf)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Batch_%s" % mesh.resource_name if mesh.resource_name != "" else "Batch"
	mmi.multimesh = mm
	mmi.position = center
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if mat != null:
		mmi.material_override = mat
	mmi.visibility_range_begin = vis_begin
	mmi.visibility_range_end = vis_end
	# Без затухания margin работает как гистерезис: пара «полный меш / прокси» не мигает,
	# когда камера стоит ровно на границе диапазона.
	if vis_begin > 0.0:
		mmi.visibility_range_begin_margin = VISIBILITY_HYSTERESIS
	if vis_end > 0.0:
		mmi.visibility_range_end_margin = VISIBILITY_HYSTERESIS
	parent.add_child(mmi)

static func _append_box(st: SurfaceTool, xf: Transform3D, size: Vector3) -> void:
	var h := size * 0.5
	# Детерминированная микро-вариация тона каждого блока по его мировой позиции и габариту:
	# благодаря этому соседние блоки, рёбра и кирпичики никогда не сливаются в плоское пятно одного цвета.
	var seed_h := sin(xf.origin.x * 12.9898 + xf.origin.y * 78.233 + xf.origin.z * 37.719 + size.x * 4.13) * 43758.5453
	var block_var := lerpf(0.74, 1.14, seed_h - floorf(seed_h))
	var faces := [
		[Vector3.RIGHT, Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, -h.y, h.z)],
		[Vector3.LEFT, Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z), Vector3(-h.x, -h.y, -h.z)],
		[Vector3.UP, Vector3(-h.x, h.y, -h.z), Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z)],
		[Vector3.DOWN, Vector3(-h.x, -h.y, h.z), Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z)],
		[Vector3.BACK, Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, -h.y, h.z)],
		[Vector3.FORWARD, Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, -h.y, -h.z)],
	]
	for f in faces:
		var local_n: Vector3 = f[0] as Vector3
		var n: Vector3 = (xf.basis * local_n).normalized()
		var p0: Vector3 = xf * (f[1] as Vector3)
		var p1: Vector3 = xf * (f[2] as Vector3)
		var p2: Vector3 = xf * (f[3] as Vector3)
		var p3: Vector3 = xf * (f[4] as Vector3)
		# Направленный контраст граней (чтобы скошенные под углом 15..60° стены и контрфорсы чётко читались по плоскостям):
		var dir_shade := 1.0
		if n.y < -0.45:
			dir_shade = 0.36
		elif n.y > 0.45:
			dir_shade = 0.94
		else:
			dir_shade = clampf(0.84 + n.x * 0.14 + n.z * 0.10, 0.62, 1.12)
		var u_axis := Vector3(1, 0, 0) if absf(n.x) < 0.9 else Vector3(0, 0, 1)
		var v_axis := Vector3(0, 1, 0) if absf(n.y) < 0.9 else Vector3(0, 0, 1)
		var l0: Vector3 = f[1] as Vector3
		var l1: Vector3 = f[2] as Vector3
		var l2: Vector3 = f[3] as Vector3
		var l3: Vector3 = f[4] as Vector3
		var tri_p := [p0, p1, p2, p0, p2, p3]
		var tri_l := [l0, l1, l2, l0, l2, l3]
		if (p1 - p0).cross(p2 - p0).dot(n) > 0.0:
			tri_p = [p0, p2, p1, p0, p3, p2]
			tri_l = [l0, l2, l1, l0, l3, l2]
		for vi in 6:
			var p: Vector3 = tri_p[vi]
			var lp: Vector3 = tri_l[vi]
			var v_ao := 1.0
			if absf(local_n.y) < 0.5:
				v_ao = 0.60 if lp.y < 0.0 else 1.03
			var shade := clampf(block_var * dir_shade * v_ao, 0.22, 1.25)
			st.set_color(Color(shade, shade * 0.99, shade * 0.98, 1.0))
			st.set_normal(n)
			var uv := Vector2(p.dot(u_axis), -p.dot(v_axis)) * 0.085
			st.set_uv(uv)
			st.set_uv2(uv)
			st.add_vertex(p)
