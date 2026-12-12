extends Node

const SCRIPT_PATH := "res://world/gen/ResidentialInterior.gd"
static var _active: WeakRef
var _clients: Array[WeakRef] = []
var _paths: Array[String] = [SCRIPT_PATH]
var _resources: Array[Resource] = []
var _builder: GDScript
var _index := 0
var _failed := false

static func request(door: Node) -> void:
	var loader: Node = _active.get_ref() if _active != null else null
	if loader == null:
		loader = load("res://world/interactables/ResidentialInteriorLoader.gd").new()
		_active = weakref(loader)
		door.get_tree().root.add_child(loader)
	for client: WeakRef in loader._clients:
		if client.get_ref() == door:
			return
	loader._clients.append(weakref(door))

func _ready() -> void:
	name = "ResidentialResourcePreparation"
	_failed = ResourceLoader.load_threaded_request(SCRIPT_PATH) != OK

func _process(_delta: float) -> void:
	if _builder != null:
		for client in _clients:
			var door: Node = client.get_ref()
			if door == null or not door._preparing:
				continue
			var needed: PackedStringArray = _builder.model_paths(door.room)
			needed.append_array(_builder.texture_paths(door.room))
			for path: String in needed:
				if not _paths.has(path):
					if ResourceLoader.load_threaded_request(path) == OK:
						_paths.append(path)
					else:
						_failed = true
	if _index < _paths.size():
		var path := _paths[_index]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		if status != ResourceLoader.THREAD_LOAD_LOADED:
			_failed = true
			_index += 1
			return
		var resource := ResourceLoader.load_threaded_get(path)
		_resources.append(resource)
		_index += 1
		if path == SCRIPT_PATH:
			_builder = resource
			var interested := false
			for client in _clients:
				var door: Node = client.get_ref()
				interested = interested or (door != null and door._preparing)
			if not interested:
				_complete()
				return
		return
	_complete()

func _complete() -> void:
	for client in _clients:
		var door: Node = client.get_ref()
		if door != null and door._preparing:
			var owned: Array[Resource] = []
			if not _failed:
				var needed: PackedStringArray = _builder.model_paths(door.room)
				needed.append_array(_builder.texture_paths(door.room))
				for resource in _resources:
					if resource == _builder or needed.has(resource.resource_path):
						owned.append(resource)
			door._resources_ready(null if _failed else _builder, owned)
	_active = null
	queue_free()
