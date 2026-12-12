extends Node3D

const Loader = preload("res://world/interactables/ResidentialInteriorLoader.gd")
const Door = preload("res://world/interactables/ResidentialDoor.gd")
var room := {"interior_set": "reference_gallery", "seed": 0}
var _preparing := false
var _resources: Array[Resource] = []
var _builder: GDScript
var _items: Array = []
var _job: RefCounted
var _next := 0
var _timer: Timer

func _ready() -> void:
	set_process(false)
	_timer = Timer.new()
	_timer.wait_time = 0.5
	_timer.timeout.connect(_check_distance)
	add_child(_timer)
	_timer.start()

func _check_distance() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null and camera.global_position.distance_to(global_position) < 30.0:
		_timer.stop()
		_preparing = true
		Loader.request(self)

func _resources_ready(builder: GDScript, resources: Array[Resource]) -> void:
	if builder == null:
		_preparing = false
		push_error("Reference gallery resources could not load")
		return
	_builder = builder
	_resources = resources.duplicate()
	_items = builder.plan(room)
	set_process(true)

func _process(_delta: float) -> void:
	if Door._last_build_frame == Engine.get_process_frames():
		return
	Door._last_build_frame = Engine.get_process_frames()
	if _next == _items.size():
		_preparing = false
		set_process(false)
		for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			mesh.visibility_range_end = 38.0
			mesh.visibility_range_end_margin = 4.0
		return
	if _job == null:
		_job = _builder.begin_item(self, _items[_next], room)
		return
	var started := Time.get_ticks_usec()
	for i in 16:
		if _job.step(maxi(1, 2000 - (Time.get_ticks_usec() - started))):
			_job = null
			_next += 1
			break
		if Time.get_ticks_usec() - started >= 2000:
			break
