extends Node3D
## Бесконечная Почтовая Мегаструктура (v6.3):
## Строит циклопический колодец вокруг игрока НЕ из простых коробок, а из настоящих
## 50 000-полигональных 3D-моделей из папки пользователя (`05` 3-ярусная консольная башня,
## `06` бруталистский станционный блок, `07` гига-монолит с фермами, `08` ферменный мост,
## `09` расклешённая опора-консоль) в гигантском масштабе с мировым трипланарным маппингом
## (`uv1_world_triplanar = true`), благодаря чему текстуры остаются идеально чёткими!

@export var player: Node3D
@export var tower_texture_path: String = "res://assets/textures/abyss_tower_facade.jpg"

var mega_enclosure: Node3D
var slot_script: Script = preload("res://core/AutoModelSlot.gd")

func _ready() -> void:
	_build_real_glb_megastructure_well()

func _spawn_glb_slot(parent: Node3D, res_path: String, pos: Vector3, rot_deg: Vector3, sc: Vector3) -> void:
	var n := Node3D.new()
	n.set_script(slot_script)
	n.set("model_path", res_path)
	n.position = pos
	n.rotation_degrees = rot_deg
	n.set("model_scale", sc)
	parent.add_child(n)

func _build_real_glb_megastructure_well() -> void:
	mega_enclosure = Node3D.new()
	mega_enclosure.name = "PostalMegastructureWell"
	add_child(mega_enclosure)

	var m_monolith := "res://assets/models/abyss/abyss_pillar.glb"       # 07: Гига-монолит с боковыми Х-фермами (база 64м)
	var m_tiered   := "res://assets/models/props/giga_facade_module.glb" # 05: 3-ярусная башня с консольными галереями (база 32м)
	var m_station  := "res://assets/models/abyss/giga_station_block.glb" # 06: Бруталистский станционный корпус (база 42м)
	var m_bridge   := "res://assets/models/chunks/bridge_truss.glb"      # 08: Ферменный стальной мост (база 24м)
	var m_flared   := "res://assets/models/abyss/flared_megapillar.glb"  # 09: Расклешённая опора-консоль (база 36м)

	# 1. Исполинские вертикальные ряды гига-монолитов (07) и 3-ярусных башен (05) слева и справа от маршрута
	for z_idx in range(-3, 5):
		var z_pos: float = -float(z_idx) * 85.0
		for y_tier in [-220.0, -90.0, 35.0, 165.0, 295.0]:
			# Левая стена каньона (X = -88..-110)
			_spawn_glb_slot(mega_enclosure, m_monolith, Vector3(-105.0, y_tier, z_pos), Vector3(0, 0, 0), Vector3(2.2, 2.2, 1.8))
			_spawn_glb_slot(mega_enclosure, m_tiered,   Vector3(-76.0,  y_tier + 18.0, z_pos - 32.0), Vector3(0, 0, 0), Vector3(2.8, 3.2, 2.8))
			# Правая стена каньона (X = +88..+110)
			_spawn_glb_slot(mega_enclosure, m_monolith, Vector3(105.0,  y_tier, z_pos), Vector3(0, 180, 0), Vector3(2.2, 2.2, 1.8))
			_spawn_glb_slot(mega_enclosure, m_tiered,   Vector3(76.0,   y_tier - 14.0, z_pos - 32.0), Vector3(0, 180, 0), Vector3(2.8, 3.2, 2.8))

	# 2. Нависающие над бездной станционные мега-блоки (06) и расклешённые опоры-консоли (09)
	var overhang_spots: Array[Dictionary] = [
		{"pos": Vector3(-58.0, 88.0, -55.0),  "rot": Vector3(0, 90, 0),  "sc": Vector3(1.8, 1.8, 1.8), "model": m_station},
		{"pos": Vector3(58.0,  112.0, -95.0), "rot": Vector3(0, -90, 0), "sc": Vector3(1.8, 1.8, 1.8), "model": m_station},
		{"pos": Vector3(-54.0, 195.0, -145.0),"rot": Vector3(0, 90, 0),  "sc": Vector3(2.2, 2.2, 2.2), "model": m_station},
		{"pos": Vector3(54.0,  215.0, -35.0), "rot": Vector3(0, -90, 0), "sc": Vector3(2.2, 2.2, 2.2), "model": m_station},
		{"pos": Vector3(-64.0, -65.0, -70.0), "rot": Vector3(0, 0, 0),   "sc": Vector3(2.5, 3.0, 2.5), "model": m_flared},
		{"pos": Vector3(64.0,  -85.0, -130.0),"rot": Vector3(0, 180, 0), "sc": Vector3(2.5, 3.0, 2.5), "model": m_flared},
		{"pos": Vector3(0.0,   145.0, -240.0),"rot": Vector3(0, 0, 0),   "sc": Vector3(3.2, 3.2, 3.2), "model": m_station},
	]
	for osp in overhang_spots:
		_spawn_glb_slot(mega_enclosure, osp["model"], osp["pos"], osp["rot"], osp["sc"])

	# 3. Высотные ферменные мосты (08), перекинутые через бездну между гига-корпусами
	var bridge_heights: Array[Vector3] = [
		Vector3(-68.0, 44.0, -45.0),
		Vector3(-68.0, 96.0, -110.0),
		Vector3(-68.0, 158.0, -175.0),
		Vector3(-68.0, -38.0, -65.0),
		Vector3(-68.0, -95.0, -140.0),
	]
	for bp in bridge_heights:
		_spawn_glb_slot(mega_enclosure, m_bridge, bp, Vector3(0, -90, 0), Vector3(3.2, 3.2, 5.6))

func _process(_delta: float) -> void:
	if player == null or mega_enclosure == null:
		return
	var p: Vector3 = player.global_position
	mega_enclosure.global_position = Vector3(p.x * 0.88, p.y * 0.82, p.z * 0.88)
