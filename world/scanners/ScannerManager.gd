class_name ScannerManager
extends Node3D
## Летающие сканеры: 6 машин на сектор 1000x1000 м в каждой вертикальной полосе (4 яруса).
## Позиции детерминированы (сектор, полоса, номер), стоят в каньонах, не в башнях.
## F4 — локатор ближайшего сканера (подсказка в статус-строке).

const SCANNER := preload("res://world/scanners/ScannerUnit.gd")
const CITY_PLAN := "res://world/city/CityPlan.gd"
var P: Script
const SECTOR := 1000.0
const PER_SECTOR := 6
const LOAD_RADIUS := 760.0
const UNLOAD_RADIUS := 920.0
const CLEARANCE := 40.0
const TRIES := 14
## Спавн остаётся пустым: сканеры появляются только после ухода игрока от точки старта.
const SPAWN_CLEAR := 150.0

@export var player: Node3D
## Optional inspector override. The default mesh is streamed after the courier's district is ready.
@export var scanner_scene: PackedScene
const DEFAULT_MODEL := "res://assets/models/scanner/service/scanner_service.gltf"
var _model_requested := false
var _model_failed := false

var _active: Dictionary = {}    # String -> ScannerUnit
var _anchors: Dictionary = {}   # String -> Vector3 (Vector3.INF = нет места)
var _timer := 0.0
var _spawn_pos := Vector3.INF
var _spawn_left := false
var _streamer: Node


func _ready() -> void:
	# В автономной мастерской нет городской сетки. В игре используем тот же CityPlan.
	if not ResourceLoader.exists(CITY_PLAN):
		set_process(false)
		return
	P = load(CITY_PLAN) as Script
	add_to_group("scanner_manager")
	_timer = 0.5


func _process(delta: float) -> void:
	if player == null:
		player = get_tree().get_first_node_in_group("player_courier") as Node3D
		if player == null:
			return
	if _streamer == null:
		_streamer = get_tree().get_first_node_in_group("world_streamer")
	if _spawn_pos == Vector3.INF:
		_spawn_pos = player.global_position
	elif not _spawn_left and player.global_position.distance_to(_spawn_pos) > SPAWN_CLEAR:
		_spawn_left = true
	if _streamer != null and not bool(_streamer.get("stream_ready")):
		return
	if not _model_ready():
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 1.0
	_reconcile()


func get_scanner_model_path() -> String:
	return scanner_scene.resource_path if scanner_scene else DEFAULT_MODEL


func _model_ready() -> bool:
	if scanner_scene: return true
	if _model_failed: return false
	if not _model_requested:
		_model_requested = true
		_model_failed = ResourceLoader.load_threaded_request(DEFAULT_MODEL, "PackedScene") != OK
		if _model_failed: push_error("Scanner model could not be queued: " + DEFAULT_MODEL)
		return false
	match ResourceLoader.load_threaded_get_status(DEFAULT_MODEL):
		ResourceLoader.THREAD_LOAD_LOADED:
			scanner_scene = ResourceLoader.load_threaded_get(DEFAULT_MODEL) as PackedScene
			return scanner_scene != null
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_model_failed = true
			push_error("Scanner model could not be loaded: " + DEFAULT_MODEL)
	return false


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F4:
		_locate()


func _key(sx: int, sz: int, band: int, i: int) -> String:
	return "%d_%d_%d_%d" % [sx, sz, band, i]


## Точка свободна: ни одна башня рядом (3x3 участка) не перекрывает её с запасом.
func _is_clear(p: Vector3) -> bool:
	var lot: Vector2i = P.lot_of(p)
	var xz := Vector2(p.x, p.z)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var l: Dictionary = P.lot(lot + Vector2i(dx, dz))
			if l.is_empty():
				continue
			var rect: Rect2 = P.rect_at(l, p.y)
			if rect.size != Vector2.ZERO and rect.grow(CLEARANCE).has_point(xz):
				return false
	return true


func _anchor(sx: int, sz: int, band: int, i: int) -> Vector3:
	var key := _key(sx, sz, band, i)
	if _anchors.has(key):
		return _anchors[key]
	var tier: int = clampi(band * 4 + int(P.h(sx, sz, band * 16 + i, 91) % 4), P.C.TIER_MIN, P.C.TIER_MAX)
	var y: float = P.tier_y(tier) + 22.0
	var found := Vector3.INF
	for t in TRIES:
		var fx: float = P.r(sx, sz, band * 16 + i, 100 + t * 2)
		var fz: float = P.r(sx, sz, band * 16 + i, 101 + t * 2)
		var c := Vector3((float(sx) + fx) * SECTOR, y, (float(sz) + fz) * SECTOR)
		if _is_clear(c):
			found = c
			break
	_anchors[key] = found
	return found


func _reconcile() -> void:
	var pp := player.global_position
	var band: int = P.tier_of(pp.y) >> 2
	var cx := floori(pp.x / SECTOR)
	var cz := floori(pp.z / SECTOR)
	for key in _active.keys():
		var u: Node3D = _active[key]
		if not is_instance_valid(u) or u.global_position.distance_to(pp) > UNLOAD_RADIUS:
			if is_instance_valid(u):
				u.queue_free()
			_active.erase(key)
	for sz in range(cz - 1, cz + 2):
		for sx in range(cx - 1, cx + 2):
			for i in PER_SECTOR:
				var key := _key(sx, sz, band, i)
				if _active.has(key):
					continue
				var a := _anchor(sx, sz, band, i)
				if a == Vector3.INF or a.distance_to(pp) > LOAD_RADIUS:
					continue
				if not _spawn_left and a.distance_to(_spawn_pos) < SPAWN_CLEAR:
					continue
				var unit: Node3D = SCANNER.new()
				unit.name = "Scanner_" + key
				add_child(unit)
				unit.call("configure", scanner_scene, player, a, sx * 31 + sz * 17 + i)
				_active[key] = unit


func _locate() -> void:
	if player == null:
		return
	var best: Node3D = null
	var best_d := INF
	for u: Node3D in _active.values():
		if is_instance_valid(u):
			var d := u.global_position.distance_to(player.global_position)
			if d < best_d:
				best_d = d
				best = u
	var msg := "Сканеры поблизости не найдены"
	if best != null:
		var to := best.global_position - player.global_position
		var flat := Vector3(to.x, 0.0, to.z)
		var fwd := -player.global_basis.z
		var ang := rad_to_deg(atan2(fwd.cross(flat).y, fwd.dot(flat)))
		var dir := "впереди"
		if ang > 135.0 or ang < -135.0:
			dir = "позади"
		elif ang > 45.0:
			dir = "слева"
		elif ang < -45.0:
			dir = "справа"
		msg = "Ближайший сканер: %d м, %s, высота %+d м" % [int(best_d), dir, int(to.y)]
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_signal("status_message"):
		gm.status_message.emit(msg)
	print(msg)


func debug_stats() -> Dictionary:
	return {"active": _active.size(), "anchors": _anchors.size(), "per_sector": PER_SECTOR}
