extends RefCounted
## Задача постройки одного чанка вне сцены. step() режет работу по участкам; commit — один кадр.

const C := preload("res://world/city/CityConfig.gd")
const P := preload("res://world/city/CityPlan.gd")
const B := preload("res://world/city/CityBuild.gd")
const Train := preload("res://world/events/FreightTrain.gd")
const ExchangeDrive := preload("res://world/events/ExchangeDrive.gd")
const Shuttle := preload("res://world/events/DispatchShuttle.gd")
const Trace := preload("res://world/events/HumanTrace.gd")
const Exhaust := preload("res://world/events/ExhaustField.gd")
const RingHoist := preload("res://world/events/RingHoist.gd")
const FaultHoist := preload("res://world/events/FaultHoist.gd")
const Rotor := preload("res://world/events/VentRotor.gd")
const Parts := preload("res://world/city/CityParts.gd")
const Envelope := preload("res://world/city/LandmarkSkin.gd")
const DC := preload("res://world/city/DetailCollision.gd")
const Slums := preload("res://world/city/CitySlums.gd")

enum Kind { MASS_FAR, MASS_NEAR, WALK }

var kind: int
var key: Vector3i          # (cx, band, cz); для массы band = 0
var node: Node3D
var _parts := Parts.new()
var _solids: Array = []
var _support: StaticBody3D
var _solid_cursor := 0
var _todo: Array = []      # [lot_key, tier]
var _origin: Vector3
## Детали near-массы по ячейкам DetailCollision.CELL: Vector3i -> [Array[Transform3D], Array[bool цилиндр], AABB].
var _cells: Dictionary = {}
var _cells_aabb := AABB()
var _bin_set := 0
var _bin_i := 0
var _skip_cursor := 0
var _skip: Dictionary = {}
## Large near facades used to share one box/tube bound for up to 3 km of height.
## Build smaller draw batches off-tree, in the SAME job budget as collision.
var _draw_kind := 0
var _draw_i := 0
var _draw_bins: Dictionary = {}
var _draw_keys: Array = []
var _draw_key := 0
var _draw_offset := 0
var _prepared_facades := 0
var _envelope: Envelope
var _lot_start := 0
var _mass_cursor: B.MassCursor
var _skin_faces := 0
var _assembly: Array[Callable] = []
var _assembly_cursor := 0

static var prof: Dictionary = {}  # детали, уже покрытые боксами _solids


var _dock: Dictionary

func _init(k: int, chunk: Vector3i, dock: Dictionary = {}) -> void:
	_dock = dock
	kind = k
	key = chunk
	var first := Vector2i(chunk.x, chunk.z) * C.CHUNK_LOTS
	_origin = Vector3(float(first.x) * C.LOT, 0.0, float(first.y) * C.LOT)
	node = Node3D.new()
	node.name = "%s_%d_%d_%d" % [["Far", "Near", "Walk"][k], chunk.x, chunk.y, chunk.z]
	node.position = _origin
	for dz in C.CHUNK_LOTS:
		for dx in C.CHUNK_LOTS:
			var lot := first + Vector2i(dx, dz)
			if kind == Kind.WALK and chunk.y == C.SLUM_BAND:
				for row in C.SLUM_ROWS:
					_todo.append([lot, 10000 + row])
			elif kind == Kind.WALK:
				for t in range(chunk.y * C.BAND_TIERS, (chunk.y + 1) * C.BAND_TIERS):
					if t >= C.TIER_MIN and t <= C.TIER_MAX:
						_todo.append([lot, t])
			else:
				# Сначала масса по ярусам, затем каждая грань отдельно.
				var l := P.lot(lot)
				if not l.is_empty():
					# LIFO. Run after mass and every face of this lot, before the next mass.
					if kind == Kind.MASS_FAR and l.get("colossus",false) and not l.has("giga"):
						_todo.append([lot, 0])
					for vi in range(1, l.vols.size() + 1):
						for side in 4:
							_todo.append([lot, vi * 4 + side])
				_todo.append([lot, -1])


## Работает до deadline (usec). true — готово к commit().
func step(deadline: int) -> bool:
	while not _todo.is_empty():
		var item: Array = _todo.pop_back()
		match kind:
			Kind.WALK:
				var tw := Time.get_ticks_usec()
				if int(item[1]) >= 10000:
					Slums.slums(_parts, _solids, item[0], int(item[1]) - 10000, _dock)
				else:
					B.walk(_parts, _solids, node, item[0], item[1], _dock)
				prof["walk"] = float(prof.get("walk", 0.0)) + float(Time.get_ticks_usec() - tw) / 1000.0
			_:
				var part: int = item[1]
				if part < 0:
					var tp := Time.get_ticks_usec()
					if _mass_cursor == null:
						_lot_start = _parts.boxes.size()
						_mass_cursor = B.MassCursor.new()
					var done := B.mass_until(_parts, _solids, item[0], kind == Kind.MASS_NEAR, _mass_cursor, deadline)
					var kk := "mass_near" if kind == Kind.MASS_NEAR else "mass_far"
					prof[kk] = float(prof.get(kk, 0.0)) + float(Time.get_ticks_usec() - tp) / 1000.0
					if not done:
						_todo.append(item)
						return false
					_mass_cursor = null
				elif part == 0:
					if _envelope == null:
						_envelope = Envelope.new(_parts, _lot_start)
					if not _envelope.step(deadline) or not _envelope.upload(node, Parts.material(), _origin, deadline, 1024):
						_todo.append(item)
						return false
					_skin_faces += _envelope.faces.size()
					_envelope = null
				else:
					B.face(_parts, item[0], part / 4, part % 4, kind == Kind.MASS_NEAR)
		if Time.get_ticks_usec() >= deadline:
			break
	if not _todo.is_empty():
		return false
	return _step_physics(deadline) and _step_facades(deadline) and _step_solids(deadline) and _step_assembly(deadline)


