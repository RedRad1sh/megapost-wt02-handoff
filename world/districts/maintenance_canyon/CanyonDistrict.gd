extends Node3D
## Maintenance canyon embedded in the streamed MainGame world.
## The canyon replaces one macro column between backbone columns X = 4*COLUMN and 4*COLUMN + 4.
## Cells and macroblocks inside the reservation are never built by WorldStreamer; backbone X-edges
## that would cut through the canyon walls are dropped. At TIER the two outer rows get a crossing
## deck with spurs into the level-0 galleries, so the canyon is reachable from the backbone.
## Far away the canyon is a cheap per-section wall shell; near the player real sections are built
## in small budgeted steps (a full section costs 10-20 ms if built at once).

const Canyon := preload("res://world/districts/maintenance_canyon/PostalCanyon.gd")
const Geo := preload("res://world/districts/maintenance_canyon/CanyonGeometry.gd")
const Grid := preload("res://world/gen/WorldGrid.gd")

const COLUMN := 2      # canyon between backbone columns x = 8 and x = 12 (cells 9..11)
const ROW := 0         # first backbone row; canyon runs to ROW + 4
const TIER := 0        # backbone tier (cell y) whose deck meets gallery level 0
const SECTIONS := 7    # 7 * 48 m = 336 m, leaving 24 m to each backbone row
const MOUTH_GAP := 24.0
const STREAM_RADIUS := 210.0
const UNLOAD_RADIUS := 270.0
const DECK_W := 4.0
# Same as CellBuilder.PLATFORM_HALF / WELL_HALF (not preloaded: CellBuilder preloads this script).
const PLATFORM_HALF := 11.0
const WELL_HALF := 5.0
const NONE := -2147483648

var _seed := Grid.WORLD_SEED
var _proxies: Dictionary = {}   # index -> MultiMeshInstance3D (render-only wall shell)
var _sections: Dictionary = {}  # index -> Node3D
var _job: SectionJob
var _job_index := NONE


# ---------------------------------------------------------------- reservation (static)

static func origin() -> Vector3:
	return Vector3((4 * COLUMN + 2) * Grid.CELL_SIZE.x, TIER * Grid.CELL_SIZE.y, 4 * ROW * Grid.CELL_SIZE.z + MOUTH_GAP)


static func pose() -> Transform3D:
	return Transform3D(Basis.IDENTITY, origin())


static func world_bounds() -> AABB:
	var first := Canyon.bounds(0)
	var last := Canyon.bounds(SECTIONS - 1)
	return pose() * first.merge(last)


static func _reserved_y() -> Vector2i:
	var box := world_bounds()
	return Vector2i(floori(box.position.y / Grid.CELL_SIZE.y) - 1, ceili(box.end.y / Grid.CELL_SIZE.y))


static func reserves_cell(cell: Vector3i) -> bool:
	if cell.x < 4 * COLUMN + 1 or cell.x > 4 * COLUMN + 3:
		return false
	if cell.z < 4 * ROW or cell.z > 4 * ROW + 16:
		return false
	var span := _reserved_y()
	return cell.y >= span.x and cell.y <= span.y


static func reserves_macro(m: Vector3i) -> bool:
	if m.x != COLUMN or m.z < ROW or m.z > ROW + 3:
		return false
	var span := _reserved_y()
	var low := m.y * Grid.MACRO_SIZE.y
	return low + Grid.MACRO_SIZE.y - 1 >= span.x and low <= span.y


## Backbone X-edges across the canyon column: rows inside the canyon are cut at every reserved tier;
## the two outer rows only at TIER, where the crossing deck replaces them.
static func blocks_edge(a: Vector3i, b: Vector3i) -> bool:
	if a.z != b.z or a.y != b.y or a.x == b.x:
		return false
	if mini(a.x, b.x) != 4 * COLUMN or maxi(a.x, b.x) != 4 * COLUMN + 4:
		return false
	if a.z < 4 * ROW or a.z > 4 * ROW + 16:
		return false
	if a.z == 4 * ROW or a.z == 4 * ROW + 16:
		return a.y == TIER
	var span := _reserved_y()
	return a.y >= span.x and a.y <= span.y


# ---------------------------------------------------------------- runtime

func _ready() -> void:
	name = "MaintenanceCanyon"
	for i in SECTIONS:
		_proxies[i] = _build_proxy(i)
	_build_connectors()


func section_count() -> int:
	return _sections.size()


func has_section(index: int) -> bool:
	return _sections.has(index)


func pending() -> bool:
	return _job != null


## True when every section near `focus` is built and nothing far away is still loaded.
func is_settled_at(focus: Vector3) -> bool:
	if _job != null or _next_wanted(focus) != NONE:
		return false
	for index: int in _sections.keys():
		if _distance(index, focus) > UNLOAD_RADIUS:
			return false
	return true


