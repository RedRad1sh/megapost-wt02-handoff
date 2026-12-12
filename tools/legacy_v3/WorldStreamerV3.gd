## LEGACY v3 streamer (reference only)
extends Node3D
## Стриминг мира вокруг игрока: оркестратор слоёв.
##
##   CellLayer   — ячейки WorldGrid (FULL / SIMPLE / SHELL), world/stream/CellLayer.gd
##   MacroLayer  — архитектурная масса макроблоков (FULL / SIMPLE), world/stream/MacroLayer.gd
##   горизонт    — PostalSkyline (UniqueHorizonLOD) + глубинные балки, строится один раз
##
## Все пороги и бюджеты — в world/stream/StreamConfig.gd. Почему ничего не мигает — см. шапку
## world/stream/StreamLayer.gd. Генерация остаётся чистой функцией координат (CellBuilder,
## MacroArchitecture, MegaFacade): повторная постройка даёт ту же геометрию, signature() это проверяет.

const Cfg := preload("res://world/stream/StreamConfig.gd")
const _CellLayer := preload("res://world/stream/CellLayer.gd")
const _MacroLayer := preload("res://world/stream/MacroLayer.gd")
const _Grid := preload("res://world/gen/WorldGrid.gd")
const _Builder := preload("res://world/gen/CellBuilder.gd")
const _UniqueLOD := preload("res://world/gen/UniqueHorizonLOD.gd")
const _Mats := preload("res://world/WorldMaterials.gd")
const _Batch := preload("res://core/WorldBatch.gd")
const _Fixtures := preload("res://world/gen/PostalFixtureKit.gd")
const _CanyonDistrict := preload("res://world/districts/maintenance_canyon/CanyonDistrict.gd")

const HOME_CELL := Vector3i.ZERO
const SAFE_LIFT := Cfg.SAFE_LIFT

@export var player: Node3D
@export var world_environment: WorldEnvironment
@export var directional_light: DirectionalLight3D
@export var vertical_capture_enabled := false

var cells: _CellLayer
var macros: _MacroLayer
## Совместимость со старым API: cell -> запись CellBuilder (только FULL/SIMPLE).
var built_cells: Dictionary = {}
## Совместимость со старым API: макроблок -> Node3D.
var built_macros: Dictionary = {}
## cell -> true: никогда не выгружаются (дом, назначение, приёмные ячейки).
var protected_cells: Dictionary = {}
var stream_ready := false
var high_gpu_mode := false
var low_graphics := true

var _cells_root: Node3D
var _coverage_root: Node3D
var _macros_root: Node3D
var _unique_root: Node3D
## Ремонтный каньон: свой загрузчик секций (CanyonDistrict), его объём исключён из слоёв.
var _canyon: Node3D
var _horizon_root: Node3D

var _delivery_cell: Vector3i = HOME_CELL
var _has_delivery := false
var _center: Vector3i = HOME_CELL
var _dirty := true
var _plan_pos := Vector3(INF, INF, INF)
var _plan_forward := Vector3.ZERO
var _plan_age := 0.0
var _view_forward := Vector3(0.0, 0.0, -1.0)
var _last_spectator := false
var _support_checked := Vector3i(999999, 999999, 999999)

var _startup_loads: Array[String] = []
var _startup_assets: Array[Resource] = []
var _skyline_wait_start_usec := 0
var _landmark_job: _UniqueLOD.HorizonJob
var _horizon_pending := true
var _horizon_job: _Batch.MeshCommit
var _horizon_tick := 0
var _load_total := 0
var _resume_player_physics := false
var _resume_player_input := false
## Время работы стриминга в последнем кадре и худшее за сессию (мс) — для профилирования.
var last_work_ms := 0.0
var slowest_work_ms := 0.0


func _ready() -> void:
	add_to_group("world_streamer")
	add_to_group("dynamic_lights")
	add_to_group("chunk_manager")
	_cells_root = _make_root("Cells")
	_coverage_root = _make_root("BaseCoverage")
	_macros_root = _make_root("Macroblocks")
	_unique_root = _make_root("UniqueMegastructures")
	cells = _CellLayer.new(_cells_root, _coverage_root)
	macros = _MacroLayer.new(_macros_root)
	built_cells = cells.entries
	built_macros = macros.nodes
	cells.pinned = protected_cells
	_landmark_job = _UniqueLOD.HorizonJob.new(_unique_root, false, [], 250.0)
	protected_cells[HOME_CELL] = true
	_canyon = _CanyonDistrict.new()
	add_child(_canyon)
	call_deferred("_initialise_stream")


