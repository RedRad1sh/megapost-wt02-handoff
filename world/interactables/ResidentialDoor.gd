extends Node3D

const Batch = preload("res://core/WorldBatch.gd")
const Mats = preload("res://world/WorldMaterials.gd")
const Sign = preload("res://world/WorldSign.gd")
const Loader = preload("res://world/interactables/ResidentialInteriorLoader.gd")
static var _last_build_frame := -1

## The room is assembled while the courier approaches, so the door opens on finished furniture.
const PREPARE_RADIUS := 16.0
const RELEASE_RADIUS := 34.0
const WATCH_INTERVAL := 0.25

var room: Dictionary
var is_open := false
var is_animating := false
var _hinge: Node3D
var _interior: Node3D
var _occupancy: Area3D
var _watch: Timer
var _builder: GDScript
var _resources: Array[Resource] = []
var _job: RefCounted
var _items: Array = []
var _next_item := 0
var _preparing := false
var _open_requested := false

func _ready() -> void:
	set_process(false)

func configure(bounds: Dictionary, color: Color, number: String) -> void:
	room = bounds
	set_process(false)
	_hinge = Node3D.new()
	_hinge.name = "Hinge"
	_hinge.position.x = -0.525
	add_child(_hinge)
	var batch := Batch.new()
	batch.box(Vector3(0.525, 1.05, -0.08), Vector3(1.05, 2.1, 0.12), Mats.dark_steel(), true)
	batch.box(Vector3(0.525, 1.03, 0.015), Vector3(0.93, 2.02, 0.06), Mats.role("painted_dirty", 0.9, 0.25, color), false)
	for side: float in [-1.0, 1.0]:
		batch.box(Vector3(0.825, 1, side * 0.13 - 0.04), Vector3(0.035, 0.18, 0.05), Mats.steel(), false)
		batch.box(Vector3(0.525, 1.42, side * 0.10 - 0.04), Vector3(0.32, 0.055, 0.03), Mats.dark_steel(), false)
	batch.commit(_hinge)
	Sign.create(_hinge, number, Transform3D(Basis.IDENTITY, Vector3(0.805, 1.65, 0.09)), Vector2(0.23, 0.15), "UnitNumber" + number)
	_occupancy = Area3D.new()
	_occupancy.name = "Occupancy"
	_occupancy.collision_layer = 0
	_occupancy.collision_mask = 1
	_occupancy.monitoring = false
	var shape := BoxShape3D.new()
	shape.size = Vector3(room.right - room.left, room.height, 4.32)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3((room.left + room.right) * 0.5, room.height * 0.5, -1.71)
	_occupancy.add_child(cs)
	add_child(_occupancy)
	_watch = Timer.new()
	_watch.name = "ProximityWatch"
	_watch.wait_time = WATCH_INTERVAL
	_watch.autostart = true
	_watch.timeout.connect(_watch_courier)
	add_child(_watch)

func get_prompt_text() -> String:
	return "[E] Закрыть дверь" if is_open else "[E] Открыть дверь"

func interact_with_courier() -> void:
	if is_animating:
		return
	if is_open:
		if not _threshold_occupied():
			_animate(false)
	elif _interior != null and not _preparing:
		_animate(true)
	else:
		_open_requested = true
		prepare_interior()

## Starts assembling furniture in the background; safe to call repeatedly.
func prepare_interior() -> void:
	if _preparing or _interior != null:
		return
	_preparing = true
	_occupancy.set_deferred("monitoring", true)
	_next_item = 0
	Loader.request(self)

func is_prepared() -> bool:
	return _interior != null and not _preparing

func _watch_courier() -> void:
	var courier := get_tree().get_first_node_in_group("player_courier") as Node3D
	if courier == null:
		return
	var distance := courier.global_position.distance_to(global_position)
	if distance < PREPARE_RADIUS:
		prepare_interior()
	elif distance > RELEASE_RADIUS and not is_open and not is_animating:
		if _interior != null or _preparing:
			_release_interior()

func _resources_ready(builder: GDScript, resources: Array[Resource]) -> void:
	if builder == null:
		_release_interior()
		push_error("Residential interior resources could not be loaded")
		return
	_builder = builder
	_resources = resources.duplicate()
	_items = _builder.plan(room)
	_interior = Node3D.new()
	_interior.name = "Interior"
	_interior.set_meta("interaction_boundary", true)
	add_child(_interior)
	set_process(true)

func _process(_delta: float) -> void:
	if _last_build_frame == Engine.get_process_frames():
		return
	if _next_item < _items.size():
		_last_build_frame = Engine.get_process_frames()
		if _job == null:
			_job = _builder.begin_item(_interior, _items[_next_item], room)
			return
		var started := Time.get_ticks_usec()
		for step in 16:
			if _job.step(maxi(1, 2000 - (Time.get_ticks_usec() - started))):
				_job = null
				_next_item += 1
				break
			if Time.get_ticks_usec() - started >= 2000:
				break
		return
	_preparing = false
	set_process(false)
	if has_meta("residential"):
		load("res://world/city/CityParts.gd").set_layer(self, 2)
	if _open_requested:
		_open_requested = false
		_animate(true)

func _animate(open: bool) -> void:
	is_open = open
	is_animating = true
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_hinge, "rotation:y", PI * 0.5 if open else 0.0, 0.45)
	tween.tween_callback(func(): is_animating = false)

func _threshold_occupied() -> bool:
	for body in _occupancy.get_overlapping_bodies():
		if body is CharacterBody3D:
			var point := to_local(body.global_position)
			if absf(point.x) < 1.0 and point.z > -1.5 and point.z < 0.7:
				return true
	return false

func _release_interior() -> void:
	if _interior != null:
		remove_child(_interior)
		_interior.queue_free()
		_interior = null
	_occupancy.set_deferred("monitoring", false)
	_job = null
	_resources.clear()
	_builder = null
	_items.clear()
	_preparing = false
	_open_requested = false
	set_process(false)
