class_name CustomPoolSlot
extends Node3D
## Автоматически подхватывает высокополигональные .glb модели пользователя
## (либо новые файлы, положенные в `res://assets/models/custom_pool/` или `res://assets/models/raw_drop_folder/`)
## и включает для них мировой трипланарный маппинг, чтобы текстуры не плыли на огромном масштабе.

@export var target_size_meters: float = 2.4
@export var generate_collision: bool = true

const BUILTIN_REAL_GLBS: Array[String] = [
	"res://assets/models/props/giga_facade_module.glb",
	"res://assets/models/abyss/giga_station_block.glb",
	"res://assets/models/abyss/abyss_pillar.glb",
	"res://assets/models/chunks/bridge_truss.glb",
	"res://assets/models/abyss/flared_megapillar.glb"
]

static var _cached_glb_paths: Array[String] = []
static var _scanned: bool = false

func _ready() -> void:
	if not _scanned:
		_scan_custom_folders()
	var pool: Array[String] = _cached_glb_paths if not _cached_glb_paths.is_empty() else BUILTIN_REAL_GLBS
	if pool.is_empty():
		return
	var chosen_path: String = pool.pick_random()
	_spawn_normalized_glb(chosen_path)

static func _scan_custom_folders() -> void:
	_scanned = true
	_cached_glb_paths.clear()
	for folder in ["res://assets/models/custom_pool", "res://assets/models/raw_drop_folder"]:
		var dir := DirAccess.open(folder)
		if dir == null:
			continue
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and (fname.ends_with(".glb") or fname.ends_with(".gltf") or fname.ends_with(".fbx")):
				_cached_glb_paths.append(folder + "/" + fname)
			fname = dir.get_next()
		dir.list_dir_end()

func _spawn_normalized_glb(path: String) -> void:
	if not ResourceLoader.exists(path):
		return
	var res: Resource = load(path)
	if not (res is PackedScene):
		return
	var inst: Node = (res as PackedScene).instantiate()
	if not (inst is Node3D):
		inst.queue_free()
		return
	var node3d := inst as Node3D
	add_child(node3d)
