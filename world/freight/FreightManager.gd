extends Node3D
## Отдельный слой фоновой работы: чанк отдаёт места, а тяжёлая сцена загружается асинхронно.

const Post := preload("res://world/freight/FreightPost.gd")
const Sites := preload("res://world/freight/FreightSites.gd")
const Plan := preload("res://world/city/CityPlan.gd")
const PORTER_SCENE := "res://addons/megapost_carrier/Carrier.tscn"
const LOAD_DISTANCE := 150.0
const KEEP_DISTANCE := 190.0
const SIM_DISTANCE := 105.0
const SIM_KEEP_DISTANCE := 130.0
const MAX_POSTS := 2
const REFRESH := 0.30

@export var player: Node3D
@export var streamer: Node

var _active: Dictionary[Vector3i, Post] = {}
var _timer := 0.0
var _requested := false
var _load_failed := false
var _carrier_scene: PackedScene
var _marker: Label3D
var _marked: Dictionary = {}


func _ready() -> void:
	add_to_group(&"freight_manager")


func _process(delta: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(streamer):
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = REFRESH
	var pos := player.global_position
	var low := bool(streamer.get("low_graphics"))
	var sites: Array[Dictionary] = streamer.call("streamed_freight_sites")
	var candidates: Array[Dictionary] = []
	for site: Dictionary in sites:
		var id: Vector3i = site.id
		var from: Vector3 = site.origin
		var d := pos.distance_to(from)
		var exists := _active.has(id)
		if d <= (KEEP_DISTANCE if exists else LOAD_DISTANCE):
			candidates.append({"site": site, "distance": d, "score": d - (45.0 if exists else 0.0)})
	candidates.sort_custom(_nearer)
	var wanted: Dictionary = {}
	for i in mini(MAX_POSTS, candidates.size()):
		var entry: Dictionary = candidates[i]
		wanted[entry.site.id] = entry
	for id: Vector3i in _active.keys():
		if not wanted.has(id):
			_active[id].queue_free()
			_active.erase(id)
		else:
			var post := _active[id]
			var radius := SIM_KEEP_DISTANCE if post.simulating else SIM_DISTANCE
			post.set_simulating(float(wanted[id].distance) <= radius)
			post.carrier.set_city_visual_detail(low, post.carrier.global_position.distance_to(pos))
	if not wanted.is_empty() and _try_load():
		# Не инстанцировать несколько машин в один кадр при подлёте к новому блоку.
		for id: Vector3i in wanted:
			if not _active.has(id):
				_spawn(wanted[id], low)
				break
	if is_instance_valid(_marker):
		_marker.text = "ГРУЗОВОЙ ПОСТ\n%d м" % roundi(pos.distance_to(_marked.origin))


func _nearer(a: Dictionary, b: Dictionary) -> bool:
	if not is_equal_approx(float(a.score), float(b.score)):
		return float(a.score) < float(b.score)
	return (a.site.id as Vector3i) < (b.site.id as Vector3i)


func _try_load() -> bool:
	if _carrier_scene != null:
		return true
	if _load_failed:
		return false
	if not _requested:
		var err := ResourceLoader.load_threaded_request(PORTER_SCENE, "PackedScene")
		if err != OK:
			_load_failed = true
			push_error("Не удалось запросить сцену Носильщика: %s" % error_string(err))
			return false
		_requested = true
		return false
	match ResourceLoader.load_threaded_get_status(PORTER_SCENE):
		ResourceLoader.THREAD_LOAD_LOADED:
			_carrier_scene = ResourceLoader.load_threaded_get(PORTER_SCENE) as PackedScene
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_load_failed = true
			push_error("Не удалось загрузить сцену Носильщика: " + PORTER_SCENE)
	return _carrier_scene != null


func _spawn(entry: Dictionary, low: bool) -> void:
	var site: Dictionary = entry.site
	var id: Vector3i = site.id
	var post := Post.new()
	post.name = "FreightPost_%d_%d_%d" % [id.x, id.y, id.z]
	post.configure(site, _carrier_scene)
	add_child(post)
	post.carrier.set_city_visual_detail(low, post.carrier.global_position.distance_to(player.global_position))
	post.set_simulating(float(entry.distance) <= SIM_DISTANCE)
	_active[id] = post


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_O, KEY_F10]:
		var gm := get_node_or_null("/root/GameManager")
		if gm != null and bool(gm.call("is_modal_open")):
			return
		_toggle_locator()
		get_viewport().set_input_as_handled()


func _toggle_locator() -> void:
	if is_instance_valid(_marker):
		_marker.queue_free()
		_marker = null
		_marked = {}
		return
	if not is_instance_valid(player):
		return
	_marked = _nearest_site(player.global_position)
	var message := "Грузовых постов поблизости нет"
	if not _marked.is_empty():
		var id: Vector3i = _marked.id
		var origin: Vector3 = _marked.origin
		var d := roundi(origin.distance_to(player.global_position))
		message = "Грузовой пост: участок (%d, %d), ярус %d, %d м" % [id.x, id.z, id.y, d]
		_marker = Label3D.new()
		_marker.name = "FreightLocator"
		_marker.text = "ГРУЗОВОЙ ПОСТ\n%d м" % d
		_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_marker.fixed_size = true
		_marker.no_depth_test = true
		_marker.font_size = 38
		_marker.pixel_size = 0.0018
		_marker.outline_size = 8
		_marker.modulate = Color("#ffcc84")
		add_child(_marker)
		_marker.global_position = origin + Vector3.UP * 8.0
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		gm.emit_signal(&"status_message", message)


func _nearest_site(pos: Vector3) -> Dictionary:
	var lot := Plan.lot_of(pos)
	var tier := clampi(Plan.tier_of(pos.y), Plan.C.TIER_MIN, Plan.C.TIER_MAX)
	var best := {}
	var best_score := INF
	for z in range(-3, 4):
		for x in range(-3, 4):
			for t in range(maxi(tier - 2, Plan.C.TIER_MIN), mini(tier + 2, Plan.C.TIER_MAX) + 1):
				var site := Sites.at(lot + Vector2i(x, z), t)
				if site.is_empty():
					continue
				var origin: Vector3 = site.origin
				# При равном пути удобнее попасть на площадку своего яруса по галерее.
				var score := origin.distance_to(pos) + 65.0 * absi(t - tier)
				if score < best_score:
					best_score = score
					best = site
	return best