func _make_root(node_name: String) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	add_child(node)
	return node


func _initialise_stream() -> void:
	load("res://core/GraphicsProfile.gd").apply("low" if low_graphics else "high", get_tree())
	_resolve_player()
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
	_replan(true)


# ---------------------------------------------------------------- кадр

func _process(delta: float) -> void:
	if cells == null:
		return
	var started := Time.get_ticks_usec()
	var deadline := started + (Cfg.FRAME_BUDGET_USEC if stream_ready else Cfg.STARTUP_BUDGET_USEC)
	_resolve_player()
	_update_horizon_follow()
	if player != null:
		var current := cell_for_position(player.global_position)
		if stream_ready:
			JournalManager.record_visit(current)
		# Опора нужна и во время заставки: тесты и сюжет могут переставить курьера до старта.
		_ensure_support(current)
		_canyon.ensure_at(player.global_position)
	_plan_age += delta
	_replan(false)
	var light_budget := Cfg.LIGHT_BUDGET_USEC if stream_ready else Cfg.STARTUP_BUDGET_USEC / 2
	cells.step_light(mini(deadline, Time.get_ticks_usec() + light_budget))
	macros.step_light(mini(deadline, Time.get_ticks_usec() + light_budget))
	_horizon_tick += 1
	if not stream_ready or _horizon_tick % 3 == 0:
		_step_horizon(mini(deadline, Time.get_ticks_usec() + 4000))
	if player != null and Time.get_ticks_usec() < deadline:
		_canyon.step(player.global_position, mini(deadline, Time.get_ticks_usec() + Cfg.CANYON_BUDGET_USEC))
	# Макрослою — гарантированная доля, ячейкам — остаток, затем остаток снова макрослою.
	if stream_ready or not _startup_world_ready():
		var remaining := deadline - Time.get_ticks_usec()
		macros.step_heavy(Time.get_ticks_usec() + int(float(remaining) * Cfg.MACRO_SHARE))
		cells.step_heavy(deadline)
		macros.step_heavy(deadline)
	last_work_ms = float(Time.get_ticks_usec() - started) / 1000.0
	if stream_ready:
		slowest_work_ms = maxf(slowest_work_ms, last_work_ms)
	else:
		_try_finish_startup()
	if is_settled():
		_load_total = 0


func _replan(force: bool) -> void:
	var focus := player.global_position if player != null else _Grid.node_pos(_center)
	var forward := _camera_forward()
	var spectator: bool = player != null and player.get("spectator_mode") == true
	if spectator != _last_spectator:
		_last_spectator = spectator
		_dirty = true
	var moved := focus.distance_to(_plan_pos) >= Cfg.REEVALUATE_DISTANCE
	if not force and not _dirty and not moved and _plan_age < Cfg.REEVALUATE_INTERVAL:
		# Поворот камеры меняет только порядок очереди, не набор чанков.
		if forward.dot(_plan_forward) < Cfg.REEVALUATE_VIEW_DOT:
			_plan_forward = forward
			cells.reprioritize(focus, forward)
			macros.reprioritize(focus, forward)
		return
	_dirty = false
	_plan_pos = focus
	_plan_forward = forward
	_plan_age = 0.0
	_center = cell_for_position(focus)
	cells.full_scale = 1.0 if low_graphics else Cfg.CELL_HIGH_GRAPHICS_FULL_SCALE
	cells.extra_required = _extra_required_cells()
	cells.plan(focus, forward)
	macros.plan(focus, forward)
	_load_total = maxi(_load_total, pending_count())


## Терминальные площадки у границ мира и вертикальный захват наблюдателя.
func _extra_required_cells() -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var backbone := _Grid.snap_backbone(_center)
	var bounds := _Grid.vertical_backbone_bounds()
	for terminal_y in [bounds.x, bounds.y]:
		if absi(backbone.y - terminal_y) <= _Grid.BACKBONE_STEP.y * 4:
			out.append(Vector3i(backbone.x, terminal_y, backbone.z))
	if vertical_capture_enabled and _last_spectator:
		out.append_array(vertical_span_cells(_center))
	return out


## Курьер не должен стоять над непостроенным полом (телепорт, крюк, быстрый бег).
func _ensure_support(current: Vector3i) -> void:
	if current == _support_checked:
		return
	_support_checked = current
	for cell in [_Grid.snap_backbone(current), current]:
		if _CellLayer.in_world(cell) and cells.lod_of(cell) > Cfg.SIMPLE:
			cells.ensure_now(cell, Cfg.SIMPLE)


