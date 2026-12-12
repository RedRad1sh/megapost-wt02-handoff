extends Node3D
## Additive entry point for the existing city. No edits to the procedural world or the Walker.

const Interior := preload("PostalInterior.gd")
const STOPS := ["archive", "bureau", "living", "shaft", "courier"]
const CHOICES := "1  Архив недоставленных отправлений\n2  Бюро маршрутизации\n3  Жилой ярус 12\n4  Шахта переходов\n5  Курьерская станция\n0  Городская галерея\nEsc  Закрыть"
const ACTIVATE_RADIUS := 2.35

var player: CharacterBody3D
var city_door: Vector3
var city_safe: Vector3
var city_view: Vector3
var _room: Node3D
var _city_env: Environment
var _menu := false
var _hint: Label
var _exterior_lights: Dictionary


func bind(walker: CharacterBody3D, site: Dictionary) -> void:
	player = walker
	var axis: Vector3 = site.outward
	var entry: Vector3 = site.entry
	var side := axis.cross(Vector3.UP)
	city_door = entry + axis * 3.40 + side * 1.10
	city_safe = entry + axis * 2.6
	city_view = city_safe + axis
	_city_env = get_viewport().get_camera_3d().environment
	for child in get_parent().get_children():
		if child is DirectionalLight3D:
			_exterior_lights[child] = child.visible
	var label := Label3D.new()
	label.text = "СЛУЖЕБНЫЙ ЛИФТ\nАРХИВ • БЮРО • ЯРУС 12\nШАХТА • КУРЬЕРСКАЯ СТАНЦИЯ"
	label.font_size = 44
	label.pixel_size = .0043
	label.outline_size = 12
	label.modulate = Color("#d5dcc7")
	label.outline_modulate = Color("#202727")
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	label.no_depth_test = false
	add_child(label)
	label.global_position = city_door + Vector3.UP * 1.78

	var panel := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(.27,.33,.08)
	panel.mesh = box
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("#70847a")
	metal.emission_enabled = true
	metal.emission = Color("#57785d")
	metal.emission_energy_multiplier = .53
	panel.material_override = metal
	add_child(panel)
	panel.global_position = city_door + Vector3.UP * 1.13
	panel.rotation.y = atan2(side.x,side.z)

	var layer := CanvasLayer.new()
	layer.layer = 7
	add_child(layer)
	_hint = Label.new()
	layer.add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -204
	_hint.offset_bottom = -12
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint.add_theme_font_size_override("font_size", 19)
	_hint.add_theme_constant_override("outline_size", 10)
	_hint.add_theme_color_override("font_outline_color", Color("#141719"))


func _process(_delta: float) -> void:
	if _hint == null:
		return
	if _menu and not _in_reach():
		_menu = false
	if _menu:
		_hint.text = CHOICES
	elif _in_reach():
		_hint.text = "[E]  Служебный лифт"
	else:
		_hint.text = ""


func _in_reach() -> bool:
	if not is_instance_valid(player):
		return false
	var point: Vector3 = city_door if _room == null else _room.elevator_at()
	return (player.global_position + Vector3.UP * 1.05).distance_to(point) < ACTIVATE_RADIUS


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode
	if key == KEY_E and (_menu or _in_reach()):
		_menu = not _menu
		get_viewport().set_input_as_handled()
	elif _menu:
		if key == KEY_ESCAPE:
			_menu = false
		elif key == KEY_0:
			go_to("city")
		elif key in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]:
			go_to(STOPS[key - KEY_1])
		else:
			return
		get_viewport().set_input_as_handled()


func go_to(id: String) -> bool:
	if not is_instance_valid(player) or (id != "city" and not STOPS.has(id)):
		return false
	_menu = false
	if id == "city":
		# Selecting the city from the city is intentionally a no-op.
		if _room != null:
			get_viewport().get_camera_3d().environment = _city_env
			for light: DirectionalLight3D in _exterior_lights:
				light.visible = _exterior_lights[light]
			player.use_exterior(true)
			player.set_spawn(city_safe, city_view)
			remove_child(_room)
			_room.queue_free()
			_room = null
		return true

	if _room != null and _room.info.id == id:
		return true
	var destination := Interior.open(id)
	if destination == null:
		return false
	var old_room := _room
	add_child(destination)
	# Reserved off-map space gives interiors an independent light/fog setup.
	var slot := STOPS.find(id)
	destination.global_position = Vector3(24000 + slot * 600, -720, 24000)
	_room = destination
	var spawn: Vector3 = destination.spawn_at()
	for light: DirectionalLight3D in _exterior_lights:
		light.visible = false
	get_viewport().get_camera_3d().environment = _room.atmosphere
	player.use_exterior(_room.info.has("sky"))
	player.set_spawn(spawn, spawn + Vector3.FORWARD)
	if old_room != null:
		remove_child(old_room)
		old_room.queue_free()
	return true
