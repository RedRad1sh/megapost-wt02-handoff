extends RefCounted
## Мебель и почтовые интерьеры не участвуют в готовности опоры или старте города.

const Parts := preload("res://world/city/CityParts.gd")
const Props := preload("res://world/city/PropLib.gd")
const Worker := preload("res://world/interior_staff/InteriorWorker.gd")
const STAFF_ENTER := 54.0
const STAFF_KEEP := 70.0
const STAFF_LIMIT := 3
const PROP_ENTER := 105.0
const ROOM_ENTER := 125.0
const KEEP := 35.0
const PROP_LIMIT := 28
const REFRESH := 0.25

# Один запрос на игру; при перезагрузке мира следующий экземпляр заберёт ответ.
static var _request := ""
var _timer := 0.0
var _wanted: Array[Dictionary] = []
var _live: Dictionary = {}  # key -> Node3D
var _assets: Dictionary = {}  # путь -> меши или PackedScene, только в зоне игрока
var _failed: Dictionary = {}


func step(delta: float, focus: Vector3, chunks: Dictionary) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = REFRESH
		_refresh(focus, chunks)
	if not _request.is_empty():
		_poll()
		return
	for entry in _wanted:
		var key: String = entry.key
		var holder: Node3D = entry.holder
		if not is_instance_valid(holder) or holder.is_queued_for_deletion():
			continue
		if is_instance_valid(_live.get(key)) or _failed.has(entry.path):
			continue
		if entry.has("support_key") and not is_instance_valid(_live.get(entry.support_key)):
			continue
		if _assets.has(entry.path):
			_install(entry)
		else:
			if not _available(entry.path):
				_fail(entry.path)
				return
			_request = entry.path
			var error := ResourceLoader.load_threaded_request(_request, "PackedScene", false)
			if error != OK:
				_fail(_request)
				_request = ""
		return


# При неполной установке сам файл комнаты может существовать без модели.
# Проверяем только до первого запроса. Для импортированных GLB учитываем remap.
static func _available(path: String) -> bool:
	if not ResourceLoader.exists(path):
		return false
	if path.begins_with("res://world/postal_interiors/") and path.ends_with(".tscn"):
		for dependency in ResourceLoader.get_dependencies(path):
			var file := dependency.split("::")[-1]
			if file.ends_with(".glb") and not ResourceLoader.exists(file):
				return false
	return true


func _refresh(focus: Vector3, chunks: Dictionary) -> void:
	var groups: Array[Dictionary] = []
	var workers: Array[Dictionary] = []
	var room := {}
	var room_score := INF
	for item: Dictionary in chunks.values():
		var chunk: Node3D = item.node
		if not is_instance_valid(chunk) or chunk.is_queued_for_deletion():
			continue
		var specs: Array = chunk.get_meta(&"near_prop_sets", [])
		for i in specs.size():
			var spec: Dictionary = specs[i]
			var key := "%d_%d" % [chunk.get_instance_id(), i]
			var d := _distance(spec.bounds, focus)
			var kept := _live.has(key)
			if d <= PROP_ENTER + (KEEP if kept else 0.0):
				var path: String = Props.items()[spec.id].glb
				if not _failed.has(path):
					groups.append({"key": key, "holder": chunk, "spec": spec,
						"path": path, "score": d - (12.0 if kept else 0.0)})
		for site: Dictionary in chunk.get_meta(&"interior_staff_sites", []):
			var key := "worker_%d_%s" % [chunk.get_instance_id(), site.id]
			var actor := _live.get(key) as Worker
			var distance := focus.distance_to((site.xf as Transform3D).origin)
			if distance <= (STAFF_KEEP if is_instance_valid(actor) else STAFF_ENTER):
				if is_instance_valid(actor):
					actor.update_range(distance)
				workers.append({"key": key, "holder": chunk, "site": site, "path": site.path,
					"support_key": "%d_%d" % [chunk.get_instance_id(), site.prop_index],
					"score": distance - (8.0 if is_instance_valid(actor) else 0.0)})
		for mount: Dictionary in chunk.get_meta(&"near_postal_mounts", []):
			var holder: Node3D = mount.holder
			if not is_instance_valid(holder) or _failed.has(mount.path):
				continue
			var key := "room_%d" % holder.get_instance_id()
			var d := _distance(mount.bounds, focus)
			var kept := _live.has(key)
			# Не отбирать интерьер, пока игрок в нём или у входа.
			var score := d - (45.0 if kept else 0.0) - (1000.0 if d < 0.25 else 0.0)
			if d <= ROOM_ENTER + (KEEP if kept else 0.0) and score < room_score:
				room_score = score
				room = {"key": key, "holder": holder, "path": mount.path}
	workers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.score) < float(b.score))
	workers.resize(mini(workers.size(), STAFF_LIMIT))
	var supports := {}
	for worker in workers:
		supports[worker.support_key] = true
	for group in groups:
		if supports.has(group.key):
			group.score -= 256.0
	groups.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.score) < float(b.score))
	_wanted.clear()
	if not room.is_empty():
		_wanted.append(room)
	var count := mini(groups.size(), PROP_LIMIT)
	for i in count:
		if supports.has(groups[i].key):
			_wanted.append(groups[i])
	_wanted.append_array(workers)
	for i in count:
		if not supports.has(groups[i].key):
			_wanted.append(groups[i])
	var keys := {}
	var paths := {}
	for entry: Dictionary in _wanted:
		keys[entry.key] = true
		paths[entry.path] = true
	for key: String in _live.keys():
		var n: Node = _live[key]
		if not keys.has(key) or not is_instance_valid(n):
			if is_instance_valid(n):
				if key.begins_with("room_"):
					_set_gate(n.get_parent(), true)
				n.queue_free()
			_live.erase(key)
	for path: String in _assets.keys():
		if not paths.has(path):
			_assets.erase(path)


