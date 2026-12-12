## LEGACY: копия старого WorldStreamer (без каньона) только для A/B-сравнения в probe_stream_flicker.gd.
extends Node3D
## 3D-стриминг ячеек WorldGrid вокруг игрока + макроблочный архитектурный слой
## (мегафасады Almeida на стенах колодцев И на гранях районных корпусов + дальний горизонт мегабашен).
##
## Инварианты:
## * Нужное множество = ячейки в окне ±H_RADIUS по X/Z и ±V_RADIUS по Y вокруг игрока, плюс
##   владелец «коробки» каждой из них (snap_backbone) — он строит пролёты и шахту, проходящие через
##   ячейку. Без владельца игрок посреди 96-метрового пролёта стоял бы над пустотой.
## * Строится не больше CELLS_PER_FRAME ячеек за кадр, ближние первыми; выгрузка — по окну
##   PRUNE_RADIUS (гистерезис). Защищённые ячейки (дом, назначение, приёмные ячейки) и их владельцы
##   не выгружаются.
## * Генерация — чистая функция координат (CellBuilder/MegaFacade), повторная постройка даёт ту же
##   геометрию; signature() это проверяет.

const _Grid := preload("res://world/gen/WorldGrid.gd")
const _Builder := preload("res://world/gen/CellBuilder.gd")
const _ResidentialLayout := preload("res://world/gen/ResidentialLayout.gd")
const _Facade := preload("res://world/gen/MegaFacade.gd")
const _FacadeDetail := preload("res://world/gen/FacadeDetailKit.gd")

const _UniqueLOD := preload("res://world/gen/UniqueHorizonLOD.gd")
const _Mats := preload("res://world/WorldMaterials.gd")
const _Batch := preload("res://core/WorldBatch.gd")
const _Fixtures := preload("res://world/gen/PostalFixtureKit.gd")

const H_RADIUS := 3
const V_RADIUS := 2
const PRUNE_RADIUS := 4
const CELLS_PER_FRAME := 2
const STREAM_BUDGET_USEC := 12000
const RETIRE_BUDGET_USEC := 2500
const RETIRE_ROOTS_PER_FRAME := 16
const MACRO_RADIUS := 2
const MACRO_PRUNE_RADIUS := 2
const MACROS_PER_FRAME := 1
const MACRO_PROXY_RADIUS := 1
const LOOK_AHEAD_SECONDS := 3.0
const LOOK_AHEAD_MAX_M := 36.0
const VIEW_REPLAN_DOT := 0.965
const VIEW_PRIORITY_WEIGHT := 1800.0
const STARTUP_DETAIL_CELLS := 24
const SKYLINE_STARTUP_CAP_USEC := 8000000
const STARTUP_DETAIL_RADIUS := 52.0
const DETAIL_RADIUS := 48.0
const DETAIL_RELEASE_RADIUS := 54.0
const DENSE_CITY_Y := -16.0
const ARCHITECTURE_SLICE_USEC := 2500
const COVERAGE_SLICE_USEC := 2500
const SAFE_LIFT := 1.2
const HOME_CELL := Vector3i.ZERO

const SILHOUETTES := [
	{"path": "res://assets/models/abyss/giga_station_block.glb", "scale": 1.15, "tint": Color(0.42, 0.48, 0.55)},
	{"path": "res://assets/models/abyss/abyss_pillar.glb", "scale": 1.05, "tint": Color(0.40, 0.46, 0.53)},
	{"path": "res://assets/models/abyss/flared_megapillar.glb", "scale": 1.25, "tint": Color(0.44, 0.50, 0.57)},
]

@export var player: Node3D
@export var world_environment: WorldEnvironment
@export var directional_light: DirectionalLight3D
@export var vertical_capture_enabled := false

## Vector3i -> {"node", "stats", "ladders", "elevators"}
var built_cells: Dictionary = {}
## Vector3i (макроблок) -> Node3D
var built_macros: Dictionary = {}
var protected_cells: Dictionary = {}
var stream_ready: bool = false
var high_gpu_mode: bool = false
var low_graphics: bool = true
var _unique_root: Node3D
var _canyon: Node3D
var _world_ms: float = 0.0
var _queue_work_ms: float = 0.0
var _slowest_work_ms: float = 0.0

var _delivery_cell: Vector3i = HOME_CELL
var _has_delivery: bool = false
var _center: Vector3i = Vector3i.ZERO
var _queue: Array[Vector3i] = []
var _needs_refresh: bool = false
var _macro_queue: Array[Vector3i] = []
## Отложенные стены мегафасадов: [node, holder, seed, span]; не больше одной за кадр.
var _wall_queue: Array = []
var _macro_shell_job: _Batch.MeshCommit
var _macro_shell_root: Node3D
var _macro_shell_cell: Vector3i
var _macro_shell_detail: bool
var _cells_root: Node3D
var _coverage_root: Node3D
var _coverage: Dictionary = {} # null is intentional air in the world grammar
var _coverage_queue: Array[Vector3i] = []
var _startup_cover_total := 0
var _macros_root: Node3D
var _macro_proxies: Dictionary = {}
var _horizon_root: Node3D
var _last_spectator_mode := false
var _load_total := 0
var _initial_stream_complete := false
var _detail_position := Vector3(INF, INF, INF)
var _detail_low := true
var _detail_forecast := Vector3(INF, INF, INF)
var _look_ahead := Vector3.ZERO
var _priority_forecast := Vector3(INF, INF, INF)
var _view_forward := Vector3(0.0, 0.0, -1.0)
var _startup_pending := false
var _resume_player_physics := false
var _resume_player_input := false
var _startup_loads: Array[String] = []
var _startup_assets: Array[Resource] = []
var _startup_detail_built := 0
var _skyline_wait_start_usec := 0
var _facade_loads: Array[String] = []
var _facade_assets: Array[Resource] = []
var _cell_job: _Builder.CellJob
var _job_cell: Vector3i
var _horizon_pending := false
var _horizon_job: _Batch.MeshCommit
var _landmark_job: _UniqueLOD.HorizonJob
var _horizon_tick := 0
var _retire_cells: Array[Vector3i] = []
var _retire_macros: Array[Vector3i] = []


func _ready() -> void:
	add_to_group("world_streamer")
	add_to_group("dynamic_lights")
	add_to_group("chunk_manager")
	_cells_root = Node3D.new()
	_cells_root.name = "Cells"
	add_child(_cells_root)
	_coverage_root = Node3D.new()
	_coverage_root.name = "BaseCoverage"
	add_child(_coverage_root)
	_macros_root = Node3D.new()
	_macros_root.name = "Macroblocks"
	add_child(_macros_root)
	_unique_root = Node3D.new()
	_unique_root.name = "UniqueMegastructures"
	add_child(_unique_root)
	_horizon_pending = true
	_landmark_job = _UniqueLOD.HorizonJob.new(_unique_root, false, [], 250.0)
	protected_cells[HOME_CELL] = true
	call_deferred("_initialise_stream")