## Streams sections around `focus`. Work is bounded by `deadline` (usec); returns true when idle.
func step(focus: Vector3, deadline: int) -> bool:
	for index: int in _sections.keys():
		if _distance(index, focus) > UNLOAD_RADIUS:
			_unload(index)
	if _job != null and _distance(_job_index, focus) > UNLOAD_RADIUS:
		_job.abort()
		_job = null
		_job_index = NONE
	if _job == null:
		_job_index = _next_wanted(focus)
		if _job_index == NONE:
			return true
		_job = SectionJob.new(self, _seed, _job_index, pose())
	if _job.step(deadline):
		_finish_job()
	return _job == null and _next_wanted(focus) == NONE


## Teleports/recovery: the section under `focus` must have collision right now.
func ensure_at(focus: Vector3) -> void:
	var local := pose().affine_inverse() * focus
	var index := floori(local.z / Canyon.LENGTH)
	if index < 0 or index >= SECTIONS or absf(local.x) > 36.0 or _sections.has(index):
		return
	if _job == null or _job_index != index:
		if _job != null:
			_job.abort()
		_job = SectionJob.new(self, _seed, index, pose())
		_job_index = index
	while not _job.step(Time.get_ticks_usec() + 1000000):
		pass
	_finish_job()


func _finish_job() -> void:
	_sections[_job_index] = _job.node
	_job.node.show()
	(_proxies[_job_index] as Node3D).hide()
	_job = null
	_job_index = NONE


func _unload(index: int) -> void:
	var node: Node3D = _sections[index]
	_sections.erase(index)
	(_proxies[index] as Node3D).show()
	if is_instance_valid(node):
		node.queue_free()


func _next_wanted(focus: Vector3) -> int:
	var best := NONE
	var best_d := INF
	for i in SECTIONS:
		if _sections.has(i):
			continue
		var d := _distance(i, focus)
		if d < STREAM_RADIUS and d < best_d:
			best = i
			best_d = d
	return best


func _distance(index: int, focus: Vector3) -> float:
	var box := pose() * Canyon.bounds(index)
	return focus.distance_to(focus.clamp(box.position, box.end))


func _build_proxy(index: int) -> Node3D:
	var geo := Geo.new()
	var mid_y := (Canyon.TOP + Canyon.BOTTOM) * 0.5
	for side: float in Canyon.SIDES:
		geo.box(Vector3(side * 24.6, mid_y, Canyon.LENGTH * 0.5), Vector3(19.2, Canyon.TOP - Canyon.BOTTOM, Canyon.LENGTH), Canyon.CONCRETE)
	var holder := Node3D.new()
	holder.name = "Shell_%d" % index
	holder.transform = pose() * Transform3D(Basis.IDENTITY, Vector3(0, 0, index * Canyon.LENGTH))
	add_child(holder)
	geo.commit(holder, false)
	return holder


## Crossing deck at both outer backbone rows (TIER) with spurs into the level-0 galleries.
func _build_connectors() -> void:
	var geo := Geo.new()
	var y := TIER * Grid.CELL_SIZE.y
	var cx := origin().x
	var lanes: Array[float] = [cx - Canyon.LANE, cx + Canyon.LANE]
	for end in 2:
		var row := 4 * ROW + 16 * end
		var row_z := row * Grid.CELL_SIZE.z
		# The deck overlaps each station slab by 1 m whatever the district's slab size.
		var x0 := 4 * COLUMN * Grid.CELL_SIZE.x + _platform_half(Vector3i(4 * COLUMN, TIER, row)) - 1.0
		var x1 := (4 * COLUMN + 4) * Grid.CELL_SIZE.x - _platform_half(Vector3i(4 * COLUMN + 4, TIER, row)) + 1.0
		var toward := 1.0 if end == 0 else -1.0
		var mouth := origin().z + (0.0 if end == 0 else SECTIONS * Canyon.LENGTH)
		_deck(geo, Vector3((x0 + x1) * 0.5, y, row_z), Vector3(x1 - x0, 0.8, DECK_W))
		# Outer rail is continuous; the canyon-side rail opens at both spurs.
		var outer := row_z - toward * DECK_W * 0.5
		var inner := row_z + toward * DECK_W * 0.5
		Canyon._rail(geo, Vector3(x0 + 1.0, y, outer), Vector3(x1 - 1.0, y, outer), 0.96, 30)
		var cursor := x0 + 1.0
		for lane in lanes:
			Canyon._rail(geo, Vector3(cursor, y, inner), Vector3(lane - Canyon.WALK_W * 0.5, y, inner), 0.96, 6)
			cursor = lane + Canyon.WALK_W * 0.5
		Canyon._rail(geo, Vector3(cursor, y, inner), Vector3(x1 - 1.0, y, inner), 0.96, 6)
		for lane in lanes:
			var z_a := inner
			var z_b := mouth + toward * 0.5
			_deck(geo, Vector3(lane, y, (z_a + z_b) * 0.5), Vector3(Canyon.WALK_W, 0.8, absf(z_b - z_a)))
			for side: float in Canyon.SIDES:
				var rail_x := lane + side * Canyon.WALK_W * 0.5
				Canyon._rail(geo, Vector3(rail_x, y, z_a), Vector3(rail_x, y, z_b - toward * 0.6), 0.96, 8)
			geo.box(Vector3(lane, y + 3.1, mouth - toward * 2.0), Vector3(Canyon.WALK_W, 0.18, 0.5), Canyon.LIGHT, Basis.IDENTITY, false, 1.0, 0.42)
	var holder := Node3D.new()
	holder.name = "Connectors"
	add_child(holder)
	geo.commit(holder, true)