func _resolve_player() -> void:
	if player == null:
		player = get_tree().get_first_node_in_group("player_courier") as Node3D


func _camera_forward() -> Vector3:
	if player == null:
		return _view_forward
	var camera := player.get_node_or_null("Head/Camera3D") as Camera3D
	var direction := -camera.global_transform.basis.z if camera != null else -player.global_transform.basis.z
	direction.y = 0.0
	if direction.length_squared() > 0.0001:
		_view_forward = direction.normalized()
	return _view_forward


# ---------------------------------------------------------------- старт

func _try_finish_startup() -> void:
	_poll_asset_loads()
	if not _startup_loads.is_empty() or _landmark_job != null:
		return
	if not _startup_world_ready():
		return
	_set_skyline_boost(true)
	if not _skyline_ready_for_startup():
		return
	_set_skyline_boost(false)
	_startup_assets.clear()
	stream_ready = true
	_support_checked = Vector3i(999999, 999999, 999999)
	if is_instance_valid(player):
		player.set_physics_process(_resume_player_physics)
		player.set_process_unhandled_input(_resume_player_input)


## Ближний мир вокруг текущей позиции курьера готов. Пока ждём горизонт, кадры отдаются ему
## (у него свой бюджет), а не дальним ячейкам; если курьера переставили — достраиваем снова.
func _startup_world_ready() -> bool:
	return cells.light_pending() == 0 		and not cells.has_pending_within(Cfg.STARTUP_CELL_RADIUS) 		and not macros.has_pending_within(Cfg.STARTUP_MACRO_RADIUS)


func _poll_asset_loads() -> void:
	for i in range(_startup_loads.size() - 1, -1, -1):
		var path := _startup_loads[i]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		if status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			var resource := ResourceLoader.load_threaded_get(path)
			if resource != null:
				_startup_assets.append(resource)
		_startup_loads.remove_at(i)


func _set_skyline_boost(enabled: bool) -> void:
	var districts := _unique_root.get_node_or_null("PostalDistricts") if _unique_root != null else null
	if districts != null and "startup_boost" in districts:
		districts.set("startup_boost", enabled)


## Грубое кольцо горизонта должно существовать до того, как игрок сможет оглядеться.
## Жёсткий предел не даёт медленному GPU превратить это в бесконечную заставку.
func _skyline_ready_for_startup() -> bool:
	var districts := _unique_root.get_node_or_null("PostalDistricts") if _unique_root != null else null
	if districts == null or not districts.has_method("is_settled"):
		return true
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var visible_limit: float = camera.far if camera != null else INF
	if bool(districts.call("is_settled", visible_limit)):
		return true
	if _skyline_wait_start_usec == 0:
		_skyline_wait_start_usec = Time.get_ticks_usec()
	return Time.get_ticks_usec() - _skyline_wait_start_usec > Cfg.STARTUP_SKYLINE_CAP_USEC


# ---------------------------------------------------------------- горизонт

func _step_horizon(deadline: int) -> void:
	if _landmark_job != null:
		if _landmark_job.step(deadline):
			_landmark_job = null
			_update_horizon_follow()
	elif _horizon_pending:
		_horizon_pending = false
		_build_distant_horizon()
		_update_horizon_follow()
	elif _horizon_job != null:
		if _horizon_job.step(maxi(1, deadline - Time.get_ticks_usec())):
			_horizon_job = null


## Глубинные мегабалки под шахтами бездны: взгляд вниз видит слои конструкции.
func _build_distant_horizon() -> void:
	if _horizon_root != null:
		return
	_horizon_root = Node3D.new()
	_horizon_root.name = "DistantHorizon"
	add_child(_horizon_root)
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


# ---------------------------------------------------------------- публичный API

func pending_count() -> int:
	return cells.pending_count() + macros.pending_count() + int(_landmark_job != null) + int(_horizon_pending or _horizon_job != null) + int(not _canyon_settled())


func _canyon_settled() -> bool:
	return player == null or (_canyon as _CanyonDistrict).is_settled_at(player.global_position)


## Вся текущая работа сделана (для тестов и захвата кадров).
func is_settled() -> bool:
	return stream_ready and pending_count() == 0 and not _dirty and not cells.has_deferred() and not macros.has_deferred()