func _initialise_stream() -> void:
	load("res://core/GraphicsProfile.gd").apply("low" if low_graphics else "high", get_tree())
	if player == null:
		player = get_tree().get_first_node_in_group("player_courier") as Node3D
	_center = cell_for_position(player.global_position) if player else HOME_CELL
	if player != null:
		_resume_player_physics = player.is_physics_processing()
		_resume_player_input = player.is_processing_unhandled_input()
		player.set_physics_process(false)
		player.set_process_unhandled_input(false)
	var paths: Array[String] = [_Fixtures.MODEL_LUMINAIRE, _Builder.MODEL_STRUT, _Builder.MODEL_BOOTH, _Builder.MODEL_RIB]
	for role in ["concrete_seamless", "steel_dark", "steel_structural", "deck_plate", "wall_board", "girder_sooty", "corrugated_dark", "floor_dark", "grating", "corrugated_rust", "steel_rust", "floor_damp", "macro_grunge"]:
		for file_name in ["albedo.jpg", "normal.jpg", "rough.jpg", "metal.jpg", "ao.jpg"]:
			paths.append(_Mats.ROOT + role + "/" + file_name)
	for path in paths:
		if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
			_startup_loads.append(path)
	_startup_pending = true
	_refresh_queues()
	_startup_cover_total = _coverage_queue.size()


func _startup_assets_ready() -> bool:
	_poll_asset_loads(_startup_loads, _startup_assets)
	return _startup_loads.is_empty()


func _poll_asset_loads(paths: Array[String], retained: Array[Resource]) -> void:
	for i in range(paths.size() - 1, -1, -1):
		var path := paths[i]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		# Consume completed requests; keep resources alive until the spawn cell uses them.
		if status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			var resource := ResourceLoader.load_threaded_get(path)
			if resource != null:
				retained.append(resource)
		paths.remove_at(i)


func loading_snapshot() -> Dictionary:
	if not stream_ready:
		var left := _coverage_queue.size() + 1
		var total := maxi(1, _startup_cover_total + 1)
		return {"pending": left, "total": total, "progress": 1.0 - float(left) / total, "phase": "КАРКАС РАЙОНА", "complete": false}
	var pending := _coverage_queue.size() + _queue.size() + _macro_queue.size() + _wall_queue.size() + int(_startup_pending) + int(_horizon_pending or _horizon_job != null) + int(_landmark_job != null)
	var total := maxi(_load_total, pending)
	var complete := pending == 0 and not _needs_refresh
	var phase := "ГОТОВО"
	if not complete:
		if not stream_ready or not _queue.is_empty():
			phase = "ЯЧЕЙКИ"
		elif not _wall_queue.is_empty():
			phase = "ФАСАДЫ"
		elif not _macro_queue.is_empty():
			phase = "МАКРОБЛОКИ"
		else:
			phase = "ГОРИЗОНТ"
	return {"pending": pending, "total": total, "progress": 1.0 if complete else clampf(1.0 - float(pending) / float(maxi(total, 1)), 0.0, 0.99), "phase": phase, "complete": complete}


func _process(_delta: float) -> void:
	var tick_start := Time.get_ticks_usec()
	var deadline := tick_start + STREAM_BUDGET_USEC
	if not _facade_loads.is_empty():
		_poll_asset_loads(_facade_loads, _facade_assets)
	if not stream_ready:
		if not _startup_pending:
			return
		_step_coverage(mini(deadline, Time.get_ticks_usec() + COVERAGE_SLICE_USEC))
		# The far city is the view the player turns toward; build it behind the startup cover.
		if _landmark_job != null and _coverage_queue.is_empty():
			if _landmark_job.step(deadline):
				_landmark_job = null
				_update_horizon_follow()
				_set_skyline_boost(true)
			return
		if _coverage_queue.is_empty() and _startup_assets_ready():
			# Nearby detail and the skyline ring fill in parallel; the gate waits for both.
			if _startup_detail_built < STARTUP_DETAIL_CELLS:
				var startup_cell := _nearest_startup_cell()
				if startup_cell == Vector3i(999999, 999999, 999999):
					# Fewer detail cells within reach than the target: nothing left to wait for.
					_startup_detail_built = STARTUP_DETAIL_CELLS
				else:
					if _advance_cell(startup_cell, deadline):
						_queue.erase(startup_cell)
						_startup_detail_built += 1
					return
			if not _skyline_ready_for_startup():
				return
			_set_skyline_boost(false)
			_startup_pending = false
			_startup_assets.clear()
			_queue.erase(_Grid.snap_backbone(_center))
			stream_ready = true
			if is_instance_valid(player):
				player.set_physics_process(_resume_player_physics)
				player.set_process_unhandled_input(_resume_player_input)
		return
	_resolve_player()
	if player == null:
		return
	_update_horizon_follow()
	var c := cell_for_position(player.global_position)
	var camera_forward := _camera_forward()
	if camera_forward.length_squared() > 0.01 and camera_forward.dot(_view_forward) < VIEW_REPLAN_DOT:
		var turn_dot := camera_forward.dot(_view_forward)
		# Do not spend the only detail job finishing a cell behind a sharp turn.
		# Its shell remains visible and the cancelled cell is admitted again by the queue.
		if turn_dot < 0.55 and _cell_job != null and _coverage.has(_job_cell):
			_cancel_cell_job()
		_view_forward = camera_forward
		_prioritize_cells()
	var spectator_now: bool = player.get("spectator_mode") == true
	var body := player as CharacterBody3D
	var motion := body.velocity if body != null else Vector3.ZERO
	if not spectator_now:
		motion.y = 0.0
	_look_ahead = (motion * LOOK_AHEAD_SECONDS).limit_length(LOOK_AHEAD_MAX_M)
	if spectator_now != _last_spectator_mode:
		_last_spectator_mode = spectator_now
		_needs_refresh = true
	# Record the player's current cell for the field notebook map.
	JournalManager.record_visit(c)
	if c != _center or (_queue.is_empty() and _macro_queue.is_empty() and _wall_queue.is_empty() and _needs_refresh):
		_center = c
		_refresh_queues()
	_step_coverage(mini(deadline, Time.get_ticks_usec() + COVERAGE_SLICE_USEC))
	_queue_detail_updates()
	var forecast := player.global_position + _look_ahead
	if _priority_forecast.distance_squared_to(forecast) >= 16.0:
		_prioritize_cells()
	var retirement_deadline := mini(deadline, Time.get_ticks_usec() + RETIRE_BUDGET_USEC)
	for i in RETIRE_ROOTS_PER_FRAME:
		if Time.get_ticks_usec() >= retirement_deadline or (_retire_cells.is_empty() and _retire_macros.is_empty()):
			break
		_retire_one()
	# Reserve occasional slices for the distant skyline without delaying nearby support.
	_horizon_tick += 1
	if _horizon_tick % 3 == 0 and Time.get_ticks_usec() < deadline:
		_step_horizon(mini(deadline, Time.get_ticks_usec() + 5000))
	if _canyon != null and Time.get_ticks_usec() < deadline:
		_canyon.step(player.global_position, mini(deadline, Time.get_ticks_usec() + ARCHITECTURE_SLICE_USEC))
	# Give the structural layer a guaranteed slice before detail cells. Otherwise a
	# long sequence of cell commits makes the macro skyline appear in patches.
	var macro_first := false
	if not _macro_queue.is_empty() and Time.get_ticks_usec() < deadline:
		var first_macro: Vector3i = _macro_queue[0]
		macro_first = true
		if _advance_macro(first_macro, mini(deadline, Time.get_ticks_usec() + ARCHITECTURE_SLICE_USEC)):
			_macro_queue.pop_front()
	# Prevent a backlog of cells from starving visible macro shells and walls.
	var cell_deadline := deadline
	if _horizon_tick % 3 != 0 and (not _macro_queue.is_empty() or not _wall_queue.is_empty()):
		cell_deadline -= ARCHITECTURE_SLICE_USEC
	var budget := CELLS_PER_FRAME
	while budget > 0 and not _queue.is_empty() and Time.get_ticks_usec() < cell_deadline:
		var cell: Vector3i = _queue[0]
		if not _advance_cell(cell, cell_deadline):
			break
		_queue.pop_front()
		budget -= 1
	# Бюджет общий: после дорогой ячейки нельзя начинать ещё стену или макроблок.
	_queue_work_ms = float(Time.get_ticks_usec() - tick_start) / 1000.0
	_slowest_work_ms = maxf(_slowest_work_ms, _queue_work_ms)
	if Time.get_ticks_usec() - tick_start >= STREAM_BUDGET_USEC:
		return
	if not _wall_queue.is_empty() and (_macro_queue.is_empty() or _horizon_tick % 3 != 1):
		var pending: Array = _wall_queue.pop_front()
		if is_instance_valid(pending[0]) and pending[0].get_parent() != null:
			_build_wall(pending, maxi(1, deadline - Time.get_ticks_usec()))
	if _queue.is_empty() and _macro_queue.is_empty() and _needs_refresh:
		_refresh_queues()
		return
	var mbudget := MACROS_PER_FRAME if not macro_first else 0
	while mbudget > 0 and not _macro_queue.is_empty() and Time.get_ticks_usec() - tick_start < STREAM_BUDGET_USEC:
		var m: Vector3i = _macro_queue[0]
		if not _advance_macro(m, deadline):
			break
		_macro_queue.pop_front()
		mbudget -= 1
	_queue_work_ms = float(Time.get_ticks_usec() - tick_start) / 1000.0
	_slowest_work_ms = maxf(_slowest_work_ms, _queue_work_ms)
	if _queue.is_empty() and _macro_queue.is_empty() and _wall_queue.is_empty() and not _needs_refresh:
		_initial_stream_complete = true
		if _facade_loads.is_empty():
			_facade_assets.clear()


