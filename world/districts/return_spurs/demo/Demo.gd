extends Node3D

const Works := preload("../Works.gd")
const Stage := preload("Stage.gd")
const Walker := preload("Walker.gd")

var _scene: Node3D
var _room: Node3D
var _viewer: Walker
var _hud: Label
var _rooms: Array = Works.MODULES.keys()
var _index := 0
var _seed := 12074
var _view := "Eye"


func _ready() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_4X
	_viewer = Walker.new()
	add_child(_viewer)
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Label.new()
	_hud.position = Vector2(21,18)
	_hud.add_theme_font_size_override("font_size",16)
	_hud.add_theme_constant_override("outline_size",6)
	_hud.add_theme_color_override("font_outline_color",Color("#222727"))
	layer.add_child(_hud)
	_reload()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.physical_keycode
	if key == KEY_TAB and _rooms.size()>1:
		_index = (_index + 1) % _rooms.size()
		_view = "Eye"
		_reload()
	elif key == KEY_N:
		_seed += 1
		_reload()
	elif key == KEY_F1 or key == KEY_F2:
		_view = "Eye" if key == KEY_F1 else "Detail"
		_position_viewer()
	elif key == KEY_H:
		_hud.visible = not _hud.visible


func _reload() -> void:
	if is_instance_valid(_scene):
		remove_child(_scene)
		_scene.queue_free()
	_scene = Node3D.new()
	add_child(_scene)
	var id: String = _rooms[_index]
	Stage.build(_scene,id)
	_room = Works.generate(id,_seed)
	_scene.add_child(_room)
	_hud.text = "%s · seed %d\n%sF1–F2  Виды    N  Перегенерация    WASD  Ходьба    R  Вход    H  Скрыть" % [
		Works.TITLES[id],_seed,"Tab  Интерьер    " if _rooms.size()>1 else ""]
	_position_viewer()


func _position_viewer() -> void:
	_viewer.enter(_room.get_node("Entry"),_room.get_node(_view))
