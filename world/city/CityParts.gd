extends RefCounted
## Пакет геометрии: боксы и трубы в два MultiMesh с одним материалом. Без коллизий.

const FINISH_KIT := "res://world/city/SurfaceKitV6.gd"
const StreetNotes := preload("res://world/city/StreetNotes.gd")
const StreetMeshes := preload("res://world/city/StreetMeshes.gd")
const SHADER := preload("res://world/city/Megastructure.gdshader")
const TEXTURE := preload("res://assets/materials/postal/aggregate.png")
const C := preload("res://world/city/CityConfig.gd")
const FACADE_BOX_MIN := 4096
const FACADE_TUBE_MIN := 1536
# Slot 4 is either a draw transform or a tag for untrimmed primitives.
const PLANT_TRIM := &"plant_trim"
const TRIM_RANGE := 210.0

const CONCRETE := 0.0
const METAL := 1.0
const DARK := 2.0
const DECK := 3.0
const PANEL := 4.0
const LAMP := 5.0
## Сигнальная краска маршрутов: та же пачка геометрии, не источник света.
const ROUTE_PAINT := 6.0
const CYCLE := 7.0
const CARRIER := 8.0
# Encoded only in the render copy. Kinds 10/11 already denote animated blades.
const RIGID_OFFSET := 16.0
var moving := false

static var _material: ShaderMaterial
static var _box_mesh: BoxMesh
static var _tube_mesh: CylinderMesh
static var _drum_mesh: CylinderMesh

var street_notes: Array = []
var human_traces: Array = []
var failed_hoists: Array = []
var ring_tracks: Array[Dictionary] = []
var exhausts: Array[Dictionary] = []
var street := {} # mesh id -> non-colliding instances in the floor’s WALK chunk
var boxes: Array = []
var tubes: Array = []
var drums: Array = []
## false — следующие детали без коллизии (провода, растяжки). Тонкие (< MIN_SOLID) и лампы — всегда без.
var collide := true
## Створки дверей квартир (отдельный MultiMesh "DoorLeaves") и описания дверей для DoorField.
var leaves: Array = []
var door_specs: Array = []
## Интерьерные модели PropLib: id -> [Transform3D мира].
var props: Dictionary = {}
## Рабочие места реальных NPC внутреннего слоя, без ссылок на меши и анимации.
var staff_sites: Dictionary = {}
## Лампы интерьеров: [позиция мира, цвет, радиус, энергия].
var lights: Array = []
## Декали: [имя файла без .png, Transform3D мира, Vector2 размер].
var decals: Array = []
const DECAL_DIR := "res://locations/assignment_hub/decals/"
static var _decal_mats: Dictionary = {}
## Подпакет геометрии интерьеров: слой INTERIOR_LAYER, солнце (cull_mask) его не освещает.
var inner_parts = null
const INTERIOR_LAYER := 2
const MIN_SOLID := 0.25
const PROP_RANGE := 110.0


# SurfaceKit заранее загружает все девять карт. Проверяем комплект до загрузки скрипта.
static func _has_finishes() -> bool:
	if not C.V6_MATERIALS:
		return false
	for id in ["finish", "tex_concrete", "nrm_concrete", "tex_panel", "nrm_panel",
			"tex_metal", "nrm_metal", "tex_deck", "nrm_deck"]:
		var path := "res://world/city/finish_v6/%s.png" % id
		if not ResourceLoader.exists(path):
			push_warning("Нет %s. Используются базовые материалы города." % path)
			return false
	return true


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.set_shader_parameter("aggregate", TEXTURE)
		if _has_finishes():
			load(FINISH_KIT).apply(_material)
		else:
			var root := "res://assets/materials/"
			for pair in [["concrete", "concrete_seamless"], ["panel", "wall_panel"], ["metal", "steel_rust"], ["deck", "deck_plate"]]:
				_material.set_shader_parameter("tex_" + pair[0], load(root + pair[1] + "/albedo.jpg"))
				_material.set_shader_parameter("nrm_" + pair[0], load(root + pair[1] + "/normal.jpg"))
		_box_mesh = BoxMesh.new()
		_box_mesh.size = Vector3.ONE
		_tube_mesh = CylinderMesh.new()
		_tube_mesh.top_radius = 0.5
		_tube_mesh.bottom_radius = 0.5
		_tube_mesh.height = 1.0
		_tube_mesh.radial_segments = 10
		_tube_mesh.rings = 0
		_drum_mesh = CylinderMesh.new()
		_drum_mesh.top_radius = 0.5
		_drum_mesh.bottom_radius = 0.5
		_drum_mesh.height = 1.0
		_drum_mesh.radial_segments = 28
		_drum_mesh.rings = 0
	return _material


