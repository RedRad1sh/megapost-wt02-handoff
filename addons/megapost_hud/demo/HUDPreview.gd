extends Node3D

const HUD = preload("res://addons/megapost_hud/CourierHUD.gd")
const MARKER = preload("res://addons/megapost_hud/RouteMarker.tscn")

@onready var hud: HUD = $CourierHUD
var _carrying := true
var _seconds := 522.0
var _integrity := 86.0
var _deviation := 27.0
var _parcel: Node3D
var _notebook: Label


func _ready() -> void:
	_make_backdrop()
	_reset()


func _process(delta: float) -> void:
	if not _notebook.visible:
		_seconds = maxf(0.0, _seconds - delta)
		hud.update_navigation(840.0, ceili(_seconds))


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match (event as InputEventKey).physical_keycode:
		KEY_G:
			if _carrying:
				_carry(false)
		KEY_E:
			if not _carrying:
				_carry(true)
		KEY_T:
			_integrity = maxf(0.0, _integrity - 20.0)
			_deviation = minf(100.0, _deviation + 24.0)
			_carry(_carrying)
			hud.set_chip("НА ЛИНИИ", _deviation)
		KEY_R:
			_notebook.visible = not _notebook.visible
		KEY_SPACE:
			_reset()


func _reset() -> void:
	_seconds = 522.0
	_integrity = 86.0
	_deviation = 27.0
	_notebook.hide()
	hud.set_delivery("0714", "Регистратор 12", "Пройдите пост контроля", 840.0, ceili(_seconds))
	hud.set_chip("НА ЛИНИИ", _deviation)
	_carry(true)


func _carry(held: bool) -> void:
	_carrying = held
	_parcel.visible = held
	hud.set_cargo(HUD.CargoState.HELD if held else HUD.CargoState.ON_GROUND, _integrity, 12.4, true)
	if held:
		hud.set_interaction_hint()
	else:
		hud.set_interaction_hint("E", "Поднять груз")


func _make_backdrop() -> void:
	var concrete := Color("#53606a")
	var inset := Color("#333d47")
	var metal := Color("#232d33")
	_box(self, Vector3(-0.5, -0.26, -3.5), Vector3(4.8, 0.52, 18.0), concrete)
	_box(self, Vector3(-3.1, 2.4, -6.0), Vector3(1.3, 11.0, 25.0), concrete)
	_box(self, Vector3(1.86, 0.45, -3.8), Vector3(0.28, 0.92, 18.4), inset)
	for section in range(9):
		var z := 3.0 - section * 2.15
		_box(self, Vector3(-2.43, 2.2, z), Vector3(0.22, 9.0, 0.34), inset)
		_box(self, Vector3(-0.55, 0.003, z), Vector3(4.5, 0.009, 0.036), inset)
		if section >= 1:
			var marker := MARKER.instantiate() as Node3D
			marker.position += Vector3(-0.38, 0.0, z)
			add_child(marker)
	_box(self, Vector3(-2.03, 1.33, -7.9), Vector3(0.48, 2.8, 0.82), metal)
	_box(self, Vector3(-0.3, 2.72, -7.9), Vector3(3.9, 0.32, 0.82), metal)
	var emitter := _box(self, Vector3(-0.26, 2.41, -7.85), Vector3(0.20, 0.17, 0.23), Color("#ff3139"))
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("#ff2636")
	lamp.light_energy = 2.6
	lamp.omni_range = 5.0
	emitter.add_child(lamp)
	lamp.position.y = -0.28
	_box(self, Vector3(9.0, -0.55, -12.1), Vector3(16.8, 1.0, 2.2), inset)
	for tower in range(7):
		var x := 6.2 + tower * 4.0
		var z := -19.0 - (tower % 3) * 8.2
		_box(self, Vector3(x, -5.4, z), Vector3(3.6, 37.0, 5.5), concrete.darkened((tower % 4) * 0.09))
		for ledge in range(9):
			_box(self, Vector3(x, 12.0 - ledge * 3.3, z + 2.48), Vector3(4.0, 0.26, 1.15), inset)
		for window in range(8):
			_box(self, Vector3(x - 1.12 + window * 0.31, 2.0, z + 2.78), Vector3(0.13, 0.37, 0.025), Color("#bea17f"))
	_box(self, Vector3(9.0, 4.64, -12.4), Vector3(22.0, 1.0, 1.0), metal)
	_parcel = Node3D.new()
	$Camera3D.add_child(_parcel)
	_parcel.position = Vector3(0.32, -0.33, -0.64)
	_parcel.rotation_degrees = Vector3(10.0, -12.0, -10.0)
	_box(_parcel, Vector3.ZERO, Vector3(0.44, 0.28, 0.29), Color("#917653"))
	_box(_parcel, Vector3(0.05, 0.142, 0.0), Vector3(0.05, 0.005, 0.29), Color("#54504b"))
	_box(_parcel, Vector3(-0.09, 0.143, 0.04), Vector3(0.13, 0.006, 0.10), Color("#d1c6ab"))

	_notebook = Label.new()
	_notebook.text = "БЛОКНОТ\n0714  /  Регистратор 12\nПройдите пост контроля\n\n[R] Закрыть"
	_notebook.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notebook.add_theme_font_override("font", HUD.MONO)
	_notebook.add_theme_font_size_override("font_size", 18)
	var sheet := StyleBoxFlat.new()
	sheet.bg_color = Color("#10191e")
	sheet.set_content_margin_all(24.0)
	_notebook.add_theme_stylebox_override("normal", sheet)
	hud.get_node("Screen").add_child(_notebook)
	_notebook.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_notebook.position -= _notebook.get_combined_minimum_size() * 0.5


func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.94
	mesh.material = material
	mesh.size = size
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance
