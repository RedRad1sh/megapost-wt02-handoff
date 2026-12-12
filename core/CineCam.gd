extends Node
## Кинокамера и атмосфера (debug и релиз).
##   F6 или C  — кинокамера вкл/выкл: плавный полёт с инерцией, сглаженный обзор, без HUD.
##               WASD — движение, Пробел/Ctrl — вверх/вниз, колесо — скорость, Shift — x4,
##               Q/E — крен, Z/X — фокусное (зум), R — сброс крена и зума,
##               K — ключевой кадр, P — проиграть пролёт по ключам, Backspace — очистить ключи,
##               [ / ] — длительность пролёта, H — скрыть подсказку.
##   F7 или V  — пресет атмосферы по кругу: выкл / «Пыль» / «Холод» / «Кино» / «Нуар».
##   F8 или B  — пылинки в воздухе вкл/выкл.
## Курьер на время полёта отключается и следует за камерой (стриминг мира идёт вокруг камеры).

const SHADER := preload("res://core/Atmosphere.gdshader")
const PATH_FILE := "user://cine_path.json"

const PRESETS := [
	{"name": "ВЫКЛ"},
	{"name": "ПЫЛЬ", "shadows_tint": Vector3(0.95, 0.97, 1.04), "highlights_tint": Vector3(1.1, 1.0, 0.84), "saturation": 0.72,
		"contrast": 1.06, "exposure": 1.02, "bloom": 0.45, "bloom_threshold": 0.55, "streak": 0.0, "vignette": 0.5,
		"grain": 0.06, "aberration": 0.0015, "letterbox": 0.0, "haze": 0.25, "haze_color": Vector3(0.8, 0.74, 0.64)},
	{"name": "ХОЛОД", "shadows_tint": Vector3(0.84, 0.97, 1.12), "highlights_tint": Vector3(1.0, 1.02, 1.04), "saturation": 0.6,
		"contrast": 1.16, "exposure": 0.95, "bloom": 0.3, "bloom_threshold": 0.6, "streak": 0.0, "vignette": 0.55,
		"grain": 0.04, "aberration": 0.002, "letterbox": 0.0, "haze": 0.12, "haze_color": Vector3(0.62, 0.72, 0.8)},
	{"name": "КИНО", "shadows_tint": Vector3(0.88, 1.0, 1.08), "highlights_tint": Vector3(1.12, 1.0, 0.86), "saturation": 0.82,
		"contrast": 1.12, "exposure": 1.0, "bloom": 0.5, "bloom_threshold": 0.5, "streak": 0.6, "vignette": 0.6,
		"grain": 0.05, "aberration": 0.003, "letterbox": 0.12, "haze": 0.15, "haze_color": Vector3(0.78, 0.74, 0.68)},
	{"name": "НУАР", "shadows_tint": Vector3(1.0, 1.0, 1.0), "highlights_tint": Vector3(1.04, 1.0, 0.94), "saturation": 0.05,
		"contrast": 1.3, "exposure": 1.05, "bloom": 0.55, "bloom_threshold": 0.55, "streak": 0.0, "vignette": 0.75,
		"grain": 0.09, "aberration": 0.0, "letterbox": 0.0, "haze": 0.2, "haze_color": Vector3(0.8, 0.8, 0.8)},
]

var active := false
var preset := 0

var _cam: Camera3D
var _player: CharacterBody3D
var _player_cam: Camera3D
var _vel := Vector3.ZERO
var _yaw := 0.0
var _pitch := 0.0
var _roll := 0.0
var _yaw_t := 0.0
var _pitch_t := 0.0
var _roll_t := 0.0
var _fov := 70.0
var _fov_t := 70.0
var _speed := 12.0
var _hidden: Array = []
var _hint: Label
var _hint_on := true
var _post: CanvasLayer
var _rect: ColorRect
var _dust: CPUParticles3D
var _dust_on := false
var _keys: Array = []          # [{"p": Vector3, "q": Quaternion, "fov": float}]
var _play := false
var _play_t := 0.0
var _play_len := 12.0
var _saved_layer := 1
var _saved_mask := 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_post = CanvasLayer.new()
	_post.layer = 90
	_post.name = "AtmospherePost"
	add_child(_post)
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	_rect.material = mat
	_rect.visible = false
	_post.add_child(_rect)
	var ui := CanvasLayer.new()
	ui.layer = 95
	add_child(ui)
	_hint = Label.new()
	_hint.position = Vector2(16, 16)
	_hint.add_theme_font_size_override("font_size", 15)
	_hint.add_theme_color_override("font_color", Color(1, 0.9, 0.7))
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.visible = false
	ui.add_child(_hint)
	_load_keys()