func _resolve_player() -> void:
	if player == null:
		player = get_tree().get_first_node_in_group("player_courier") as Node3D
	# Узел на следующем шаге телепорта/быстрого движения должен быть построен до обращения к физике.
	if player != null:
		var current := cell_for_position(player.global_position)
		if current != _center and not built_cells.has(_Grid.snap_backbone(current)):
			_ensure_cell(_Grid.snap_backbone(current))
		if _canyon != null:
			_canyon.ensure_at(player.global_position)


# ---------------------------------------------------------------- public API

func set_vertical_capture_enabled(enabled: bool) -> void:
	if vertical_capture_enabled == enabled:
		return
	vertical_capture_enabled = enabled
	_needs_refresh = true


func cell_for_position(pos: Vector3) -> Vector3i:
	return Vector3i(
		roundi(pos.x / _Grid.CELL_SIZE.x),
		floori((pos.y + 0.5) / _Grid.CELL_SIZE.y),
		roundi(pos.z / _Grid.CELL_SIZE.z))


static func vertical_span_cells(center: Vector3i) -> Array[Vector3i]:
	var bounds := _Grid.vertical_backbone_bounds()
	var result: Array[Vector3i] = []
	for y in range(bounds.x, bounds.y + _Grid.BACKBONE_STEP.y, _Grid.BACKBONE_STEP.y):
		result.append(Vector3i(_Grid.snap_backbone(center).x, y, _Grid.snap_backbone(center).z))
	return result


func nearest_safe_node(pos: Vector3) -> Vector3:
	var c := cell_for_position(pos)
	var step := _Grid.BACKBONE_STEP
	var bounds := _Grid.vertical_backbone_bounds()
	# Падение за дно/потолок не должно округляться в ярус вне мира: иначе recovery
	# телепортирует курьера в пустоту без пола. Границы кратны step.y, clamp держит решётку.
	var guess := Vector3i(
		roundi(float(c.x) / step.x) * step.x,
		clampi(roundi(float(c.y) / step.y) * step.y, bounds.x, bounds.y),
		roundi(float(c.z) / step.z) * step.z)
	var candidates: Array[Vector3i] = []
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				var cand := guess + Vector3i(dx * step.x, dy * step.y, dz * step.z)
				cand.y = clampi(cand.y, bounds.x, bounds.y)
				candidates.append(cand)
	candidates.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return _Grid.node_pos(a).distance_squared_to(pos) < _Grid.node_pos(b).distance_squared_to(pos))
	for cand in candidates:
		if built_cells.has(cand):
			return _Grid.node_pos(cand) + Vector3.UP * SAFE_LIFT
	_ensure_cell(candidates[0])
	return _Grid.node_pos(candidates[0]) + Vector3.UP * SAFE_LIFT


func ensure_destination(cell: Vector3i) -> Vector3:
	_delivery_cell = cell
	_has_delivery = true
	register_receiving_cell(cell)
	_ensure_cell(_Grid.snap_backbone(cell))
	_ensure_cell(cell)
	return _Grid.node_pos(cell) + Vector3.UP * SAFE_LIFT


func get_delivery_cell() -> Vector3i:
	return _delivery_cell if _has_delivery else HOME_CELL

func get_player_cell() -> Vector3i:
	if player == null:
		return _center
	return cell_for_position(player.global_position)


func register_receiving_cell(cell: Vector3i) -> void:
	protected_cells[cell] = true
	_needs_refresh = true


func signature() -> String:
	var keys := built_cells.keys()
	keys.sort()
	var parts: PackedStringArray = []
	for k in keys:
		var e: Dictionary = built_cells[k]
		if not bool(e.get("complete", true)) or not e.has("stats"):
			continue
		var st: Dictionary = e["stats"]
		parts.append("%s:%d/%d/%d/%d/%d" % [k, int(st.get("boxes", 0)), int(st.get("shapes", 0)), int(st.get("instances", 0)), (e["ladders"] as Array).size(), (e["elevators"] as Array).size()])
	var mkeys := built_macros.keys()
	mkeys.sort()
	for m in mkeys:
		parts.append("M%s:%d" % [m, int((built_macros[m] as Node).get_meta("signature", 0))])
	return ";".join(parts)


func get_lowest_active_y() -> float:
	var lowest := INF
	for k in built_cells:
		lowest = minf(lowest, _Grid.node_pos(k).y)
	return lowest if lowest < INF else 0.0


# ---------------------------------------------------------------- cells

func _residential_plan(cell: Vector3i) -> Dictionary:
	return _ResidentialLayout.world_plan(_Grid.snap_backbone(cell))


func _wanted_cells(center: Vector3i, h: int, v: int, plans: Dictionary = {}) -> Dictionary:
	var out := {}
	for dx in range(-h, h + 1):
		for dz in range(-h, h + 1):
			for dy in range(-v, v + 1):
				var c := center + Vector3i(dx, dy, dz)
				c.y = clampi(c.y, _Grid.MIN_BACKBONE_TIER_Y, _Grid.MAX_BACKBONE_TIER_Y)
				out[c] = true
				out[_Grid.snap_backbone(c)] = true
	for p in protected_cells:
		out[p] = true
		out[_Grid.snap_backbone(p)] = true
	var backbone := _Grid.snap_backbone(center)
	var bounds := _Grid.vertical_backbone_bounds()
	for terminal_y in [bounds.x, bounds.y]:
		if absi(backbone.y - terminal_y) <= _Grid.BACKBONE_STEP.y * 4:
			out[Vector3i(backbone.x, terminal_y, backbone.z)] = true
	if vertical_capture_enabled and player != null and player.get("spectator_mode") == true:
		for span_cell in vertical_span_cells(center):
			out[span_cell] = true
	for cell: Vector3i in out.keys():
		var block := _Grid.snap_backbone(cell)
		if not plans.has(block):
			plans[block] = _ResidentialLayout.world_plan(block)
		var plan: Dictionary = plans[block]
		if _ResidentialLayout.section(plan, cell).is_empty():
			continue
		for section: Dictionary in plan.sections:
			out[section.cell] = true
			if section.get("vertical_down", false):
				out[section.cell - Vector3i.UP] = true
			if section.get("street_ladder", false):
				out[section.cell + Vector3i.UP] = true
			for street: Vector3i in section.street_links:
				out[street] = true
				out[_Grid.snap_backbone(street)] = true
	# The maintenance canyon owns its volume; ordinary cells are never built there.
	for cell: Vector3i in out.keys():
		if false:
			out.erase(cell)
	return out


