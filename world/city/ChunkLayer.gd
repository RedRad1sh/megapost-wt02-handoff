extends RefCounted
## Слой чанков: желаемый уровень -> постройка вне сцены -> подмена за один кадр.
## Видимость передаём сразу, старый узел освобождаем в конце кадра. Огрубление/выгрузка — с задержкой.
## Начатая постройка никогда не отменяется (кроме выгрузки слоя целиком).

const C := preload("res://world/city/CityConfig.gd")
const Job := preload("res://world/city/ChunkJob.gd")

const NONE := -1

var root: Node3D
var current: Dictionary = {}   # key -> {"level": int, "node": Node3D}
var wanted: Dictionary = {}    # key -> level (NONE = выгрузить)
var _since: Dictionary = {}    # key -> msec, когда чанк стал грубее/ненужен
var _queue: Array = []         # [priority, key]
var _job: Job
var _job_level := NONE
var stats := {"built": 0, "swapped": 0, "unloaded": 0, "job_ms": 0.0, "max_step_ms": 0.0}
var _make: Callable            # (key, level) -> Job


func _init(parent: Node3D, name: String, make: Callable) -> void:
	root = Node3D.new()
	root.name = name
	parent.add_child(root)
	_make = make


func level_of(key: Vector3i) -> int:
	return int((current.get(key, {}) as Dictionary).get("level", NONE))


## want: key -> level. priority: key -> float (меньше — раньше).
func plan(want: Dictionary, priority: Dictionary) -> void:
	wanted = want
	_queue.clear()
	for key in want:
		if level_of(key) != int(want[key]):
			_queue.append([float(priority.get(key, 0.0)), key])
	for key in current:
		if not want.has(key):
			_queue.append([1e9, key])
	_queue.sort_custom(func(a, b): return a[0] < b[0])


func pending() -> int:
	return _queue.size() + int(_job != null)


func has_pending(keys: Array) -> bool:
	if _job != null and keys.has(_job.key):
		return true
	for item in _queue:
		if keys.has(item[1]) and wanted.has(item[1]) and level_of(item[1]) == NONE:
			return true
	return false


## Работа в пределах deadline (usec). Возвращает true, если что-то поменялось в сцене.
func step(deadline: int) -> bool:
	var changed := false
	var now := Time.get_ticks_msec()
	while Time.get_ticks_usec() < deadline:
		if _job != null:
			var t0 := Time.get_ticks_usec()
			var done := _job.step(deadline)
			var ms := float(Time.get_ticks_usec() - t0) / 1000.0
			stats.job_ms += ms
			stats.max_step_ms = maxf(stats.max_step_ms, ms)
			if not done:
				return changed
			_install(_job.key, _job_level, _job.finish())
			_job = null
			changed = true
			continue
		if _queue.is_empty():
			return changed
		var item: Array = _queue.pop_front()
		var key: Vector3i = item[1]
		var target := int(wanted.get(key, NONE))
		var have := level_of(key)
		if target == have:
			continue
		# Грубее или прочь — только после задержки, чтобы туда-обратно ничего не перестраивалось.
		var coarser := target == NONE or (have != NONE and target < have)
		if coarser:
			if not _since.has(key):
				_since[key] = now
			if now - int(_since[key]) < int(C.UNLOAD_GRACE_SEC * 1000.0):
				continue
		_since.erase(key)
		if target == NONE:
			_remove(key)
			stats.unloaded += 1
			changed = true
			continue
		_job = _make.call(key, target)
		_job_level = target
	return changed


## Задержанные огрубления ещё не применены — вернуть их в очередь на следующих кадрах.
func requeue_deferred() -> void:
	for key in _since.keys():
		if level_of(key) == int(wanted.get(key, NONE)):
			_since.erase(key)
			continue
		var found := false
		for item in _queue:
			if item[1] == key:
				found = true
				break
		if not found:
			_queue.append([1e9, key])


func _install(key: Vector3i, level: int, node: Node3D) -> void:
	var old: Dictionary = current.get(key, {})
	if not old.is_empty():
		(old.node as Node3D).hide()
		stats.swapped += 1
	root.add_child(node)
	if not old.is_empty():
		(old.node as Node3D).queue_free()
	current[key] = {"level": level, "node": node}
	stats.built += 1


func _remove(key: Vector3i) -> void:
	var old: Dictionary = current.get(key, {})
	if old.is_empty():
		return
	(old.node as Node3D).hide()
	(old.node as Node3D).queue_free()
	current.erase(key)


## Синхронно построить чанк (телепорт, старт). Не трогает текущую задачу.
func build_now(key: Vector3i, level: int) -> void:
	if level_of(key) >= level:
		return
	if _job != null and _job.key == key and _job_level >= level:
		while not _job.step(Time.get_ticks_usec() + 1000000):
			pass
		_install(key, _job_level, _job.finish())
		_job = null
		return
	var job: Job = _make.call(key, level)
	while not job.step(Time.get_ticks_usec() + 1000000):
		pass
	_install(key, level, job.finish())


func clear() -> void:
	if _job != null:
		_job.discard()
		_job = null
