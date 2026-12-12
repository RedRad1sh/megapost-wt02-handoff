extends RefCounted
## Каталог 51 интерьерной модели (MegaPost_Interior_Props_51_Detail_03): размеры, крепление, темы комнат.
## Основная игра подгружает меши через CityNearAssets. Генератору нужны только размеры.

const ROOT := "res://assets/models/megapost/interior_pack_01/"
const CATALOG := ROOT + "catalog.json"
const HUB_CATALOG := "res://locations/assignment_hub/kit/catalog.json"

## Темы комнат: floor — у стен на полу, wall — на стене (низ на высоте wall_y), center — посреди большой комнаты.
const THEMES := {
	"living": {"floor": ["courier_double_bunk", "sleeping_pod", "courier_locker_bank", "utility_washbasin", "gallery_bench", "water_dispenser"],
		"wall": ["wall_intercom", "first_aid_cabinet", "courier_memorial", "night_sorter_window", "numbered_mailbox_wall"], "center": ["gallery_bench", "dispatch_trolley"]},
	"sorting": {"floor": ["sorting_machine_bank", "stamping_station", "parcel_floor_scale", "parcel_stack", "receiving_pallet", "letter_shelves"],
		"wall": ["sorting_tray_wall", "vent_louver"], "center": ["roller_conveyor", "incline_belt", "mailbag_cart", "dispatch_trolley", "parcel_stack"]},
	"archive": {"floor": ["letter_shelves", "incident_casefile_wall", "quarantine_locker", "reading_desk", "microfilm_reader", "unclaimed_archive_cage", "postal_history_exhibit"],
		"wall": ["first_aid_cabinet", "wall_intercom"], "center": ["quarantine_exam_table", "archive_step_stool", "reading_desk"]},
	"pneumatic": {"floor": ["pneumatic_manifold", "pressure_receiver", "piston_compressor", "pneumatic_relay_console", "disappearance_chute", "gate_valve"],
		"wall": ["vent_louver", "wall_intercom"], "center": ["capsule_inspection_pipe", "flanged_pipe_run"]},
	"service": {"floor": ["breaker_cabinet", "repair_workbench", "emergency_wash_station", "water_dispenser", "courier_locker_bank"],
		"wall": ["vent_louver", "first_aid_cabinet", "wall_intercom"], "center": ["repair_workbench", "mailbag_cart"]},
}
const THEME_ORDER := ["living", "sorting", "archive", "pneumatic", "service"]

static var _items: Dictionary = {}      # id -> {"glb","w","h","d","mount"}
static var _meshes: Dictionary = {}     # id -> [[Mesh, Transform3D], ...]

static var _requested := false


static func items() -> Dictionary:
	if _items.is_empty():
		var cat = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
		for a in cat:
			_items[a.id] = {"glb": a.glb, "w": float(a.width_m), "h": float(a.height_m), "d": float(a.depth_m), "mount": a.mount}
		# Кит локации ASSIGNMENT HUB (locations/assignment_hub, собран в Blender) — ид с префиксом hub_.
		if FileAccess.file_exists(HUB_CATALOG):
			var hc = JSON.parse_string(FileAccess.get_file_as_string(HUB_CATALOG))
			for a in hc:
				_items["hub_" + String(a.id)] = {"glb": a.glb, "w": float(a.w), "h": float(a.h), "d": float(a.d), "mount": "floor"}
	return _items


static func size(id: String) -> Vector3:
	var it: Dictionary = items()[id]
	return Vector3(it.w, it.h, it.d)


## Полный прогрев только для отдельного диагностического стенда, не для мира.
static func warm() -> void:
	if _requested:
		return
	_requested = true
	for id in items():
		ResourceLoader.load_threaded_request(items()[id].glb, "PackedScene", false)


## Все меши загружены? (старт мира ждёт).
static func ready() -> bool:
	warm()
	for id in items():
		if _meshes.has(id):
			continue
		var path: String = items()[id].glb
		var st := ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		_extract(id, ResourceLoader.load_threaded_get(path) if st == ResourceLoader.THREAD_LOAD_LOADED else load(path))
	return true


## Загружены ли все модели из ids (чанк ждёт только свои).
static func ready_ids(ids: Array) -> bool:
	warm()
	for id in ids:
		if _meshes.has(id):
			continue
		var path: String = items()[id].glb
		var st := ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		_extract(id, ResourceLoader.load_threaded_get(path) if st == ResourceLoader.THREAD_LOAD_LOADED else load(path))
	return true


## [[Mesh, локальный Transform3D], ...] модели (пусто, если не загружена).
static func meshes(id: String) -> Array:
	if not _meshes.has(id):
		warm()
		var path: String = items()[id].glb
		var st := ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return []
		_extract(id, ResourceLoader.load_threaded_get(path) if st == ResourceLoader.THREAD_LOAD_LOADED else load(path))
	return _meshes[id]


static func _extract(id: String, scene: PackedScene) -> void:
	_meshes[id] = extract_meshes(scene)


static func extract_meshes(scene: PackedScene) -> Array:
	var out := []
	if scene:
		var n := scene.instantiate()
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var xf := Transform3D.IDENTITY
			var cur: Node = mi
			while cur != n and cur != null:
				if cur is Node3D:
					xf = (cur as Node3D).transform * xf
				cur = cur.get_parent()
			out.append([(mi as MeshInstance3D).mesh, xf])
		n.free()
	return out


## Коллизия одинакова с холодным и прогретым кэшем. Каталог задаёт основание в y=0.
static func bounds(id: String) -> AABB:
	var s := size(id)
	return AABB(Vector3(-s.x * 0.5, 0, -s.z * 0.5), s)
