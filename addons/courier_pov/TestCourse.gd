extends Node3D

const CONCRETE := Color("#52616a")
const METAL := Color("#293741")
const MARK := Color("#85c5d3")
var readout: Label

func _ready() -> void:
	_block(Vector3(0, -0.25, -13), Vector3(18, 0.5, 52), CONCRETE)
	for x in [-9.0, 9.0]:
		_block(Vector3(x, 1.45, -13), Vector3(0.35, 2.9, 52), METAL)
	for x in [-1.0, 2.65]:
		_block(Vector3(x, 1.65, -6), Vector3(0.45, 3.3, 15), CONCRETE)
		_block(Vector3(x, 2.15, -6), Vector3(0.47, 0.055, 14.9), MARK, false)
	for i in range(18):
		_block(Vector3(0.62, 0.008, 3 - i * 2.1), Vector3(0.045, 0.016, 0.76), MARK, false)
	_block(Vector3(0, 1.51, -18), Vector3(5, 0.3, 4.2), METAL)
	for x in [-2.45, 2.45]:
		_block(Vector3(x, 0.7, -18), Vector3(0.20, 1.4, 4.2), CONCRETE)
	_block(Vector3(0, 0.23, -24), Vector3(3.8, 0.46, 0.60), CONCRETE)
	for x in [-6.5, 6.5]:
		for i in range(7):
			_block(Vector3(x, 2.8, 4 - i * 6), Vector3(0.53, 5.6, 0.72), METAL)
	for i in range(7):
		_block(Vector3(0, 5.5, 4 - i * 6), Vector3(13.5, 0.36, 0.72), METAL)
		_block(Vector3(0, 5.30, 4 - i * 6), Vector3(3, 0.035, 0.18), MARK, false)
	_sign("БЕГ ПО СТЕНЕ", Vector3(0.7, 4.44, -6))
	_sign("ПОДКАТ", Vector3(0, 1.51, -15.83))
	var layer := CanvasLayer.new()
	add_child(layer)
	readout = Label.new()
	readout.position = Vector2(22, 18)
	readout.add_theme_constant_override("outline_size", 4)
	readout.add_theme_font_size_override("font_size", 15)
	layer.add_child(readout)
	$Courier.movement_changed.connect(_show_state)
	_show_state($Courier.state)

func _show_state(state: StringName) -> void:
	var ru := {"Idle":"Стойка", "Walk":"Шаг", "Run":"Бег", "CrouchIdle":"Присед", "CrouchWalk":"Движение в приседе",
			"Jump":"Прыжок", "Land":"Приземление", "Wall":"Бег по стене", "WallKick":"Прыжок от стены", "Fall":"Полёт", "Slide":"Подкат", "Roll":"Кувырок"}
	readout.text = "%s\nWASD · Shift бег · Ctrl присед / подкат · Пробел прыжок · Q кувырок\nF3 вид на манекен · R к старту · Esc курсор" % ru.get(state, state)

func _sign(caption: String, at: Vector3) -> void:
	var sign_label := Label3D.new()
	sign_label.text = caption
	sign_label.position = at
	sign_label.pixel_size = 0.008
	sign_label.font_size = 46
	sign_label.modulate = Color("#c8dbe4")
	add_child(sign_label)

func _block(at: Vector3, dimensions: Vector3, color: Color, solid := true) -> void:
	var block := StaticBody3D.new()
	add_child(block)
	block.position = at
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var surface := StandardMaterial3D.new()
	surface.albedo_color = color
	mesh.material = surface
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	block.add_child(visual)
	if solid:
		var shape := BoxShape3D.new()
		shape.size = dimensions
		var collision := CollisionShape3D.new()
		collision.shape = shape
		block.add_child(collision)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		get_tree().reload_current_scene()

func _physics_process(_dt: float) -> void:
	if $Courier.global_position.y < -8:
		get_tree().reload_current_scene()