# A heavy chunk can have over 1,800 shapes. Assemble within the frame budget
# off-tree, after detail binning (which can append to _solids). Discarding the
# unfinished chunk frees its partially built body too. Installation stays atomic.
func _step_solids(deadline: int) -> bool:
	while _solid_cursor < _solids.size():
		if Time.get_ticks_usec() >= deadline: return false
		if _support == null:
			_support = StaticBody3D.new()
			node.add_child(_support)
		var end := mini(_solid_cursor + 64, _solids.size())
		B.append_solids(_support, _solids, _origin, _solid_cursor, end)
		_solid_cursor = end
	return Time.get_ticks_usec() < deadline


## Раскладка деталей near-массы по ячейкам (коллизию строит DetailCollision рядом с курьером).
func _step_physics(deadline: int) -> bool:
	if kind != Kind.MASS_NEAR:
		return true
	# Freeze the input length before binning appends any oversized details.
	if _bin_set == 0 and _bin_i == 0:
		while _skip_cursor < _solids.size():
			if (_skip_cursor & 127) == 0 and Time.get_ticks_usec() >= deadline:
				return false
			var s: Array = _solids[_skip_cursor]
			_skip[_key_of((s[1] as Transform3D).origin, s[0])] = true
			_skip_cursor += 1
	var sets: Array = [_parts.boxes, _parts.tubes, _parts.drums]
	var unit := AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	while _bin_set < 3:
		var arr: Array = sets[_bin_set]
		while _bin_i < arr.size():
			# Non-solid windows, lamps and clamps also consume the generation budget.
			if (_bin_i & 127) == 0 and Time.get_ticks_usec() >= deadline:
				return false
			var p: Array = arr[_bin_i]
			_bin_i += 1
			if p.size() < 4 or not bool(p[3]) or int((p[2] as Color).r + 0.5) == int(Parts.LAMP):
				continue
			var xf: Transform3D = p[0]
			var sc := xf.basis.get_scale()
			if minf(sc.x, minf(sc.y, sc.z)) < Parts.MIN_SOLID:
				continue
			if _bin_set == 0 and _skip.has(_key_of(xf.origin, sc)):
				continue
			if maxf(sc.x, maxf(sc.y, sc.z)) > DC.CELL:
				_solids.append([sc, Transform3D(xf.basis.orthonormalized(), xf.origin), _bin_set > 0])
				continue
			var ab: AABB = xf * unit
			var ck := Vector3i((xf.origin / DC.CELL).floor())
			var c: Array = _cells.get(ck, [])
			if c.is_empty():
				c = [[], [], ab]
				_cells[ck] = c
			(c[0] as Array).append(xf)
			(c[1] as Array).append(_bin_set > 0)
			c[2] = (c[2] as AABB).merge(ab)
			_cells_aabb = ab if _cells_aabb.size == Vector3.ZERO else _cells_aabb.merge(ab)
		_bin_set += 1
		_bin_i = 0
	return true


func _step_facades(deadline: int) -> bool:
	if kind == Kind.WALK: return true
	while _draw_kind < 2:
		var entries := _parts.boxes if _draw_kind == 0 else _parts.tubes
		var threshold := Parts.FACADE_BOX_MIN if _draw_kind == 0 else Parts.FACADE_TUBE_MIN
		if kind == Kind.MASS_FAR or entries.size() < threshold:
			# Keep sparse chunks compact. Upload them here too, before
			# finish() and the scene swap, under the same deadline.
			if not entries.is_empty():
				_draw_bins[Vector3i.ZERO] = entries
			_draw_i = entries.size()
		while _draw_i < entries.size():
			if (_draw_i & 127) == 0 and Time.get_ticks_usec() >= deadline: return false
			var entry: Array = entries[_draw_i]
			var cell := Parts.facade_cell(Parts.draw_transform(entry), _origin)
			# The second set of lot columns holds only small plant fixtures.
			if entry.size() > 4 and entry[4] is StringName and entry[4] == Parts.PLANT_TRIM:
				cell.x += C.CHUNK_LOTS
			if not _draw_bins.has(cell): _draw_bins[cell] = []
			(_draw_bins[cell] as Array).append(entry)
			_draw_i += 1
		if _draw_keys.is_empty(): _draw_keys = _draw_bins.keys()
		while _draw_key < _draw_keys.size():
			if Time.get_ticks_usec() >= deadline: return false
			var cell: Vector3i = _draw_keys[_draw_key]
			var group: Array = _draw_bins[cell]
			# Bound the indivisible RenderingServer upload even for a very dense lot.
			var limit := 4096 if kind == Kind.MASS_FAR else 2048
			var end := mini(_draw_offset + limit, group.size())
			var piece := group if _draw_offset == 0 and end == group.size() else group.slice(_draw_offset, end)
			Parts.add_facade_batch(node, piece, _draw_kind, _origin, cell.x >= C.CHUNK_LOTS)
			_draw_offset = end
			if end == group.size():
				_draw_key += 1
				_draw_offset = 0
		_prepared_facades |= 1 << _draw_kind
		_draw_kind += 1
		_draw_i = 0
		_draw_key = 0
		_draw_keys.clear()
		_draw_bins.clear()
	return true