## Register the outlet where its mesh is built. Flow is displacement in metres.
func exhaust(at:Vector3, flow:Vector3, seed_value:float, period:float, delay:float) -> void:
	if C.DISTRICT_EVENTS:
		exhausts.append({"at":at,"flow":flow,"seed":seed_value,"period":period,"delay":delay})


## Ось-выровненный бокс.
func box(center: Vector3, size: Vector3, color: Color, kind: float, windows: float = 0.0, lit: float = 0.0, phase: float = 0.0) -> void:
	boxes.append([Transform3D(Basis.from_scale(size), center), color, Color(kind, windows, lit, phase), collide])


## Бокс от a до b (по оси отрезка), сечение width x depth (depth — по вертикали).
func beam(a: Vector3, b: Vector3, width: float, depth: float, color: Color, kind: float) -> void:
	var d := b - a
	if d.length_squared() < 0.01:
		return
	var up := Vector3.RIGHT if absf(d.normalized().y) > 0.99 else Vector3.UP
	var basis := Basis.looking_at(d.normalized(), up, true)
	boxes.append([Transform3D(basis * Basis.from_scale(Vector3(width, depth, d.length())), (a + b) * 0.5), color, Color(kind, 0, 0, 0), collide])


## Бокс по трансформу (поворот + центр), размер size.
func beam_xf(xf: Transform3D, size: Vector3, color: Color, kind: float) -> void:
	boxes.append([Transform3D(xf.basis * Basis.from_scale(size), xf.origin), color, Color(kind, 0, 0, 0), collide])


func tube(a: Vector3, b: Vector3, radius: float, color: Color, kind: float = METAL, min_length_sq := 0.01) -> void:
	var d := b - a
	if d.length_squared() < min_length_sq:
		return
	var basis := Basis(Quaternion(Vector3.UP, d.normalized()))
	tubes.append([Transform3D(basis * Basis.from_scale(Vector3(radius * 2.0, d.length(), radius * 2.0)), (a + b) * 0.5), color, Color(kind, 0, 0, 0), collide])


## Вертикальный крупный цилиндр (низ в base).
func drum(base: Vector3, radius: float, height: float, color: Color, kind: float, windows: float = 0.0) -> void:
	drums.append([Transform3D(Basis.from_scale(Vector3(radius * 2.0, height, radius * 2.0)), base + Vector3.UP * height * 0.5), color, Color(kind, 0.0, 0.0, 0.4), collide])


## Детали, которым нужна коллизия: [Transform3D мир (с масштабом), 0 бокс / 1 цилиндр].
func solid_specs() -> Array:
	var out := []
	for set_i in 3:
		var arr: Array = [boxes, tubes, drums][set_i]
		for p in arr:
			if p.size() < 4 or not bool(p[3]) or int((p[2] as Color).r + 0.5) == int(LAMP):
				continue
			var xf: Transform3D = p[0]
			var s := xf.basis.get_scale()
			if minf(s.x, minf(s.y, s.z)) < MIN_SOLID:
				continue
			out.append([xf, 0 if set_i == 0 else 1])
	return out


func inner():
	if inner_parts == null:
		inner_parts = load("res://world/city/CityParts.gd").new()
	return inner_parts


## Дособрать мебель (props: id -> [xf]) под parent, когда модели загрузились. layer > 0 — слой интерьеров.
static func commit_props(parent: Node3D, props_in: Dictionary, origin: Vector3, layer: int) -> void:
	var p = load("res://world/city/CityParts.gd").new()
	p.props = props_in
	var before := parent.get_child_count()
	p.commit(parent, origin)
	if layer > 0:
		for i in range(before, parent.get_child_count()):
			set_layer(parent.get_child(i), layer)


static func _decal_mat(name: String) -> StandardMaterial3D:
	if not _decal_mats.has(name):
		var m := StandardMaterial3D.new()
		var tex := load(DECAL_DIR + name + ".png") as Texture2D
		m.albedo_texture = tex
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.3
		m.emission_enabled = true
		m.emission_texture = tex
		m.emission_energy_multiplier = 0.35 if not name.begins_with("sign_exit") else 1.2
		m.roughness = 0.9
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_decal_mats[name] = m
	return _decal_mats[name]