func _poll() -> void:
	var path := _request
	var status := ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_request = ""
	if status != ResourceLoader.THREAD_LOAD_LOADED:
		if status == ResourceLoader.THREAD_LOAD_FAILED:
			ResourceLoader.load_threaded_get(path)
		_fail(path)
		return
	var scene := ResourceLoader.load_threaded_get(path) as PackedScene
	if scene == null:
		_fail(path)
		return
	for entry: Dictionary in _wanted:
		var holder: Node3D = entry.holder
		if entry.path != path or not is_instance_valid(holder) or holder.is_queued_for_deletion():
			continue
		if entry.has("spec"):
			var meshes := Props.extract_meshes(scene)
			if meshes.is_empty():
				_fail(path)
			else:
				_assets[path] = meshes
		else:
			_assets[path] = scene
		return


func _install(entry: Dictionary) -> void:
	var parent: Node3D = entry.holder
	var instance: Node3D
	if entry.has("spec"):
		var spec: Dictionary = entry.spec
		instance = Node3D.new()
		instance.name = "NearbyProps"
		Parts.add_prop_batch(instance, spec.id, spec.places, parent.global_position, spec.layer, _assets[entry.path])
	elif entry.has("site"):
		var actor := Worker.new()
		actor.prepare(_assets[entry.path], entry.site)
		actor.transform = parent.global_transform.affine_inverse() * (entry.site.xf as Transform3D)
		instance = actor
	else:
		var scene: PackedScene = _assets[entry.path]
		instance = scene.instantiate() as Node3D
		if instance == null:
			_fail(entry.path)
			return
		# Упакованная сцена иногда загружается с пустым полем geometry.
		# Тогда _ready не создаст пол и нельзя убирать StreamingBulkhead.
		if parent.has_meta("city_postal") and instance.get("geometry") == null:
			instance.free()
			_assets.erase(entry.path)
			_fail(entry.path)
			return
		instance.name = "Room"
	parent.add_child(instance)
	if not entry.has("spec") and not entry.has("site"):
		_set_gate(parent, false)
	_live[entry.key] = instance


func _fail(path: String) -> void:
	_failed[path] = true
	push_warning("CityNearAssets: не удалось загрузить " + path)


func stats() -> Dictionary:
	return {"active": _live.size(), "resident_assets": _assets.size(), "pending": int(not _request.is_empty()), "failed": _failed.size()}


static func _distance(box: AABB, pos: Vector3) -> float:
	return pos.distance_to(pos.clamp(box.position, box.end))


static func _set_gate(holder: Node, closed: bool) -> void:
	var guard := holder.get_node_or_null("StreamingBulkhead") as StaticBody3D
	if guard != null:
		guard.collision_layer = 1 if closed else 0
		guard.visible = closed