func _refresh_queues() -> void:
	_needs_refresh = false
	var plans := {}
	var wanted := _wanted_cells(_center, H_RADIUS, V_RADIUS, plans)
	# Новое окно заменяет устаревшие запросы; защищённые цели включены в wanted.
	_prune(plans)
	var list: Array[Vector3i] = []
	for c in wanted:
		if not built_cells.has(c) or not bool((built_cells[c] as Dictionary).get("complete", true)):
			list.append(c)
	_queue = list
	if _cell_job != null and not wanted.has(_job_cell):
		_cancel_cell_job()
	_prioritize_cells()
	_coverage_queue.clear()
	if _coverage_root != null:
		for i in range(_queue.size() - 1, -1, -1):
			if not _coverage.has(_queue[i]):
				_coverage_queue.append(_queue[i])
	var macro_center := Vector3i(_center.x, clampi(_center.y, _Grid.MIN_BACKBONE_TIER_Y, _Grid.MAX_BACKBONE_TIER_Y - 1), _center.z)
	var mc := _Grid.macroblock(macro_center)
	var mlist: Array[Vector3i] = []
	for dx in range(-MACRO_RADIUS, MACRO_RADIUS + 1):
		for dy in range(-MACRO_RADIUS, MACRO_RADIUS + 1):
			for dz in range(-MACRO_RADIUS, MACRO_RADIUS + 1):
				var m := mc + Vector3i(dx, dy, dz)
				if not built_macros.has(m) and true:
					mlist.append(m)
	var macro_costs := {}
	var origin := player.global_position if player else _Grid.node_pos(_center)
	for m in mlist:
		var center := _Grid.node_pos(m * _Grid.MACRO_SIZE) + Vector3(float(_Grid.MACRO_SIZE.x) * _Grid.CELL_SIZE.x, float(_Grid.MACRO_SIZE.y) * _Grid.CELL_SIZE.y, float(_Grid.MACRO_SIZE.z) * _Grid.CELL_SIZE.z) * 0.5
		var to_macro := center - origin
		to_macro.y = 0.0
		var view_dot := 0.0 if to_macro.length_squared() < 1.0 else _view_forward.dot(to_macro.normalized())
		macro_costs[m] = center.distance_squared_to(origin) + (1.0 - view_dot) * VIEW_PRIORITY_WEIGHT
	mlist.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		var da: float = macro_costs[a]
		var db: float = macro_costs[b]
		if da == db:
			return a < b
		return da < db)
	_macro_queue = mlist
	if _macro_shell_job != null and not mlist.has(_macro_shell_cell):
		_cancel_macro_shell()
	for m in _macro_proxies.keys():
		if not mlist.has(m):
			_remove_macro_proxy(m)
	for m: Vector3i in mlist:
		var md := m - mc
		if maxi(absi(md.x), maxi(absi(md.y), absi(md.z))) <= MACRO_PROXY_RADIUS:
			_ensure_macro_proxy(m)
	_load_total = maxi(1, _queue.size() + _macro_queue.size() + _wall_queue.size())
	_initial_stream_complete = false
	_detail_position = Vector3(INF, INF, INF)


func _step_coverage(deadline: int) -> void:
	var plans := {}
	while not _coverage_queue.is_empty() and Time.get_ticks_usec() < deadline:
		var cell: Vector3i = _coverage_queue.pop_back()
		if built_cells.has(cell) and bool(built_cells[cell].get("complete", true)):
			continue
		var block := _Grid.snap_backbone(cell)
		if not plans.has(block):
			plans[block] = _ResidentialLayout.world_plan(block)
		var mesh := _Builder.coverage_mesh(cell, plans[block])
		if mesh != null:
			mesh.name = "Shell_%d_%d_%d" % [cell.x, cell.y, cell.z]
			_coverage_root.add_child(mesh)
			var partial = built_cells.get(cell, {}).get("node")
			if is_instance_valid(partial):
				partial.hide()
		_coverage[cell] = mesh


func _set_skyline_boost(enabled: bool) -> void:
	var districts := _unique_root.get_node_or_null("PostalDistricts") if _unique_root != null else null
	if districts != null and "startup_boost" in districts:
		districts.set("startup_boost", enabled)


## The coarse skyline ring must exist before the player can look around.
## A hard cap keeps a slow GPU/driver from turning this into an endless loading screen.
func _skyline_ready_for_startup() -> bool:
	var districts := _unique_root.get_node_or_null("PostalDistricts") if _unique_root != null else null
	if districts == null or not districts.has_method("is_settled"):
		return _landmark_job == null
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var visible_limit: float = camera.far if camera != null else INF
	if bool(districts.call("is_settled", visible_limit)):
		return true
	if _skyline_wait_start_usec == 0:
		_skyline_wait_start_usec = Time.get_ticks_usec()
	return Time.get_ticks_usec() - _skyline_wait_start_usec > SKYLINE_STARTUP_CAP_USEC


func _nearest_startup_cell() -> Vector3i:
	var origin := player.global_position if player else _Grid.node_pos(_center)
	var best := Vector3i(999999, 999999, 999999)
	var best_cost := INF
	for cell: Vector3i in _queue:
		var offset := _Grid.node_pos(cell) - origin
		if offset.length() > STARTUP_DETAIL_RADIUS:
			continue
		var cost := offset.length_squared() + absf(offset.y) * 8.0
		if cost < best_cost or (is_equal_approx(cost, best_cost) and cell < best):
			best = cell
			best_cost = cost
	return best


func _remove_coverage(cell: Vector3i) -> void:
	var mesh = _coverage.get(cell)
	_coverage.erase(cell)
	if is_instance_valid(mesh):
		mesh.free()


func _prioritize_cells() -> void:
	var origin := player.global_position if player else _Grid.node_pos(_center)
	var camera_forward := _camera_forward()
	if camera_forward.length_squared() > 0.01:
		_view_forward = camera_forward
	_priority_forecast = origin + _look_ahead
	var support := _Grid.snap_backbone(_center)
	var next_support := _Grid.snap_backbone(cell_for_position(_priority_forecast))
	var costs := {}
	for cell in _queue:
		var point := _Grid.node_pos(cell)
		var closest := Geometry3D.get_closest_point_to_segment(point, origin, _priority_forecast) if _look_ahead != Vector3.ZERO else origin
		var to_point := point - origin
		to_point.y = 0.0
		var view_dot := 0.0 if to_point.length_squared() < 1.0 else _view_forward.dot(to_point.normalized())
		var cost := point.distance_squared_to(closest) + 0.25 * point.distance_squared_to(origin) + (1.0 - view_dot) * VIEW_PRIORITY_WEIGHT
		var finished := built_cells.has(cell) and bool(built_cells[cell].get("complete", true))
		if finished:
			cost += 24.0 * 24.0
		elif cell == support or cell == next_support:
			cost = -2.0 if cell == support else -1.0
		costs[cell] = cost
	_queue.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return a < b if costs[a] == costs[b] else costs[a] < costs[b])
	# A change in direction should not restart a partially built cell.
	if _cell_job != null and _queue.has(_job_cell):
		_queue.erase(_job_cell)
		_queue.push_front(_job_cell)