func _input(event: InputEvent) -> void:
	if get_tree().paused:  # меню паузы: дебаг-клавиши не работают
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		match k.physical_keycode:
			KEY_F6, KEY_C:
				set_active(not active)
				get_viewport().set_input_as_handled()
				return
			KEY_F7, KEY_V:
				set_preset((preset + 1) % PRESETS.size())
				get_viewport().set_input_as_handled()
				return
			KEY_F8, KEY_B:
				_set_dust(not _dust_on)
				get_viewport().set_input_as_handled()
				return
		if not active:
			return
		match k.physical_keycode:
			KEY_K:
				_keys.append({"p": _cam.global_position, "q": _cam.global_transform.basis.get_rotation_quaternion(), "fov": _fov})
				_save_keys()
				_flash("Ключ %d" % _keys.size())
			KEY_P:
				if _keys.size() >= 2:
					_play = not _play
					_play_t = 0.0
				else:
					_flash("Нужно минимум 2 ключа (K)")
			KEY_BACKSPACE:
				_keys.clear()
				_play = false
				_save_keys()
				_flash("Ключи очищены")
			KEY_BRACKETLEFT:
				_play_len = maxf(3.0, _play_len - 2.0)
			KEY_BRACKETRIGHT:
				_play_len = minf(180.0, _play_len + 2.0)
			KEY_R:
				_roll_t = 0.0
				_fov_t = 70.0
			KEY_H:
				_hint_on = not _hint_on
		get_viewport().set_input_as_handled()
	if not active:
		return
	if event is InputEventMouseMotion and not _play:
		var m := event as InputEventMouseMotion
		var sens := 0.0022 * (_fov / 70.0)
		_yaw_t -= m.relative.x * sens
		_pitch_t = clampf(_pitch_t - m.relative.y * sens, -1.5, 1.5)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP:
			_speed = clampf(_speed * 1.25, 0.5, 800.0)
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_speed = clampf(_speed / 1.25, 0.5, 800.0)
		get_viewport().set_input_as_handled()


func set_active(on: bool) -> void:
	if on == active:
		return
	_player = get_tree().get_first_node_in_group("player_courier") as CharacterBody3D
	if on:
		if _player == null:
			return
		_player_cam = _player.get_node_or_null("Head/Camera3D") as Camera3D
		if _player_cam == null:
			return
		_cam = Camera3D.new()
		_cam.name = "CineCamera"
		_cam.far = _player_cam.far
		_cam.near = _player_cam.near
		_cam.cull_mask = _player_cam.cull_mask
		_cam.environment = _player_cam.environment
		_cam.attributes = _player_cam.attributes
		get_tree().current_scene.add_child(_cam)
		_cam.global_transform = _player_cam.global_transform
		var e := _cam.global_transform.basis.get_euler()
		_pitch = e.x
		_yaw = e.y
		_roll = 0.0
		_pitch_t = _pitch
		_yaw_t = _yaw
		_roll_t = 0.0
		_fov = _player_cam.fov
		_fov_t = _fov
		_vel = Vector3.ZERO
		_cam.current = true
		if _player.has_method("cancel_grapple"):
			_player.call("cancel_grapple")
		_saved_layer = _player.collision_layer
		_saved_mask = _player.collision_mask
		_player.collision_layer = 0
		_player.collision_mask = 0
		_player.velocity = Vector3.ZERO
		_player.set_physics_process(false)
		_player.set_process_unhandled_input(false)
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_hide_ui(true)
		if _dust:
			_dust.reparent(_cam, false)
	else:
		_play = false
		if is_instance_valid(_player):
			_player.collision_layer = _saved_layer
			_player.collision_mask = _saved_mask
			_player.set_physics_process(true)
			_player.set_process_unhandled_input(true)
			var streamer := get_tree().get_first_node_in_group("world_streamer")
			if streamer and streamer.has_method("nearest_safe_node") and _player.has_method("_spectator_position_is_invalid") and _player.call("_spectator_position_is_invalid"):
				_player.global_position = streamer.nearest_safe_node(_player.global_position)
		if _dust and is_instance_valid(_player_cam):
			_dust.reparent(_player_cam, false)
		if is_instance_valid(_player_cam):
			_player_cam.current = true
		if is_instance_valid(_cam):
			_cam.queue_free()
		_cam = null
		_hide_ui(false)
	active = on
	_hint.visible = on and _hint_on


