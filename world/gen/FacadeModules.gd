class_name FacadeModules
extends RefCounted
## Реестр фасадных модулей мегафасада и архитектурных фасадов ячеек.
## Поля строки:
##   path      — GLB-модель; "" для процедурного модуля из коробок;
##   kind      — "glb" или вид процедурного модуля:
##               "window_pair" / "window_lit" / "loggia" / "louver" / "niche" / "grille" / "pipe_riser";
##   front     — ось «лица» модели в её собственных координатах;
##   cell_size — сколько ячеек сетки фасада модуль занимает (ширина, высота);
##   tint      — тон для согласования с бетонно-стальной палитрой мира.

const FALLBACK_KIND := "window_pair"

const MODULES := [
	{"path": "", "kind": "window_pair", "front": Vector3(0, 0, 1), "cell_size": Vector2i(1, 1)},
	{"path": "", "kind": "window_lit", "front": Vector3(0, 0, 1), "cell_size": Vector2i(1, 1)},
	{"path": "", "kind": "loggia", "front": Vector3(0, 0, 1), "cell_size": Vector2i(2, 1)},
	{"path": "res://assets/models/props/giga_facade_module.glb", "kind": "glb", "front": Vector3(1, 0, 0), "cell_size": Vector2i(2, 4), "tint": Color(0.46, 0.52, 0.58)},
	{"path": "res://assets/models/props/delivery_door.glb", "kind": "glb", "front": Vector3(0, 0, 1), "cell_size": Vector2i(1, 1), "tint": Color(0.50, 0.56, 0.62)},
	{"path": "", "kind": "louver", "front": Vector3(0, 0, 1), "cell_size": Vector2i(1, 1)},
	{"path": "", "kind": "niche", "front": Vector3(0, 0, 1), "cell_size": Vector2i(1, 1)},
	{"path": "", "kind": "grille", "front": Vector3(0, 0, 1), "cell_size": Vector2i(1, 2)},
	{"path": "", "kind": "pipe_riser", "front": Vector3(0, 0, 1), "cell_size": Vector2i(1, 2)},
	{"path": "", "kind": "window_pair", "front": Vector3(0, 0, 1), "cell_size": Vector2i(1, 1)},
]