func prop_ids() -> Array:
	var out: Array = props.keys()
	if inner_parts != null:
		for id in inner_parts.props:
			if not out.has(id):
				out.append(id)
	return out


func has_props() -> bool:
	return not props.is_empty() or (inner_parts != null and not inner_parts.props.is_empty())


## Небольшие группы одной модели с отдельными границами; не держат ссылок на ресурсы.
func nearby_prop_sets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_prop_sets_into(out, 1)
	if inner_parts != null:
		inner_parts._prop_sets_into(out, INTERIOR_LAYER)
	return out


func _prop_sets_into(out: Array[Dictionary], layer: int) -> void:
	for id: String in props:
		var cells := {}
		for xf: Transform3D in props[id]:
			var p := xf.origin
			var cell := Vector3i(floori(p.x / 96.0), floori(p.y / 32.0), floori(p.z / 96.0))
			if not cells.has(cell):
				cells[cell] = [[], AABB(p, Vector3.ZERO)]
			var entry: Array = cells[cell]
			entry[0].append(xf)
			entry[1] = (entry[1] as AABB).expand(p)
		for entry: Array in cells.values():
			out.append({"id": id, "places": entry[0], "bounds": entry[1], "layer": layer})


static func set_layer(node: Node, layer: int) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = layer
	for c in node.get_children():
		set_layer(c, layer)


func prop(id: String, xf: Transform3D) -> void:
	if not props.has(id):
		props[id] = []
	props[id].append(xf)


func add_street(id: String, entries: Array) -> void:
	if entries.is_empty(): return
	if not street.has(id): street[id] = []
	street[id].append_array(entries)

func count() -> int:
	var n := boxes.size() + tubes.size() + drums.size()
	for batch: Array in street.values(): n += batch.size()
	for id in props:
		n += (props[id] as Array).size()
	if inner_parts != null:
		n += inner_parts.count()
	return n


## Создаёт узлы под parent. origin — начало координат parent в мире.
func commit(parent: Node3D, origin: Vector3, with_props := true, prepared_facades := 0) -> void:
	var mat := material()
	var rigid := moving or parent is AnimatableBody3D
	# Range checks use the MultiMesh centre. A WALK chunk spans 520 m,
	# so a single chunk-wide batch can vanish under the player's feet.
	for id: String in street:
		# Millimetre-thin labels and paper need a shorter range than their
		# supports, before their depth separation becomes sub-pixel.
		var small := id in ["scrap","tin","label","note"]
		var cell_size := 16.0 if small else 64.0
		var cells := {}
		for entry: Array in street[id]:
			var cell := Vector3i((draw_transform(entry).origin / cell_size).floor())
			if not cells.has(cell): cells[cell] = []
			cells[cell].append(entry)
		var mesh := StreetMeshes.mesh(id)
		for batch: Array in cells.values():
			var detail := _instance(batch, mesh, StreetMeshes.material(mat, rigid), origin)
			detail.name = "Street_" + id
			detail.visibility_range_end = 32.0 if small else 160.0
			detail.visibility_range_end_margin = 2.0 if small else 6.0
			parent.add_child(detail)
	StreetNotes.attach(parent,origin,street_notes)
	if not boxes.is_empty() and (prepared_facades & 1) == 0:
		parent.add_child(_instance(boxes, _box_mesh, mat, origin, rigid))
	if not tubes.is_empty() and (prepared_facades & 2) == 0:
		parent.add_child(_instance(tubes, _tube_mesh, mat, origin, rigid))
	if not drums.is_empty():
		parent.add_child(_instance(drums, _drum_mesh, mat, origin, rigid))
	if not leaves.is_empty():
		var lv := _instance(leaves, _box_mesh, mat, origin)
		lv.name = "DoorLeaves"
		lv.layers = INTERIOR_LAYER
		parent.add_child(lv)
	for dc in decals:
		var qm := QuadMesh.new()
		qm.size = dc[2]
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		mi.material_override = _decal_mat(String(dc[0]))
		var xf: Transform3D = dc[1]
		xf.origin -= origin
		mi.transform = xf
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 90.0
		parent.add_child(mi)
	for li in lights:
		var o := OmniLight3D.new()
		o.position = (li[0] as Vector3) - origin
		o.light_color = li[1]
		o.omni_range = float(li[2])
		o.light_energy = float(li[3])
		o.omni_attenuation = 1.2
		o.shadow_enabled = false
		o.distance_fade_enabled = true
		o.distance_fade_begin = 38.0
		o.distance_fade_length = 10.0
		parent.add_child(o)
	if inner_parts != null:
		var before := parent.get_child_count()
		inner_parts.commit(parent, origin, with_props)
		for i in range(before, parent.get_child_count()):
			set_layer(parent.get_child(i), INTERIOR_LAYER)
	if with_props and not props.is_empty():
		var Lib = load("res://world/city/PropLib.gd")
		for id: String in props:
			add_prop_batch(parent, id, props[id], origin, 1, Lib.meshes(id), PROP_RANGE)