func set_preset(i: int) -> void:
	preset = i
	var p: Dictionary = PRESETS[i]
	_rect.visible = i > 0
	var mat := _rect.material as ShaderMaterial
	for k in p:
		if k != "name":
			mat.set_shader_parameter(k, p[k])
	_flash("Атмосфера: %s" % p.name)


func _process(delta: float) -> void:
	if not active or not is_instance_valid(_cam):
		return
	if _play:
		_play_path(delta)
	else:
		_fly(delta)
	if is_instance_valid(_player):
		_player.global_position = _cam.global_position - Vector3.UP * 1.6
	_hint.visible = _hint_on
	if _hint_on:
		_hint.text = "КИНОКАМЕРА · C выкл · %s · %.1f м/с · фокус %d° · ключей %d · пролёт %d с%s\nWASD/Пробел/Ctrl · колесо скорость · Shift x4 · Q/E крен · Z/X зум · R сброс · K ключ · P пролёт · Backspace очистить · [ ] длительность · V атмосфера · B пыль · H скрыть" % [
			PRESETS[preset].name, _speed, int(_fov), _keys.size(), int(_play_len), " · ИДЁТ ПРОЛЁТ" if _play else ""]


func _fly(delta: float) -> void:
	var b := _cam.global_transform.basis
	var dir := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): dir -= b.z
	if Input.is_physical_key_pressed(KEY_S): dir += b.z
	if Input.is_physical_key_pressed(KEY_A): dir -= b.x
	if Input.is_physical_key_pressed(KEY_D): dir += b.x
	if Input.is_physical_key_pressed(KEY_SPACE): dir += Vector3.UP
	if Input.is_physical_key_pressed(KEY_CTRL): dir += Vector3.DOWN
	if Input.is_physical_key_pressed(KEY_Q): _roll_t += delta * 0.6
	if Input.is_physical_key_pressed(KEY_E): _roll_t -= delta * 0.6
	if Input.is_physical_key_pressed(KEY_Z): _fov_t = maxf(12.0, _fov_t - delta * 25.0)
	if Input.is_physical_key_pressed(KEY_X): _fov_t = minf(110.0, _fov_t + delta * 25.0)
	var want := dir.normalized() * _speed * (4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	# Инерция: разгон/торможение ~0.6 с, обзор сглажен ~0.25 с.
	_vel = _vel.lerp(want, 1.0 - exp(-delta * 4.0))
	_cam.global_position += _vel * delta
	var k := 1.0 - exp(-delta * 9.0)
	_yaw = lerp_angle(_yaw, _yaw_t, k)
	_pitch = lerpf(_pitch, _pitch_t, k)
	_roll = lerpf(_roll, _roll_t, 1.0 - exp(-delta * 3.0))
	_fov = lerpf(_fov, _fov_t, 1.0 - exp(-delta * 4.0))
	_cam.global_basis = Basis.from_euler(Vector3(_pitch, _yaw, 0.0)) * Basis(Vector3.BACK, _roll)
	_cam.fov = _fov


## Пролёт: Catmull-Rom по позициям, сферическая интерполяция поворотов, скорость равномерная по длине.
func _play_path(delta: float) -> void:
	_play_t += delta / _play_len
	if _play_t >= 1.0:
		_play = false
		_play_t = 1.0
	var n := _keys.size()
	var lens: Array[float] = [0.0]
	for i in range(1, n):
		lens.append(lens[i - 1] + maxf(0.01, (_keys[i].p as Vector3).distance_to(_keys[i - 1].p)))
	var total: float = lens[n - 1]
	var s := smoothstep(0.0, 1.0, _play_t) * total
	var i0 := 0
	while i0 < n - 2 and lens[i0 + 1] < s:
		i0 += 1
	var t := (s - lens[i0]) / maxf(0.001, lens[i0 + 1] - lens[i0])
	var p0: Vector3 = _keys[maxi(i0 - 1, 0)].p
	var p1: Vector3 = _keys[i0].p
	var p2: Vector3 = _keys[i0 + 1].p
	var p3: Vector3 = _keys[mini(i0 + 2, n - 1)].p
	_cam.global_position = p1.cubic_interpolate(p2, p0, p3, t)
	var q: Quaternion = (_keys[i0].q as Quaternion).slerp(_keys[i0 + 1].q, smoothstep(0.0, 1.0, t))
	_cam.global_basis = Basis(q)
	_cam.fov = lerpf(float(_keys[i0].fov), float(_keys[i0 + 1].fov), t)
	if not _play:
		var e := _cam.global_basis.get_euler()
		_pitch = e.x
		_yaw = e.y
		_pitch_t = _pitch
		_yaw_t = _yaw
		_roll = 0.0
		_roll_t = 0.0
		_fov = _cam.fov
		_fov_t = _fov


func _hide_ui(hide: bool) -> void:
	if hide:
		_hidden.clear()
		for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
			var cl := n as CanvasLayer
			if cl.visible and cl != _post and not is_ancestor_of(cl):
				cl.visible = false
				_hidden.append(cl)
	else:
		for cl in _hidden:
			if is_instance_valid(cl):
				(cl as CanvasLayer).visible = true
		_hidden.clear()


## Пылинки вокруг камеры: редкие светлые точки, медленно оседают.
func _set_dust(on: bool) -> void:
	_dust_on = on
	if on and _dust == null:
		_dust = CPUParticles3D.new()
		_dust.name = "Dust"
		_dust.amount = 700
		_dust.lifetime = 14.0
		_dust.preprocess = 14.0
		_dust.local_coords = false
		_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_dust.emission_box_extents = Vector3(18, 10, 18)
		_dust.direction = Vector3(0.3, -1, 0.1)
		_dust.spread = 60.0
		_dust.gravity = Vector3(0, -0.04, 0)
		_dust.initial_velocity_min = 0.05
		_dust.initial_velocity_max = 0.25
		_dust.scale_amount_min = 0.5
		_dust.scale_amount_max = 1.4
		var q := QuadMesh.new()
		q.size = Vector2(0.035, 0.035)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1.0, 0.93, 0.8, 0.35)
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = 0.3
		m.distance_fade_max_distance = 1.5
		q.material = m
		_dust.mesh = q
		_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var host: Node3D = _cam if active and is_instance_valid(_cam) else null
		if host == null:
			var pl := get_tree().get_first_node_in_group("player_courier") as Node3D
			host = pl.get_node_or_null("Head/Camera3D") as Node3D if pl else null
		if host == null:
			_dust.free()
			_dust = null
			_dust_on = false
			return
		host.add_child(_dust)
	if _dust:
		_dust.emitting = on
		_dust.visible = on
	_flash("Пыль: %s" % ("ВКЛ" if on else "ВЫКЛ"))


func _flash(text: String) -> void:
	var qa := get_node_or_null("/root/QATools")
	if qa and qa.has_method("_status"):
		qa.call("_status", text)
	else:
		print(text)


func _save_keys() -> void:
	var arr := []
	for k in _keys:
		var p: Vector3 = k.p
		var q: Quaternion = k.q
		arr.append([p.x, p.y, p.z, q.x, q.y, q.z, q.w, k.fov])
	var f := FileAccess.open(PATH_FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(arr))


func _load_keys() -> void:
	if not FileAccess.file_exists(PATH_FILE):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH_FILE))
	if data is Array:
		for a in data:
			_keys.append({"p": Vector3(a[0], a[1], a[2]), "q": Quaternion(a[3], a[4], a[5], a[6]), "fov": float(a[7])})