func _camera_forward() -> Vector3:
	if player == null:
		return _view_forward
	var camera := player.get_node_or_null("Head/Camera3D") as Camera3D
	var direction := -camera.global_transform.basis.z if camera != null else -player.global_transform.basis.z
	direction.y = 0.0
	return direction.normalized() if direction.length_squared() > 0.0001 else _view_forward


func _use_distance_lod(origin: Vector3) -> bool:
	return low_graphics or origin.y <= DENSE_CITY_Y


func _cell_micro_detail(cell: Vector3i) -> bool:
	var origin := player.global_position if player else _Grid.node_pos(HOME_CELL)
	if not _use_distance_lod(origin) or cell == HOME_CELL:
		return true
	var point := _Grid.node_pos(cell)
	var current: Dictionary = built_cells.get(cell, {})
	if not current.is_empty() and bool(current.get("complete", true)) and bool(current.get("micro_detail", false)) and point.distance_squared_to(origin) < DETAIL_RELEASE_RADIUS * DETAIL_RELEASE_RADIUS:
		return true
	var closest := Geometry3D.get_closest_point_to_segment(point, origin, origin + _look_ahead) if _look_ahead != Vector3.ZERO else origin
	return point.distance_squared_to(closest) < DETAIL_RADIUS * DETAIL_RADIUS


func _macro_micro_detail(m: Vector3i) -> bool:
	var origin := player.global_position if player else _Grid.node_pos(HOME_CELL)
	var first := Vector3(m * _Grid.MACRO_SIZE) * _Grid.CELL_SIZE
	var end := first + Vector3(_Grid.MACRO_SIZE) * _Grid.CELL_SIZE
	return not _use_distance_lod(origin) or origin.distance_squared_to(origin.clamp(first + Vector3(32, -8, 32), end + Vector3(-32, 12, -32))) < DETAIL_RADIUS * DETAIL_RADIUS


func _wall_micro_detail(holder: Node3D, span: Vector2) -> bool:
	var origin := player.global_position if player else _Grid.node_pos(HOME_CELL)
	var local := holder.to_local(origin)
	var closest := local.clamp(Vector3(-span.x * 0.5, 0, 0), Vector3(span.x * 0.5, span.y, _Facade.MAX_DEPTH))
	return not _use_distance_lod(origin) or local.distance_squared_to(closest) < DETAIL_RADIUS * DETAIL_RADIUS


func _macro_detail_state(m: Vector3i) -> int:
	if _Grid.district(m * _Grid.MACRO_SIZE) != _Grid.DISTRICT_WELL:
		return int(_macro_micro_detail(m))
	var node := built_macros[m] as Node3D
	var span := Vector2(_Grid.MACRO_SIZE.x * _Grid.CELL_SIZE.x - 24.0, _Grid.MACRO_SIZE.y * _Grid.CELL_SIZE.y)
	var state := 0
	for i in 4:
		if _wall_micro_detail(node.get_node("Wall%d" % i), span):
			state |= 1 << i
	return state


func _queue_detail_updates() -> void:
	var origin := player.global_position if player else _Grid.node_pos(HOME_CELL)
	var forecast := origin + _look_ahead
	if origin == _detail_position and forecast == _detail_forecast and low_graphics == _detail_low:
		return
	_detail_position = origin
	_detail_forecast = forecast
	_detail_low = low_graphics
	var added_cells := false
	for cell: Vector3i in built_cells:
		if _retire_cells.has(cell):
			continue
		if bool(built_cells[cell].get("complete", true)) and built_cells[cell]["micro_detail"] != _cell_micro_detail(cell) and not _queue.has(cell):
			_queue.append(cell)
			added_cells = true
	if added_cells:
		_prioritize_cells()
	for m: Vector3i in built_macros:
		if _retire_macros.has(m):
			continue
		if (built_macros[m] as Node).get_meta("micro_detail") != _macro_detail_state(m) and not _macro_queue.has(m):
			_macro_queue.push_front(m)
	if _macro_shell_job != null and _macro_queue.has(_macro_shell_cell):
		_macro_queue.erase(_macro_shell_cell)
		_macro_queue.push_front(_macro_shell_cell)
	if not _queue.is_empty() or not _macro_queue.is_empty():
		_initial_stream_complete = false


func _ensure_cell(cell: Vector3i) -> void:
	if cell.y < _Grid.MIN_BACKBONE_TIER_Y or cell.y > _Grid.MAX_BACKBONE_TIER_Y:
		return
	if built_cells.has(cell) and is_instance_valid(built_cells[cell].get("node")) and bool(built_cells[cell].get("complete", true)):
		return
	if _cell_job != null and _job_cell == cell:
		# Teleports and recovery still require floor synchronously.
		while not _advance_cell(cell, Time.get_ticks_usec() + STREAM_BUDGET_USEC):
			pass
		return
	var micro_detail := _cell_micro_detail(cell)
	built_cells[cell] = _Builder.build_cell(_cells_root, cell, true, _residential_plan(cell), micro_detail)
	built_cells[cell]["micro_detail"] = micro_detail
	_remove_coverage(cell)


func _advance_cell(cell: Vector3i, deadline: int) -> bool:
	if cell.y < _Grid.MIN_BACKBONE_TIER_Y or cell.y > _Grid.MAX_BACKBONE_TIER_Y:
		return true
	var previous: Dictionary = built_cells.get(cell, {})
	if not previous.is_empty() and not is_instance_valid(previous.get("node")):
		if _cell_job != null and _job_cell == cell:
			_cancel_cell_job()
		built_cells.erase(cell)
		previous = {}
	var micro := _cell_micro_detail(cell)
	var new_root := previous.is_empty()
	var initial_build := new_root or not bool(previous.get("complete", true))
	if not initial_build and previous["micro_detail"] == micro:
		if _cell_job != null and _job_cell == cell:
			_cancel_cell_job()
		return true
	if _cell_job == null or _job_cell != cell:
		_cancel_cell_job()
		var plan: Dictionary = _residential_plan(cell) if new_root else previous["residential_plan"]
		_cell_job = _Builder.begin_cell(cell, plan, micro, new_root)
		_job_cell = cell
		if new_root:
			var early: Dictionary = _cell_job.publish(_cells_root)
			early["complete"] = false
			built_cells[cell] = early
			if is_instance_valid(_coverage.get(cell)):
				early["node"].hide()
	if not _cell_job.step(deadline):
		return false
	if initial_build:
		var finished: Dictionary = _cell_job.entry
		finished["complete"] = true
		built_cells[cell] = finished
		finished["node"].show()
		_remove_coverage(cell)
	else:
		_cell_job.publish_detail(previous)
	_cell_job.release_node()
	_cell_job = null
	if built_cells[cell]["micro_detail"] != micro:
		_detail_position = Vector3(INF, INF, INF)
	return true


func _cancel_cell_job() -> void:
	if _cell_job == null:
		return
	var pending: Dictionary = built_cells.get(_job_cell, {})
	if not pending.is_empty() and not bool(pending.get("complete", true)):
		# Remove the registry entry before destroying the published partial root.
		built_cells.erase(_job_cell)
		var partial = pending.get("node")
		if is_instance_valid(partial):
			partial.free()
	_cell_job.release_node()
	_cell_job = null


