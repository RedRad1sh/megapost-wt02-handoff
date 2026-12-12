class_name ModuleCatalog
extends RefCounted
## Каталог архитектурных модулей: каждая модель классифицирована (см. docs/.../module-inventory.md),
## приведена к реальному масштабу и описана разъёмами. Генератор зданий берёт модули только отсюда.
##
## Система координат модуля после постановки: низ-центр габарита в (0,0,0), «лицо» (front) смотрит в +Z,
## вход/галерея/лестничный низ — по описанию. Все размеры — метры после масштаба.
## kind:
##   block   — корпус с окнами (масса здания), на верх можно ставить кровлю/следующий ярус;
##   core    — вертикальное ядро (лифт), даёт этажи по высоте;
##   stair   — лестничный модуль, подъём между «low» и «high» разъёмами;
##   hub     — круглый/крестовой узел;
##   span    — мост/галерея между двумя торцами;
##   panel   — тонкая фасадная панель, лицо +Z;
##   bracket — консоль, крепится спиной к стене;
##   mega    — мегаэлемент (фон, ядро района).

const TIER := 8.0
const FLOOR := 4.0

const RAW := "res://assets/models/raw_ingested/"
const ABYSS := "res://assets/models/abyss/"
const PROPS := "res://assets/models/props/"
const CHUNKS := "res://assets/models/chunks/"
const INDOORS := "res://assets/models/indoors/"