static func _key_of(origin: Vector3, size: Vector3) -> Vector3i:
	return Vector3i((origin * 10.0 + size * 1000.0).round())


# Street meshes, fans and switching gear have cold creation costs. Build
# them off-tree, yielding between independent items. Preserve child order.
func _queue_assembly() -> void:
	for id: String in _parts.street:
		_assembly.append(Parts.StreetMeshes.mesh.bind(id))
	_assembly.append(_parts.commit.bind(node, _origin, false, _prepared_facades))
	for site: Dictionary in _parts.human_traces:
		_assembly.append(Trace.attach.bind(node, _origin, site))
	if not _parts.exhausts.is_empty():
		_assembly.append(Exhaust.attach.bind(node, _origin, _parts.exhausts))
	for track in _parts.ring_tracks:
		_assembly.append(RingHoist.attach.bind(node, _origin, track, kind == Kind.MASS_NEAR))
	for site: Dictionary in _parts.failed_hoists:
		_assembly.append(FaultHoist.attach.bind(node, _origin, site))
	for link: Dictionary in node.get_meta(&"fan_links", []):
		_assembly.append(Rotor.attach.bind(node, _origin, link))
	if _support != null:
		_assembly.append(node.move_child.bind(_support, -1))
	for site: Dictionary in node.get_meta(&"exchange_sites", []):
		_assembly.append(ExchangeDrive.attach.bind(node, _origin, site))
	for route: Dictionary in node.get_meta(&"dispatch_routes", []):
		_assembly.append(_add_shuttle.bind(node, _origin, route))


static func _add_shuttle(parent: Node3D, origin: Vector3, route: Dictionary) -> void:
	var shuttle := Shuttle.new()
	shuttle.configure(route, origin)
	parent.add_child(shuttle)


func _step_assembly(deadline: int) -> bool:
	var start := Time.get_ticks_usec()
	if _assembly.is_empty(): _queue_assembly()
	while _assembly_cursor < _assembly.size() and Time.get_ticks_usec() < deadline:
		_assembly[_assembly_cursor].call()
		_assembly_cursor += 1
	prof["commit"] = float(prof.get("commit", 0.0)) + float(Time.get_ticks_usec() - start) / 1000.0
	return _assembly_cursor == _assembly.size() and Time.get_ticks_usec() < deadline


## All nodes are built. Publish metadata once, immediately before installation.
func finish() -> Node3D:
	# Лифты строятся в мировых координатах под node — перевести в локальные.
	for child in node.get_children():
		if child is Node3D and (String(child.name).begins_with("Lift_") or String(child.name).begins_with("Interior_") or String(child.name).begins_with("Postal_") or String(child.name).begins_with("HomeDoor_")):
			(child as Node3D).position -= _origin
	node.set_meta("parts", _parts.count() + _skin_faces)
	if _parts.has_props():
		var groups := _parts.nearby_prop_sets()
		node.set_meta(&"near_prop_sets", groups)
		if _parts.inner_parts != null and not _parts.inner_parts.staff_sites.is_empty():
			var sites: Array[Dictionary] = []
			for site: Dictionary in _parts.inner_parts.staff_sites.values():
				# Remember the precise draw group: the same prop can be in several rooms.
				var target: Transform3D = site.fixture
				for i in groups.size():
					if groups[i].id != site.support or int(groups[i].layer) != Parts.INTERIOR_LAYER:
						continue
					if (groups[i].places as Array).any(func(xf: Transform3D) -> bool: return xf.origin.is_equal_approx(target.origin)):
						site["prop_index"] = i
						sites.append(site)
						break
			node.set_meta(&"interior_staff_sites", sites)
	if not _parts.door_specs.is_empty():
		var ab := AABB((_parts.door_specs[0][0] as Transform3D).origin, Vector3.ZERO)
		for sp in _parts.door_specs:
			ab = ab.expand((sp[0] as Transform3D).origin)
		node.set_meta("home_doors", _parts.door_specs)
		node.set_meta("home_doors_aabb", ab)
	if not _cells.is_empty():
		node.set_meta("detail_cells", _cells)
		node.set_meta("detail_aabb", _cells_aabb)
	return node


func discard() -> void:
	if is_instance_valid(node):
		node.free()