func _prune(plans: Dictionary = {}) -> void:
	var keep := _wanted_cells(_center, PRUNE_RADIUS, PRUNE_RADIUS, plans)
	for cell in _coverage.keys():
		if not keep.has(cell):
			_remove_coverage(cell)
	if _cell_job != null and not keep.has(_job_cell):
		_cancel_cell_job()
	_retire_cells.clear()
	for k in built_cells.keys():
		if not keep.has(k):
			_retire_cells.append(k)

	var macro_center := Vector3i(_center.x, clampi(_center.y, _Grid.MIN_BACKBONE_TIER_Y, _Grid.MAX_BACKBONE_TIER_Y - 1), _center.z)
	var mc := _Grid.macroblock(macro_center)
	_retire_macros.clear()
	for m in built_macros.keys():
		var d: Vector3i = (m as Vector3i) - mc
		if maxi(absi(d.x), maxi(absi(d.y), absi(d.z))) <= MACRO_PRUNE_RADIUS:
			continue
		_retire_macros.append(m)


func _retire_one() -> void:
	if not _retire_cells.is_empty():
		var k: Vector3i = _retire_cells.pop_back()
		if protected_cells.has(k) or not built_cells.has(k):
			return
		if _cell_job != null and _job_cell == k:
			_cancel_cell_job()
			if not built_cells.has(k):
				return
		var node_value = (built_cells[k] as Dictionary).get("node")
		built_cells.erase(k)
		if is_instance_valid(node_value):
			var node: Node = node_value
			node.free()
	elif not _retire_macros.is_empty():
		var m: Vector3i = _retire_macros.pop_back()
		if _macro_shell_job != null and _macro_shell_cell == m:
			_cancel_macro_shell()
		if not built_macros.has(m):
			return
		var mnode_value = built_macros[m]
		if not is_instance_valid(mnode_value):
			built_macros.erase(m)
			return
		var mnode: Node = mnode_value
		# Отложенные стены выгруженного макроблока нельзя строить в освобождённый узел.
		for i in range(_wall_queue.size() - 1, -1, -1):
			if _wall_queue[i][0] == mnode:
				_wall_queue.remove_at(i)
		if is_instance_valid(mnode):
			mnode.free()
		built_macros.erase(m)


func _ensure_macro_proxy(m: Vector3i) -> void:
	if built_macros.has(m) or _macro_proxies.has(m):
		return
	var first_cell := Vector3i(m.x * _Grid.MACRO_SIZE.x, m.y * _Grid.MACRO_SIZE.y, m.z * _Grid.MACRO_SIZE.z)
	if first_cell.y >= _Grid.MAX_BACKBONE_TIER_Y or first_cell.y < _Grid.MIN_BACKBONE_TIER_Y or _macros_root == null:
		return
	var size := Vector3(_Grid.MACRO_SIZE) * _Grid.CELL_SIZE
	var proxy := MeshInstance3D.new()
	proxy.name = "MacroProxy_%d_%d_%d" % [m.x, m.y, m.z]
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x * 0.88, maxf(18.0, size.y * 0.62), size.z * 0.88)
	proxy.mesh = mesh
	proxy.position = Vector3(float(first_cell.x) * _Grid.CELL_SIZE.x, float(first_cell.y) * _Grid.CELL_SIZE.y, float(first_cell.z) * _Grid.CELL_SIZE.z) + size * Vector3(0.5, 0.5, 0.5)
	proxy.material_override = _Mats.horizon_silhouette()
	proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_macros_root.add_child(proxy)
	_macro_proxies[m] = proxy


func _remove_macro_proxy(m: Vector3i) -> void:
	if not _macro_proxies.has(m):
		return
	var proxy := _macro_proxies[m] as Node
	_macro_proxies.erase(m)
	if is_instance_valid(proxy):
		proxy.free()


# ---------------------------------------------------------------- macroblock architectural layer

func _cancel_macro_shell() -> void:
	_macro_shell_job = null
	if is_instance_valid(_macro_shell_root):
		_macro_shell_root.free()
	_macro_shell_root = null


func _advance_macro(m: Vector3i, deadline: int) -> bool:
	var first := m * _Grid.MACRO_SIZE
	if _macros_root == null or first.y >= _Grid.MAX_BACKBONE_TIER_Y or first.y < _Grid.MIN_BACKBONE_TIER_Y or _Grid.district(first) == _Grid.DISTRICT_WELL:
		_ensure_macro(m)
		return true
	var live := built_macros.get(m) as Node3D
	var detailed := _macro_micro_detail(m)
	if live != null and bool(live.get_meta("micro_detail")) == detailed:
		if _macro_shell_job != null and _macro_shell_cell == m:
			_cancel_macro_shell()
		return true
	if _macro_shell_job == null or _macro_shell_cell != m:
		_cancel_macro_shell()
		_macro_shell_root = Node3D.new()
		_macro_shell_cell = m
		_macro_shell_detail = detailed
		var origin := Vector3(first) * _Grid.CELL_SIZE
		_macro_shell_job = _build_solid_macro_shell(_macro_shell_root, m, origin.x, origin.y, origin.z, Vector3(_Grid.MACRO_SIZE) * _Grid.CELL_SIZE, true)
	if Time.get_ticks_usec() >= deadline or not _macro_shell_job.step(maxi(1, deadline - Time.get_ticks_usec())):
		return false
	if live == null:
		live = Node3D.new()
		live.name = "Macro_%d_%d_%d" % [m.x, m.y, m.z]
		_macros_root.add_child(live)
		built_macros[m] = live
	else:
		for child in live.get_children():
			child.free()
	for child in _macro_shell_root.get_children():
		_macro_shell_root.remove_child(child)
		live.add_child(child)
	live.set_meta("signature", int(_macro_shell_job.stats["boxes"]) * 13 + (_Grid.hash3(m, 61) % 997))
	live.set_meta("micro_detail", int(_macro_shell_detail))
	_remove_macro_proxy(m)
	if detailed != _macro_shell_detail:
		_detail_position = Vector3(INF, INF, INF)
	_cancel_macro_shell()
	return true


func _exit_tree() -> void:
	_cancel_macro_shell()