## id -> описание. height — целевая высота после масштаба; масштаб считается из габарита raw (MegaMeshLib).
const MODULES := {
	"block_a": {"path": RAW + "raw_7a462c9f18.glb", "kind": "block", "height": 16.0, "floors": 4, "front": Vector3(0, 0, 1), "door": false},
	"block_b": {"path": RAW + "raw_8feb935381.glb", "kind": "block", "height": 16.0, "floors": 4, "front": Vector3(0, 0, 1), "door": true, "door_side": Vector3(0, 0, -1)},
	"block_l": {"path": RAW + "raw_9b2c03f093.glb", "kind": "block", "height": 16.0, "floors": 4, "front": Vector3(0, 0, 1), "door": true, "notch": "+x+z"},
	"block_util": {"path": RAW + "raw_1f736407ba.glb", "kind": "block", "height": 12.0, "floors": 3, "front": Vector3(0, 0, 1), "door": false},
	"lift_core": {"path": RAW + "raw_7266a7cb7c.glb", "kind": "core", "height": 24.0, "floors": 3, "front": Vector3(-1, 0, 0)},
	"stair": {"path": RAW + "raw_4864655c7f.glb", "kind": "stair", "height": 10.4, "rise": 8.0, "front": Vector3(0, 0, 1)},
	"hub_round": {"path": RAW + "raw_40b8cad9a1.glb", "kind": "hub", "width": 36.0, "front": Vector3(0, 0, 1)},
	"span_gantry": {"path": RAW + "raw_a9e8348240.glb", "kind": "span", "length": 24.0, "axis": Vector3(0, 0, 1)},
	"span_light": {"path": RAW + "raw_c159e2c926.glb", "kind": "span", "length": 24.0, "axis": Vector3(1, 0, 0)},
	"span_truss": {"path": CHUNKS + "bridge_truss.glb", "kind": "span", "scale": 1.0, "axis": Vector3(0, 0, 1)},
	"bracket": {"path": RAW + "raw_b6d15a43a4.glb", "kind": "bracket", "width": 7.0, "front": Vector3(-1, 0, 0)},
	"panel_gallery": {"path": RAW + "raw_e984ae5ea4.glb", "kind": "panel", "width": 12.0, "front": Vector3(0, 0, 1)},
	"panel_door": {"path": RAW + "raw_d97e8c521c.glb", "kind": "panel", "width": 11.0, "front": Vector3(0, 0, 1)},
	"panel_mailboxes": {"path": PROPS + "numbered_mailbox_wall_module.glb", "kind": "panel", "scale": 1.0, "front": Vector3(0, 0, 1)},
	"sorting_under": {"path": CHUNKS + "platform_sorting.glb", "kind": "base", "scale": 0.82, "front": Vector3(0, 0, 1)},
	"vault_rib": {"path": INDOORS + "ceiling_rib_arch.glb", "kind": "arch", "scale": 1.5, "front": Vector3(0, 0, 1)},
	"vault_portal": {"path": INDOORS + "tunnel_arch_portal.glb", "kind": "arch", "scale": 1.35, "front": Vector3(0, 0, 1)},
	"prop_rack_cage": {"path": RAW + "raw_9ad7fc4023.glb", "kind": "prop", "height": 4.2, "front": Vector3(0, 0, 1)},
	"prop_rack_archive": {"path": RAW + "raw_dc9885102a.glb", "kind": "prop", "height": 3.8, "front": Vector3(0, 0, 1)},
	"prop_workbench": {"path": RAW + "raw_e676285b3d.glb", "kind": "prop", "height": 2.2, "front": Vector3(0, 0, 1)},
	"mach_a": {"path": RAW + "raw_3aeb4526d2.glb", "kind": "prop", "height": 8.5, "front": Vector3(0, 0, 1)},
	"mach_b": {"path": RAW + "raw_8536407810.glb", "kind": "prop", "height": 9.0, "front": Vector3(0, 0, 1)},
	"npc_courier": {"path": RAW + "raw_1a72877194.glb", "kind": "prop", "height": 1.80, "front": Vector3(0, 0, -1)},
	"pipe_3d": {"path": PROPS + "pneumatic_pipe.glb", "kind": "prop", "scale": 1.0, "front": Vector3(0, 0, 1)},
	"cables_3d": {"path": PROPS + "hanging_cables.glb", "kind": "prop", "scale": 1.0, "front": Vector3(0, 0, 1)},
	"strut_3d": {"path": PROPS + "support_strut_bracket.glb", "kind": "bracket", "scale": 1.0, "front": Vector3(0, 0, 1)},
	"ladder_3d": {"path": PROPS + "caged_wall_ladder.glb", "kind": "prop", "scale": 1.0, "front": Vector3(0, 0, 1)},
	"pod_stack": {"path": INDOORS + "living_pod_stack.glb", "kind": "prop", "scale": 1.0, "front": Vector3(0, 0, 1)},
	"filing_wall": {"path": INDOORS + "incident_filing_wall.glb", "kind": "panel", "scale": 1.0, "front": Vector3(0, 0, 1)},
	"junction_hub": {"path": CHUNKS + "platform_junction_hub.glb", "kind": "hub", "scale": 1.0, "front": Vector3(0, 0, 1)},
	"mega_station": {"path": ABYSS + "giga_station_block.glb", "kind": "mega", "scale": 1.0, "front": Vector3(0, 0, 1)},
	"mega_tower": {"path": PROPS + "giga_facade_module.glb", "kind": "mega", "scale": 1.0, "front": Vector3(1, 0, 0)},
	"mega_pillar": {"path": ABYSS + "flared_megapillar.glb", "kind": "mega", "scale": 1.0, "front": Vector3(1, 0, 0)},
	"mega_abyss_pillar": {"path": ABYSS + "abyss_pillar.glb", "kind": "mega", "scale": 1.0, "front": Vector3(0, 0, 1)},
}

static var _info: Dictionary = {}


## Полное описание модуля: scale, size (после масштаба), aabb (после масштаба, низ-центр в нуле по XZ).
static func info(id: String) -> Dictionary:
	if _info.has(id):
		return _info[id]
	var m: Dictionary = MODULES[id]
	var e: Dictionary = MegaMeshLib.entry(str(m["path"]))
	var out := {"id": id, "ok": false}
	if not e.get("ok", false):
		_info[id] = out
		return out
	var aabb: AABB = e["aabb"]
	var s := 1.0
	if m.has("scale"):
		s = float(m["scale"])
	elif m.has("height"):
		s = float(m["height"]) / aabb.size.y
	elif m.has("width"):
		s = float(m["width"]) / maxf(aabb.size.x, aabb.size.z)
	elif m.has("length"):
		var axis: Vector3 = m["axis"]
		s = float(m["length"]) / (aabb.size.x if absf(axis.x) > 0.5 else aabb.size.z)
	out = m.duplicate()
	out["ok"] = true
	out["scale"] = s
	out["size"] = aabb.size * s
	out["id"] = id
	_info[id] = out
	return out


static func ids_of_kind(kind: String) -> Array[String]:
	var out: Array[String] = []
	for id in MODULES:
		if str(MODULES[id]["kind"]) == kind:
			out.append(id)
	out.sort()
	return out