func loading_snapshot() -> Dictionary:
	var pending := pending_count() + int(not stream_ready)
	var total := maxi(maxi(_load_total, pending), 1)
	var complete := pending == 0
	var phase := "ГОТОВО"
	if not stream_ready:
		phase = "КАРКАС РАЙОНА"
	elif not cells.is_idle():
		phase = "ЯЧЕЙКИ"
	elif not macros.is_idle():
		phase = "МАКРОБЛОКИ"
	elif not complete:
		phase = "ГОРИЗОНТ"
	return {"pending": pending, "total": total, "progress": 1.0 if complete else clampf(1.0 - float(pending) / float(total), 0.0, 0.99), "phase": phase, "complete": complete}


## Сводка по уровням детализации — удобно выводить в отладочный HUD.
func debug_stats() -> Dictionary:
	var by_lod := {}
	for lod in cells.lods.values():
		var name: String = Cfg.LOD_NAMES[int(lod)]
		by_lod[name] = int(by_lod.get(name, 0)) + 1
	var macro_lod := {}
	for lod in macros.lods.values():
		var name: String = Cfg.LOD_NAMES[int(lod)]
		macro_lod[name] = int(macro_lod.get(name, 0)) + 1
	return {"cells": by_lod, "macros": macro_lod, "pending": pending_count(), "work_ms": last_work_ms, "slowest_ms": slowest_work_ms, "cell_stats": cells.stats, "macro_stats": macros.stats, "cached_cells": cells.cache_size(), "cached_macros": macros.cache_size()}


func set_vertical_capture_enabled(enabled: bool) -> void:
	if vertical_capture_enabled == enabled:
		return
	vertical_capture_enabled = enabled
	_dirty = true


func cell_for_position(pos: Vector3) -> Vector3i:
	return Vector3i(
		roundi(pos.x / _Grid.CELL_SIZE.x),
		floori((pos.y + 0.5) / _Grid.CELL_SIZE.y),
		roundi(pos.z / _Grid.CELL_SIZE.z))


static func vertical_span_cells(center: Vector3i) -> Array[Vector3i]:
	var bounds := _Grid.vertical_backbone_bounds()
	var base := _Grid.snap_backbone(center)
	var result: Array[Vector3i] = []
	for y in range(bounds.x, bounds.y + _Grid.BACKBONE_STEP.y, _Grid.BACKBONE_STEP.y):
		result.append(Vector3i(base.x, y, base.z))
	return result


func nearest_safe_node(pos: Vector3) -> Vector3:
	var c := cell_for_position(pos)
	var step := _Grid.BACKBONE_STEP
	var bounds := _Grid.vertical_backbone_bounds()
	# Падение за дно/потолок не должно округляться в ярус вне мира.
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
	ensure_cell_now(candidates[0])
	return _Grid.node_pos(candidates[0]) + Vector3.UP * SAFE_LIFT


func ensure_destination(cell: Vector3i) -> Vector3:
	_delivery_cell = cell
	_has_delivery = true
	register_receiving_cell(cell)
	ensure_cell_now(_Grid.snap_backbone(cell))
	ensure_cell_now(cell)
	return _Grid.node_pos(cell) + Vector3.UP * SAFE_LIFT


## Синхронно построить ячейку (не хуже SIMPLE). Для телепортов и тестов.
func ensure_cell_now(cell: Vector3i) -> void:
	if _CellLayer.in_world(cell):
		cells.ensure_now(cell, Cfg.SIMPLE)


## Старое имя, используется инструментами в tools/.
func _ensure_cell(cell: Vector3i) -> void:
	ensure_cell_now(cell)


func get_delivery_cell() -> Vector3i:
	return _delivery_cell if _has_delivery else HOME_CELL


func get_player_cell() -> Vector3i:
	if player == null:
		return _center
	return cell_for_position(player.global_position)


func register_receiving_cell(cell: Vector3i) -> void:
	if protected_cells.has(cell):
		return
	protected_cells[cell] = true
	_dirty = true


func signature() -> String:
	var keys := built_cells.keys()
	keys.sort()
	var parts: PackedStringArray = []
	for k in keys:
		var e: Dictionary = built_cells[k]
		if not e.has("stats"):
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


# ---------------------------------------------------------------- графика

func set_graphics_low(enabled: bool) -> void:
	if low_graphics != enabled:
		_dirty = true
	low_graphics = enabled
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


func _exit_tree() -> void:
	# Недостроенные чанки живут вне дерева — их нужно освободить явно.
	if cells != null:
		cells.cancel_job()
		cells.free_cache()
	if macros != null:
		macros.cancel_job()
		macros.free_cache()