## Макроблок 96×48×96 м:
## * Если КОЛОДЕЦ — строит 4 циклопических мегафасада Almeida на стенах шахты + опорный мегастолб в глубине.
## * Если застроенный район — строит центральное высотное ядро-башню Almeida (в окне [38..58] м,
##   где оно окружено внутренними галереями и никогда не пересекает узлы/мостики ячеек, но поднимается
##   ступенчатым небоскрёбом над кварталом и уходит вниз сквозь ярусы!). Это даёт ту самую массу зданий
##   из статьи Almeida и концепт-артов в ЛЮБОМ районе, даже за пределами стриминга ближних ячеек.
func _ensure_macro(m: Vector3i) -> void:
	_remove_macro_proxy(m)
	if built_macros.has(m) and (built_macros[m] as Node).get_meta("micro_detail") == _macro_detail_state(m):
		return
	var first_cell := Vector3i(m.x * _Grid.MACRO_SIZE.x, m.y * _Grid.MACRO_SIZE.y, m.z * _Grid.MACRO_SIZE.z)
	if first_cell.y >= _Grid.MAX_BACKBONE_TIER_Y or first_cell.y < _Grid.MIN_BACKBONE_TIER_Y:
		return
	var node: Node3D
	if built_macros.has(m):
		node = built_macros[m]
		for i in range(_wall_queue.size() - 1, -1, -1):
			if _wall_queue[i][0] == node:
				_wall_queue.remove_at(i)
		for child in node.get_children():
			child.free()
	else:
		node = Node3D.new()
		node.name = "Macro_%d_%d_%d" % [m.x, m.y, m.z]
		_macros_root.add_child(node)
		built_macros[m] = node
	var x0 := float(first_cell.x) * _Grid.CELL_SIZE.x
	var y0 := float(first_cell.y) * _Grid.CELL_SIZE.y
	var z0 := float(first_cell.z) * _Grid.CELL_SIZE.z
	var size := Vector3(_Grid.MACRO_SIZE) * _Grid.CELL_SIZE
	node.set_meta("signature", 0)
	if _Grid.district(first_cell) == _Grid.DISTRICT_WELL:
		var span := Vector2(size.x - 24.0, size.y)
		var walls := [
			[Vector3(x0 + 6.0, y0, z0 + size.z * 0.5), PI * 0.5],
			[Vector3(x0 + size.x - 6.0, y0, z0 + size.z * 0.5), -PI * 0.5],
			[Vector3(x0 + size.x * 0.5, y0, z0 + 6.0), 0.0],
			[Vector3(x0 + size.x * 0.5, y0, z0 + size.z - 6.0), PI],
		]
		for i in walls.size():
			var holder := Node3D.new()
			holder.name = "Wall%d" % i
			holder.position = walls[i][0]
			holder.rotation.y = walls[i][1]
			node.add_child(holder)
			holder.set_meta("micro_detail", _wall_micro_detail(holder, span))
			_wall_queue.append([node, holder, _Grid.hash3(m, 40 + i), span, first_cell])
		# В глубине колодца по центру (x0+48, z0+48) ставим сквозной решётчатый мегапилон с огнями
		# и колоссальную сверхструктуру (Шпиль Бездны из flared_megapillar / abyss_pillar / giga_facade_module).
		var batch := _Batch.new()
		var cx := x0 + size.x * 0.5
		var cz := z0 + size.z * 0.5
		var cy := y0 + size.y * 0.5
		var cdark: Material = _Mats.concrete_dark()
		var dsteel: Material = _Mats.dark_steel()
		for sx: float in [-4.5, 4.5]:
			for sz: float in [-4.5, 4.5]:
				batch.box(Vector3(cx + sx, cy, cz + sz), Vector3(2.2, size.y, 2.2), cdark, false)
		for k in 3:
			var by := y0 + 8.0 + float(k) * 16.0
			batch.box(Vector3(cx, by, cz), Vector3(12.0, 1.4, 12.0), dsteel, false)
			batch.box(Vector3(cx, by + 1.0, cz), Vector3(2.4, 0.25, 2.4), _Mats.emissive_amber_dim(), false)
		batch.model("res://assets/models/raw_ingested/raw_40b8cad9a1.glb", Vector3(cx, y0 + 24.0, cz), 30.0, Vector3(0, 0, 1), Vector3(1, 0, 0), _Batch.Lod.MID, Vector3(0.5, 0.5, 0.5), false, Color(0.62, 0.67, 0.74))
		batch.model("res://assets/models/raw_ingested/raw_a9e8348240.glb", Vector3(cx, y0 + 40.0, cz), 28.0, Vector3(1, 0, 0), Vector3(0, 0, 1), _Batch.Lod.MID, Vector3(0.5, 0.0, 0.5), false, Color(0.66, 0.71, 0.78))
		batch.commit(node)
	else:
		# Застроенный макроблок: периметральные несущие мегаколонны по углам квартала и фасадные ризалиты
		# на внешних гранях за пределами пролётов (делают соседние кварталы на дистанции 96–192 м плотными зданиями,
		# а не пустым воздухом за границей H_RADIUS=2!).
		_build_solid_macro_shell(node, m, x0, y0, z0, size)
	node.set_meta("micro_detail", _macro_detail_state(m))


