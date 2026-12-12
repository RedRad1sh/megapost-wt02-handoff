extends Node3D
## Один пост вблизи курьера. Риг загружается только при приближении к активной площадке.

const Encounter := preload("res://world/warden/WardenEncounter.gd")
const Sites := preload("res://world/warden/WardenSites.gd")
const SCENE_PATH := "res://addons/megapost_warden/Warden.tscn"
const LOAD_DISTANCE := 68.0
const KEEP_DISTANCE := 96.0
const WAKE_DISTANCE := 58.0
const SLEEP_DISTANCE := 67.0
const REFRESH := 0.25

@export var player: Node3D
@export var streamer: Node

var _actor: CharacterBody3D
var _brain: Encounter
var _site: Dictionary = {}
var _timer := 0.0
var _awake := false
static var _request_pending := false
var _load_failed := false
var _marker: Label3D
var _marked := Vector3.ZERO


func _ready() -> void:
	add_to_group(&"warden_manager")


func _process(delta: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(streamer):
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = REFRESH
	var pos := player.global_position
	if is_instance_valid(_marker):
		_marker.text = "НАДЗИРАТЕЛЬ 781\n%d м" % roundi(pos.distance_to(_marked))
	var sites: Array[Dictionary] = streamer.call("streamed_warden_sites")
	var choice := {}
	var best := LOAD_DISTANCE
	var still_streamed := false
	for site: Dictionary in sites:
		var home: Vector3 = site.origin
		var distance := pos.distance_to(home)
		if not _site.is_empty() and _site.id == site.id:
			still_streamed = true
		if distance < best:
			best = distance
			choice = site
	if is_instance_valid(_actor):
		var home: Vector3 = _site.origin
		var distance := pos.distance_to(_actor.global_position)
		if not still_streamed or (pos.distance_to(home) > KEEP_DISTANCE and distance > SLEEP_DISTANCE):
			_actor.queue_free()
			_actor = null
			_brain = null
			_site = {}
			_awake = false
			return
		_set_awake(distance <= (SLEEP_DISTANCE if _awake else WAKE_DISTANCE))
		return
	if _request_pending:
		var status := ResourceLoader.load_threaded_get_status(SCENE_PATH)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_request_pending = false
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var scene := ResourceLoader.load_threaded_get(SCENE_PATH) as PackedScene
			if scene != null and not choice.is_empty():
				_spawn(scene, choice, best)
		elif status == ResourceLoader.THREAD_LOAD_FAILED:
			ResourceLoader.load_threaded_get(SCENE_PATH)
			_load_failed = true
			push_error("Надзиратель 781: сцена не загрузилась")
		return
	if not choice.is_empty() and not _load_failed:
		var error := ResourceLoader.load_threaded_request(SCENE_PATH, "PackedScene", false)
		_request_pending = error == OK
		_load_failed = not _request_pending
		if _load_failed:
			push_error("Надзиратель 781: %s" % error_string(error))


func _spawn(scene: PackedScene, site: Dictionary, distance: float) -> void:
	_actor = scene.instantiate() as CharacterBody3D
	if _actor == null:
		_load_failed = true
		return
	_site = site
	_actor.name = "Warden781"
	_actor.position = to_local((site.origin as Vector3) + Vector3.UP * 0.04)
	var dir: Vector3 = site.axis
	_actor.rotation.y = atan2(dir.x, dir.z)
	_brain = Encounter.new()
	_brain.name = "Encounter"
	_brain.site = site
	_actor.add_child(_brain)
	# Set a pose even if we freeze it just outside the simulation radius.
	add_child(_actor)
	var anims := _actor.find_children("*", "AnimationPlayer", true, false)
	if not anims.is_empty():
		(anims[0] as AnimationPlayer).advance(0.0)
	_set_awake(distance <= WAKE_DISTANCE)


func _set_awake(on: bool) -> void:
	_awake = on
	if not _brain.actor.is_defeated: _actor.set_physics_process(on)
	_brain.set_awake(on)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Y):
		return
	var gm := get_node_or_null("/root/GameManager")
	if not is_instance_valid(player) or (gm != null and gm.has_method("is_modal_open") and gm.call("is_modal_open")):
		return
	get_viewport().set_input_as_handled()
	if is_instance_valid(_marker):
		_marker.queue_free()
		_marker = null
		return
	var site := _locator_site(player.global_position)
	if site.is_empty():
		if gm != null and gm.has_signal(&"status_message"):
			gm.emit_signal(&"status_message", "Постов Надзирателя поблизости нет")
		return
	_marked = site.origin
	var id: Vector3i = site.id
	_marker = Label3D.new()
	_marker.name = "WardenLocator"
	_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker.fixed_size = true
	_marker.no_depth_test = true
	_marker.font_size = 36
	_marker.pixel_size = 0.0018
	_marker.outline_size = 8
	_marker.modulate = Color("#abbfc2")
	var distance := roundi(player.global_position.distance_to(_marked))
	_marker.text = "НАДЗИРАТЕЛЬ 781\n%d м" % distance
	add_child(_marker)
	_marker.global_position = _marked + Vector3.UP * 5.0
	if gm != null and gm.has_signal(&"status_message"):
		gm.emit_signal(&"status_message", "Надзиратель 781: участок (%d, %d), ярус %d, %d м" % [id.x, id.z, id.y, distance])


func _locator_site(pos: Vector3) -> Dictionary:
	if Sites.Plan == null:
		return _site
	var lot: Vector2i = Sites.Plan.lot_of(pos)
	var tier: int = Sites.Plan.tier_of(pos.y)
	if lot == Vector2i.ZERO and tier == Sites.TRIAL.y:
		return Sites.at(Vector2i(Sites.TRIAL.x, Sites.TRIAL.z), tier)
	if is_instance_valid(_actor):
		return _site
	var best := {}
	var score := INF
	for z in range(-3, 4):
		for x in range(-3, 4):
			for t in range(maxi(tier - 2, Sites.Plan.C.TIER_MIN), mini(tier + 2, Sites.Plan.C.TIER_MAX) + 1):
				var site := Sites.at(lot + Vector2i(x, z), t)
				if site.is_empty():
					continue
				var home: Vector3 = site.origin
				var d := pos.distance_to(home) + 80.0 * absi(t - tier)
				if d < score:
					score = d
					best = site
	return best
