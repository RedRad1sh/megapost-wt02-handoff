extends Node3D
## Заглушка локации почты: сцена ещё грузится фоном (CityPostal.warm), синхронный load() заморозил бы кадр на секунды.
## Каждый кадр проверяет статус фоновой загрузки; как только сцена готова — инстанцирует её на своё место.

var path := ""



func _process(_dt: float) -> void:
	var st := ResourceLoader.load_threaded_get_status(path)
	if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	set_process(false)
	var packed: PackedScene = null
	if st == ResourceLoader.THREAD_LOAD_LOADED:
		packed = ResourceLoader.load_threaded_get(path) as PackedScene
	elif ResourceLoader.has_cached(path):
		# Запрос уже забрала другая заглушка (load_threaded_get его снимает) — ресурс в кэше, load() мгновенный.
		packed = load(path) as PackedScene
	if packed == null:
		push_warning("PostalDeferred: не загрузилась %s (статус %d)" % [path, st])
		return
	var room := packed.instantiate() as Node3D
	room.name = "Room"
	add_child(room)