## Внешняя архитектурная оболочка не-колодезного макроблока: угловые мегапилоны,
## фасадные ярусы и нависающая сверхструктура; реальные переходы принадлежат локальным этажам CellBuilder.
func _build_solid_macro_shell(node: Node3D, m: Vector3i, x0: float, y0: float, z0: float, size: Vector3, incremental: bool = false) -> _Batch.MeshCommit:
	var batch := _Batch.new()
	batch.batch_detail = true
	batch.micro_detail = _macro_micro_detail(m)
	var cdark: Material = _Mats.concrete_dark()
	var fac: Material = _Facade.palette_for_district(_Grid.district(m * _Grid.MACRO_SIZE))
	var h := _Grid.hash3(m, 61)
	var tower_wall: Material = _Mats.painted_panel_variant(h & 3)
	var service: Material = _Mats.corrugated_grey_variant((h >> 3) & 2)
	var dsteel: Material = _Mats.dark_steel()
	var profile := _Facade.profile_for_district(_Grid.district(m * _Grid.MACRO_SIZE))
	# Центральная несущая масса района: четыре пилона связаны ядром и капитальными ярусами.
	# Находится в пределах 12-метрового квартального сердечника, вне магистральных проходов.
	var cx := x0 + size.x * 0.5
	var cz := z0 + size.z * 0.5
	var core_w := 14.0 if profile != "narrow_stack_towers" else 10.0
	var core_h := size.y + 16.0
	batch.box(Vector3(cx, y0 + core_h * 0.5 - 8.0, cz), Vector3(core_w, core_h, core_w), tower_wall, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var px := cx + float(sx) * 10.0
			var pz := cz + float(sz) * 10.0
			batch.box(Vector3(px, y0 + size.y * 0.5 - 6, pz), Vector3(3.4, size.y + 12, 3.4), cdark, false)
			batch.box(Vector3(px, y0 + size.y + 4, pz), Vector3(4.2, 8.0, 4.2), fac, false)
			batch.box(Vector3(px, y0 + size.y + 8.15, pz), Vector3(4.4, 0.3, 4.4), _Mats.roof_membrane(), false)
			batch.box(Vector3(px, y0 + size.y + 8.8, pz), Vector3(1.6, 1.0, 1.6), dsteel, false)
	for level in [12.0, 28.0, 44.0]:
		batch.box(Vector3(cx, y0 + level - 1.10, cz), Vector3(core_w + 9, 0.18, core_w + 9), service, false)
		batch.box(Vector3(cx, y0 + level, cz), Vector3(core_w + 9, 2.0, core_w + 9), _Mats.roof_membrane(), false)
		# Разделение кровли на реальные плиты, дренаж и невысокие сервисные короба.
		for seam in [-1.0, 0.0, 1.0]:
			batch.box(Vector3(cx + seam * core_w * 0.30, y0 + level + 1.04, cz), Vector3(0.12, 0.07, core_w + 7), dsteel, false)
		batch.box(Vector3(cx, y0 + level + 1.08, cz - core_w * 0.42), Vector3(core_w * 0.82, 0.14, 0.42), _Mats.mega_rust_pipe(), false)
		for unit_side in [-1.0, 1.0]:
			var up := Vector3(cx + float(unit_side) * core_w * 0.30, y0 + level + 1.55, cz + core_w * 0.18)
			batch.box(up, Vector3(2.4, 1.0, 2.8), dsteel, false)
			for slit in 4:
				batch.box(up + Vector3(0, -0.25 + float(slit) * 0.17, 1.43), Vector3(1.9, 0.06, 0.08), _Mats.mega_rust_steel(), false)
		_Facade.technical_band(batch, Rect2(cx - core_w * 0.5, cz + core_w * 0.5 + 0.6, core_w, 3), y0 + level, 1.0, _Grid.district(m * _Grid.MACRO_SIZE), RandomNumberGenerator.new())
		_Facade.technical_band(batch, Rect2(cx - core_w * 0.5, cz - core_w * 0.5 - 0.6, core_w, 3), y0 + level, -1.0, _Grid.district(m * _Grid.MACRO_SIZE), RandomNumberGenerator.new())
	# Рифлёные сервисные этажи через 8 м на всех четырёх гранях ядра.
	for floor_y in range(2, int(core_h - 5), 8):
		var fy := y0 + float(floor_y)
		batch.box(Vector3(cx, fy, cz + core_w * 0.5 + 0.13), Vector3(core_w - 0.4, 0.90, 0.20), service, false)
		batch.box(Vector3(cx, fy, cz - core_w * 0.5 - 0.13), Vector3(core_w - 0.4, 0.90, 0.20), service, false)
		batch.box(Vector3(cx + core_w * 0.5 + 0.13, fy, cz), Vector3(0.20, 0.90, core_w - 0.4), service, false)
		batch.box(Vector3(cx - core_w * 0.5 - 0.13, fy, cz), Vector3(0.20, 0.90, core_w - 0.4), service, false)
	# Этажные пояса каждые 4 м и угловые стояки: ядро читается как многоэтажный корпус,
	# а не голая монолитная плоскость. Пояса и стояки — без коллизии (макросhell не collide).
	for level in range(4, int(core_h - 6), 4):
		batch.box(Vector3(cx, y0 + float(level), cz), Vector3(core_w + 0.5, 0.32, core_w + 0.5), cdark, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			batch.box(Vector3(cx + float(sx) * (core_w * 0.5 + 0.12), y0 + core_h * 0.5 - 8.0, cz + float(sz) * (core_w * 0.5 + 0.12)), Vector3(0.3, core_h - 4.0, 0.3), _Mats.mega_rust_pipe(), false)
	# Плотная оконная сетка на всех четырёх сторонах ядра между этажными поясами.
	for face_index in 4:
		var yaw := float(face_index) * PI * 0.5
		var basis := Basis(Vector3.UP, yaw)
		var normal := basis * Vector3.BACK
		for row in range(6, int(core_h - 8), 8):
			for col in [-0.36, -0.18, 0.0, 0.18, 0.36]:
				var local: Vector3 = Vector3(col * core_w, y0 + float(row), core_w * 0.5 + 0.35)
				_FacadeDetail.window(batch, Vector3(cx, 0, cz) + basis * local, normal, 1.9, 2.8, (row / 4 + face_index) % 3 as int)
	# Верхний объём сопряжён с ядром и пилонами, без свободного «летающего куба».
	batch.box(Vector3(cx, y0 + size.y + 4.0, cz), Vector3(core_w + 12, 10.0, core_w + 10), fac, false)
	batch.box(Vector3(cx, y0 + size.y + 9.5, cz), Vector3(core_w + 14, 1.0, core_w + 12), _Mats.roof_membrane(), false)
	for offset in [-0.28, 0.28]:
		for side in [-1.0, 1.0]:
			batch.box(Vector3(cx + core_w * offset, y0 + size.y + 10.1, cz + core_w * side * 0.28), Vector3(2.6, 1.1, 3.2), dsteel, false)
			for slit in 4:
				batch.box(Vector3(cx + core_w * offset, y0 + size.y + 10.35 + float(slit) * 0.17, cz + core_w * side * 0.28 + 1.63), Vector3(2.1, 0.06, 0.08), _Mats.mega_rust_steel(), false)
	for seam in [-0.4, 0.0, 0.4]:
		batch.box(Vector3(cx + core_w * seam, y0 + size.y + 10.04, cz), Vector3(0.13, 0.08, core_w + 10), dsteel, false)
	batch.model("res://assets/models/raw_ingested/raw_c159e2c926.glb", Vector3(cx, y0 + 35.5, cz), 18.0, Vector3(1, 0, 0), Vector3(1, 0, 0), _Batch.Lod.MID, Vector3(0.5, 0.5, 0.5), false, Color(0.72, 0.76, 0.82))
	if incremental:
		return batch.begin_commit(node, 192)
	var committed: Dictionary = batch.commit(node)
	node.set_meta("signature", int(committed.get("boxes", 0)) * 13 + (h % 997))
	return null


func _build_wall(item: Array, budget_usec: int = STREAM_BUDGET_USEC) -> void:
	var node: Node3D = item[0]
	var holder: Node3D = item[1]
	if not is_instance_valid(node) or not is_instance_valid(holder) or node.is_queued_for_deletion():
		return
	var st: Dictionary
	if item.size() == 5:
		var micro_detail: bool = holder.get_meta("micro_detail", _wall_micro_detail(holder, item[3]))
		st = _Facade.build(holder, Vector3.ZERO, int(item[2]), item[3], 1.0, _Grid.district(item[4]), true, micro_detail, true)
		item.append(st)
	else:
		st = item[5]
	if not st["job"].step(budget_usec):
		_wall_queue.push_front(item)
		return
	var sig := int(node.get_meta("signature", 0))
	node.set_meta("signature", sig + int(st["towers"]) * 1000 + int(st["modules"]) + int(item[2]) % 997)


# ---------------------------------------------------------------- distant megastructure horizon

## Заменяет тесное кольцо 235–410 м на процедурный многобиомный горизонт PostalSkyline / PostalSkylineStream.
func _build_distant_horizon() -> void:
	if _horizon_root != null:
		return
	_horizon_root = Node3D.new()
	_horizon_root.name = "DistantHorizon"
	add_child(_horizon_root)
	# Небольшие глубинные мегабалки под шахтами бездны, чтобы взгляд вниз видел слои конструкции.
	var batch := _Batch.new()
	var cdark: Material = _Mats.concrete_dark()
	for k in range(-2, 3):
		batch.box(Vector3(float(k) * 110.0, -210.0, 0.0), Vector3(12.0, 16.0, 560.0), cdark, false)
		batch.box(Vector3(0.0, -260.0, float(k) * 110.0), Vector3(560.0, 18.0, 14.0), cdark, false)
	_horizon_job = batch.begin_commit(_horizon_root, 192)


func _update_horizon_follow() -> void:
	if player == null:
		return
	var p := player.global_position
	if _horizon_root != null:
		_horizon_root.global_position = Vector3(p.x * 0.90, 0.0, p.z * 0.90)
	var districts := _unique_root.get_node_or_null("PostalDistricts") if _unique_root != null else null
	if districts != null and districts.has_method("set_clearance_center"):
		districts.call("set_clearance_center", p)

func _step_horizon(deadline: int) -> void:
	if _horizon_pending:
		_horizon_pending = false
		_build_distant_horizon()
		_update_horizon_follow()
	elif _landmark_job != null and _landmark_job.step(deadline):
		_landmark_job = null
		_update_horizon_follow()
	elif _horizon_job != null:
		if _horizon_job.step(maxi(1, deadline - Time.get_ticks_usec())):
			_horizon_job = null



# ---------------------------------------------------------------- misc

func set_graphics_low(enabled: bool) -> void:
	var changed := low_graphics != enabled
	low_graphics = enabled
	if changed:
		_queue_detail_updates()
	high_gpu_mode = not enabled
	if world_environment and world_environment.environment:
		var env := world_environment.environment
		env.ssao_enabled = not enabled
		env.volumetric_fog_enabled = not enabled
		env.fog_enabled = true
		env.fog_density = 0.0012 if enabled else 0.0009
	if directional_light:
		directional_light.shadow_enabled = not enabled
		directional_light.light_energy = 1.15 if enabled else 1.65
	if _unique_root != null:
		_unique_root.visible = true

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_gpu_quality"):
		var profile := "high" if low_graphics else "low"
		load("res://core/GraphicsProfile.gd").apply(profile, get_tree())
		GameManager.status_message.emit("ГРАФИКА [F2]: " + load("res://core/GraphicsProfile.gd").label(profile))