static func add_prop_batch(parent: Node3D, id: String, xfs: Array, origin: Vector3, layer: int, meshes: Array, view_range := 0.0) -> void:
	for pair: Array in meshes:
		var mesh := pair[0] as Mesh
		if mesh == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xfs.size()
		for i in xfs.size():
			var xf: Transform3D = (xfs[i] as Transform3D) * (pair[1] as Transform3D)
			xf.origin -= origin
			mm.set_instance_transform(i, xf)
		var mi := MultiMeshInstance3D.new()
		mi.name = "Prop_" + id
		mi.multimesh = mm
		mi.layers = layer
		mi.visibility_range_end = view_range
		mi.visibility_range_end_margin = 10.0 if view_range > 0.0 else 0.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


## Group by lot and elevation. Full transformed bounds are still calculated by
## _instance; long spans don't force the surrounding decorative batches visible.
static func facade_cell(xf: Transform3D, origin: Vector3) -> Vector3i:
	const LONG_SQ := 315.0 * 315.0
	if maxf(xf.basis.x.length_squared(), maxf(xf.basis.y.length_squared(), xf.basis.z.length_squared())) > LONG_SQ:
		return Vector3i(0, -4, 0)
	var p := xf.origin - origin
	return Vector3i(clampi(floori(p.x / C.LOT + 0.5), 0, C.CHUNK_LOTS - 1),
		clampi(floori((p.y + C.TIER_STEP * 3) / (C.TIER_STEP * 9)), -2, 4),
		clampi(floori(p.z / C.LOT + 0.5), 0, C.CHUNK_LOTS - 1))

static func add_facade_batch(parent: Node3D, entries: Array, shape_kind: int, origin: Vector3, trim := false) -> void:
	var mat := material()
	var batch := _instance(entries, _box_mesh if shape_kind == 0 else _tube_mesh, mat, origin)
	if trim:
		# Godot measures range from the batch centre. Include the whole
		# bounding sphere so even the nearest edge stays detailed.
		batch.visibility_range_end = TRIM_RANGE + batch.multimesh.custom_aabb.size.length() * 0.5
		batch.visibility_range_end_margin = 12.0
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(batch)

## У коллизионного короба и облицовки может быть разный габарит.
## Трансформ 0 всегда остаётся физическим. Оба способа упаковки MultiMesh проходят здесь.
static func draw_transform(entry: Array) -> Transform3D:
	if entry.size() > 4 and entry[4] is Transform3D:
		return entry[4]
	return entry[0]

static func _instance(parts: Array, mesh: Mesh, mat: Material, origin: Vector3, rigid := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = parts.size()
	var unit := mesh.get_aabb()
	var bounds := AABB()
	for i in parts.size():
		var p: Array = parts[i]
		var xf := draw_transform(p)
		xf.origin -= origin
		mm.set_instance_transform(i, xf)
		mm.set_instance_color(i, p[1])
		var encoded: Color = p[2]
		if rigid: encoded.r += RIGID_OFFSET
		mm.set_instance_custom_data(i, encoded)
		var b := xf * unit
		# Предел поворота лопастей с учётом перекладки MultiMesh по высотным ячейкам.
		var info:Color=p[2]
		if info.r==10.0 or info.r==11.0:
			var offset:=Vector3(0,info.b,info.g) if info.r==10.0 else Vector3(info.g,info.b,0)
			var radius:=offset.length()+b.size.length()*0.5
			b=AABB(xf.origin+offset-Vector3.ONE*radius,Vector3.ONE*radius*2.0)
		bounds = b if i == 0 else bounds.merge(b)
	mm.custom_aabb = bounds
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	return node
