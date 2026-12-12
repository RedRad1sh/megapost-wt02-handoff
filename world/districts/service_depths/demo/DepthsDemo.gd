extends Node3D

const Depths := preload("res://world/districts/service_depths/PostServiceDepths.gd")
const Lighting := preload("res://world/districts/service_depths/demo/DepthsLighting.gd")
const Walker := preload("res://world/districts/service_depths/demo/DepthsWalker.gd")
const MARKERS := ["ViewService","ViewTanks","ViewLedge","ViewSpan"]

var _scene: Node3D
var _room: Node3D
var _viewer: Walker
var _hud: Label
var _seed := 51484
var _view := 0


func _ready() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_4X
	_viewer = Walker.new()
	add_child(_viewer)
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Label.new()
	_hud.position = Vector2(22,18)
	_hud.add_theme_font_size_override("font_size",16)
	_hud.add_theme_color_override("font_outline_color",Color("#1b201e"))
	_hud.add_theme_constant_override("outline_size",6)
	layer.add_child(_hud)
	_reload()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode >= KEY_F1 and event.physical_keycode <= KEY_F4:
		var old := _view
		_view = event.physical_keycode - KEY_F1
		if (old < 2) != (_view < 2):
			_reload()
		else:
			_position_viewer()
	elif event.physical_keycode == KEY_N:
		_seed += 1
		_reload()
	elif event.physical_keycode == KEY_H:
		_hud.visible = not _hud.visible


func _reload() -> void:
	if is_instance_valid(_scene):
		remove_child(_scene)
		_scene.queue_free()
	_scene = Node3D.new()
	add_child(_scene)
	var kind := Depths.Kind.PUMP_HALL if _view < 2 else Depths.Kind.FREIGHT_VOID
	Lighting.stage(_scene,kind)
	_room = Depths.generate(kind,_seed)
	_scene.add_child(_room)
	_hud.text = "%s  ·  seed %d\nF1–F4  Виды    N  Новый seed    WASD  Ходьба    R  Вход    H  Скрыть" % [
		"Зал отстойников" if _view < 2 else "Грузовой колодец",_seed]
	_position_viewer()


func _position_viewer() -> void:
	_viewer.enter(_room.get_node("Entry"),_room.get_node(MARKERS[_view]))