static func _platform_half(node: Vector3i) -> float:
	return WELL_HALF if Grid.district(node) == Grid.DISTRICT_WELL else PLATFORM_HALF


static func _deck(geo: Geo, top_center: Vector3, size: Vector3) -> void:
	var center := top_center - Vector3.UP * (size.y * 0.5)
	geo.box(center, size, Canyon.PANEL)
	geo.collider(center, size + Vector3(0.05, 0.0, 0.05))


# ---------------------------------------------------------------- incremental section build

## Same geometry as PostalCanyon.build_section(), split into small stages.
class SectionJob extends RefCounted:
	const CanyonScript := preload("res://world/districts/maintenance_canyon/PostalCanyon.gd")
	const GeoScript := preload("res://world/districts/maintenance_canyon/CanyonGeometry.gd")
	const COLLIDERS_PER_STAGE := 48
	var node: Node3D
	var _geo
	var _design: Dictionary
	var _stages: Array[Callable] = []
	var _cursor := 0
	var _body: StaticBody3D

	func _init(parent: Node3D, seed_value: int, index: int, district_pose: Transform3D) -> void:
		node = Node3D.new()
		node.name = "MaintenanceCanyon_%d" % index
		node.transform = district_pose * Transform3D(Basis.IDENTITY, Vector3(0, 0, index * CanyonScript.LENGTH))
		node.visible = false
		parent.add_child(node)
		_design = CanyonScript.plan(seed_value, index)
		_geo = GeoScript.new()
		for bank: Dictionary in _design.walls:
			_stages.append(CanyonScript._wall.bind(_geo, bank))
		for bridge: Dictionary in _design.bridges:
			_stages.append(CanyonScript._bridge.bind(_geo, bridge))
		for stair: Dictionary in _design.stairs:
			_stages.append(CanyonScript._stair.bind(_geo, stair))
		_stages.append(CanyonScript._deep_services.bind(_geo, index))
		for tier in CanyonScript.LEVELS.size():
			for side: float in CanyonScript.SIDES:
				_stages.append(CanyonScript._gallery.bind(_geo, side, tier, _design))
		_stages.append(_sockets)
		_stages.append(_commit_visual)

	func step(deadline: int) -> bool:
		while _cursor < _stages.size():
			_stages[_cursor].call()
			_cursor += 1
			if Time.get_ticks_usec() >= deadline:
				break
		return _cursor >= _stages.size()

	func abort() -> void:
		if is_instance_valid(node):
			node.queue_free()

	func _sockets() -> void:
		for tier in CanyonScript.LEVELS.size():
			for side: float in CanyonScript.SIDES:
				var bank_name := "L" if side < 0.0 else "R"
				for end in ["Near", "Far"]:
					var key := "%s_%s_%d" % [end, bank_name, tier]
					var direction := Vector3.FORWARD if end == "Near" else Vector3.BACK
					var z := 0.0 if end == "Near" else CanyonScript.LENGTH
					CanyonScript._marker(node, key, Vector3(side * CanyonScript.LANE, CanyonScript.LEVELS[tier], z), direction)
		CanyonScript._marker(node, "Spawn", Vector3(-CanyonScript.LANE, 0.055, 10.30), Vector3.BACK)

	func _commit_visual() -> void:
		GeoScript._resources()
		GeoScript._batch(node, "ConcreteAndSteel", GeoScript._box_mesh, _geo._boxes)
		GeoScript._batch(node, "DuctsAndCables", GeoScript._pipe_mesh, _geo._pipes)
		_body = StaticBody3D.new()
		_body.name = "DistrictCollision"
		node.add_child(_body)
		for start in range(0, _geo._colliders.size(), COLLIDERS_PER_STAGE):
			_stages.append(_collide.bind(start))

	func _collide(start: int) -> void:
		var stop := mini(start + COLLIDERS_PER_STAGE, _geo._colliders.size())
		for i in range(start, stop):
			var spec: Array = _geo._colliders[i]
			var shape := CollisionShape3D.new()
			var box_shape := BoxShape3D.new()
			box_shape.size = spec[1]
			shape.shape = box_shape
			shape.transform = spec[0]
			_body.add_child(shape)
