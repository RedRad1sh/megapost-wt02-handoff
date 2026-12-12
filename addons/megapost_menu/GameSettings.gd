extends Node
## Автозагрузка GameSettings: хранит настройки в user://megapost_settings.cfg и применяет
## их к окну, звуковым шинам, вводу и HUD. Значения по умолчанию = параметры проекта.
## Ключи плоские: "раздел/параметр". Меню (addons/megapost_menu) пишет сюда и слушает changed.

signal changed(key: String, value: Variant)
signal bindings_changed

const Style = preload("res://addons/megapost_menu/MenuStyle.gd")

const PATH := "user://megapost_settings.cfg"
const MAIN_SCENE := "res://world/MainGame.tscn"
const BUSES: Array[String] = ["Master", "Music", "SFX", "Voice", "Ambience"]
const BUS_LABELS := {
	"Master": "ОБЩАЯ ГРОМКОСТЬ", "Music": "МУЗЫКА", "SFX": "ЭФФЕКТЫ",
	"Voice": "ГОЛОСА", "Ambience": "ФОН МЕГАСТРУКТУРЫ",
}
const AUDIO_DESCRIPTIONS := {
	"Master": "Все шины сразу",
	"Music": "Фоновые треки из assets/audio/music/ (если добавлены)",
	"SFX": "Шаги, сканеры, бумага, штампы",
	"Voice": "Радиоголоса и реплики персонажей",
	"Ambience": "Гул мегаструктуры",
}
const RESOLUTIONS: Array[String] = ["1280x720", "1366x768", "1440x810", "1600x900", "1920x1080", "2560x1440"]
const WINDOW_MODES: Array[String] = ["ОКОННЫЙ", "БЕЗ РАМКИ", "ПОЛНОЭКРАННЫЙ"]
const VSYNC_MODES: Array[String] = ["ВЫКЛ", "ВКЛ", "АДАПТИВНАЯ"]
const FPS_LIMITS: Array[int] = [0, 30, 60, 120]
const FPS_LABELS: Array[String] = ["ПО ПРОФИЛЮ", "30", "60", "120"]
const ACTION_LABELS := {
	"move_forward": "Вперёд", "move_back": "Назад", "move_left": "Влево", "move_right": "Вправо",
	"jump": "Прыжок / вольт", "sprint": "Бег", "crouch": "Кувырок / подкат",
	"interact": "Взаимодействие", "throw_drop_item": "Бросить / опустить груз",
	"grapple": "Гарпун-захват", "inspect_or_open": "Личный блокнот",
	"regenerate_route": "Перестроить маршрут", "toggle_gpu_quality": "Профиль графики",
	"dialogue_choice_1": "Диалог · вариант 1", "dialogue_choice_2": "Диалог · вариант 2",
	"pause_menu": "Пауза / назад",
}
const DEFAULTS := {
	"video/window_mode": 0,
	"video/resolution": "1440x810",
	"video/vsync": 1,
	"video/fps_limit": 0,
	"video/brightness": 1.0,
	"graphics/profile": "low",
	"graphics/render_scale": 0,
	"graphics/msaa": -1,
	"graphics/shadows": -1,
	"graphics/draw_distance": -1,
	"graphics/glow": -1,
	"graphics/color_grade": true,
	"graphics/fov": 68.0,
	"graphics/glass_blur": true,
	"audio/Master": 1.0, "audio/Music": 0.8, "audio/SFX": 1.0, "audio/Voice": 1.0, "audio/Ambience": 0.9,
	"input/sensitivity": 1.0,
	"input/invert_y": false,
	"input/bindings": {},
	"interface/ui_scale": 1.0,
	"interface/show_motion": true,
}
## Какие ключи какой странице настроек принадлежат (для «по умолчанию»).
const PAGES := {
	"video": ["video/window_mode", "video/resolution", "video/vsync", "video/fps_limit", "video/brightness"],
	"graphics": ["graphics/profile", "graphics/render_scale", "graphics/msaa", "graphics/shadows",
		"graphics/draw_distance", "graphics/glow", "graphics/color_grade", "graphics/fov", "graphics/glass_blur"],
	"audio": ["audio/Master", "audio/Music", "audio/SFX", "audio/Voice", "audio/Ambience"],
	"input": ["input/sensitivity", "input/invert_y", "input/bindings"],
	"interface": ["interface/ui_scale", "interface/show_motion"],
}

var _values: Dictionary = {}
var _default_keys: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_values = DEFAULTS.duplicate(true)
	_load()
	apply_audio()
	apply_video()


# ---------- Чтение / запись ----------

func get_value(key: String) -> Variant:
	return _values.get(key, DEFAULTS.get(key))


func set_value(key: String, value: Variant) -> void:
	if not DEFAULTS.has(key) or typeof(value) != typeof(DEFAULTS[key]) or not _valid_graphics_value(key, value):
		return
	if _values.get(key) == value:
		return
	_values[key] = value
	_apply_key(key)
	_save()
	changed.emit(key, value)


## Сброс страницы к параметрам проекта.
func reset_page(page: String) -> void:
	if page == "graphics":
		# Reset once: don't rebuild shadow buffers repeatedly or reload the city mid-apply.
		for key: String in PAGES.graphics:
			_values[key] = DEFAULTS[key]
		apply_graphics(get_tree())
		apply_interface(get_tree())
		_save()
		for key: String in PAGES.graphics:
			changed.emit(key, DEFAULTS[key])
		return
	for key in PAGES.get(page, []):
		if key == "input/bindings":
			reset_bindings()
			continue
		set_value(key, DEFAULTS[key])


## Полный сброс (тесты, «сбросить всё»).
func reset_all() -> void:
	_values = DEFAULTS.duplicate(true)
	reset_bindings()
	apply_audio()
	apply_video()
	apply_graphics(get_tree())
	apply_interface(get_tree())
	_save()


func resolution_options() -> Array[String]:
	var out: Array[String] = []
	var screen := Vector2i.ZERO if DisplayServer.get_name() == "headless" else DisplayServer.screen_get_size()
	for res in RESOLUTIONS:
		var size := _parse_resolution(res)
		if screen.x <= 0 or (size.x <= screen.x and size.y <= screen.y):
			out.append(res)
	var current := String(get_value("video/resolution"))
	if not out.has(current):
		out.append(current)
	return out


func _parse_resolution(text: String) -> Vector2i:
	var parts := text.split("x")
	if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
		return Vector2i(int(parts[0]), int(parts[1]))
	return Vector2i(1440, 810)


func _apply_key(key: String) -> void:
	if key == "graphics/profile" or GraphicsProfile.CUSTOM_VALUES.has(key) or key == "graphics/color_grade":
		apply_graphics(get_tree())
	elif key == "graphics/fov" or key == "video/brightness":
		apply_scene_visuals(get_tree())
	elif key.begins_with("video/"):
		apply_video()
	elif key.begins_with("audio/"):
		apply_audio()
	elif key == "input/sensitivity" or key == "input/invert_y":
		apply_input(get_tree())
	elif key == "input/bindings":
		apply_key_bindings()
		bindings_changed.emit()
	elif key.begins_with("interface/") or key == "graphics/glass_blur":
		apply_interface(get_tree())


# ---------- Видео ----------

func apply_video() -> void:
	if DisplayServer.get_name() != "headless":
		var mode := int(get_value("video/window_mode"))
		if mode == 2:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		else:
			if DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, mode == 1)
			var screen := DisplayServer.screen_get_size()
			var size := _parse_resolution(String(get_value("video/resolution")))
			size = Vector2i(mini(size.x, screen.x), mini(size.y, screen.y))
			if mode == 1:
				size = screen
			DisplayServer.window_set_size(size)
			var origin := DisplayServer.screen_get_position()
			DisplayServer.window_set_position(origin + (screen - size) / 2)
		DisplayServer.window_set_vsync_mode(int(get_value("video/vsync")) as DisplayServer.VSyncMode)
	Engine.max_fps = _target_fps()


func _target_fps() -> int:
	var limit := int(get_value("video/fps_limit"))
	if limit > 0:
		return limit
	return 0 if get_value("graphics/profile") == "high" else 60


# ---------- Звук ----------

func apply_audio() -> void:
	for bus in BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index < 0:
			continue
		var volume := clampf(float(get_value("audio/" + bus)), 0.0, 1.0)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, 0.0001)))
		AudioServer.set_bus_mute(index, volume <= 0.001)


# ---------- Графика ----------

func apply_graphics(tree: SceneTree) -> void:
	GraphicsProfile.apply(String(get_value("graphics/profile")), tree, _values)
	Engine.max_fps = _target_fps()
	apply_scene_visuals(tree)


func effective_graphics() -> Dictionary:
	return GraphicsProfile.resolve(String(get_value("graphics/profile")), _values)


func cycle_graphics_profile() -> void:
	var presets := GraphicsProfile.PROFILES
	set_value("graphics/profile", presets[(presets.find(get_value("graphics/profile")) + 1) % presets.size()])


func _valid_graphics_value(key: String, value: Variant) -> bool:
	if key == "graphics/profile":
		return value in GraphicsProfile.PROFILES
	if GraphicsProfile.CUSTOM_VALUES.has(key):
		return value in GraphicsProfile.CUSTOM_VALUES[key]
	return true


## Всё, чему нужна живая сцена: профиль, яркость, поле зрения, мышь, HUD.
func apply_session(tree: SceneTree) -> void:
	apply_graphics(tree)
	apply_input(tree)
	apply_interface(tree)


## Яркость (экспозиция окружения) и поле зрения — нужны живые узлы сцены.
func apply_scene_visuals(tree: SceneTree) -> void:
	var streamer := tree.get_first_node_in_group("world_streamer")
	if streamer != null:
		var world_environment: WorldEnvironment = streamer.get("world_environment")
		if world_environment != null and world_environment.environment != null:
			var env := world_environment.environment
			var base_exposure := float(env.get_meta(&"base_exposure", env.tonemap_exposure))
			env.set_meta(&"base_exposure", base_exposure)
			env.tonemap_exposure = base_exposure * float(get_value("video/brightness"))
	var scene := tree.current_scene
	if scene != null:
		var player := scene.get_node_or_null("PlayerCourier")
		if player != null:
			var camera: Camera3D = player.get("camera")
			if camera != null:
				camera.fov = float(get_value("graphics/fov"))


# ---------- Ввод ----------

## Чувствительность (множитель от базовой) и инверсия мыши для всех контроллеров сцены.
func apply_input(tree: SceneTree) -> void:
	var scene := tree.current_scene
	if scene == null:
		return
	var factor := float(get_value("input/sensitivity"))
	var invert := bool(get_value("input/invert_y"))
	for node in scene.find_children("*", "CharacterBody3D", true, false):
		if not ("mouse_sensitivity" in node):
			continue
		if not node.has_meta("base_sensitivity"):
			node.set_meta("base_sensitivity", node.mouse_sensitivity)
		node.mouse_sensitivity = float(node.get_meta("base_sensitivity")) * factor
		if "invert_y" in node:
			node.invert_y = invert


## Запомнить заводские клавиши (вызывает GameManager после сборки InputMap).
func capture_default_keys() -> void:
	_default_keys.clear()
	for action in ACTION_LABELS:
		_default_keys[action] = current_key(action)


func apply_key_bindings() -> void:
	var bindings: Dictionary = get_value("input/bindings")
	for action in bindings:
		if not InputMap.has_action(action):
			continue
		_erase_key_events(action)
		_add_key_event(action, int(bindings[action]))


func reset_bindings() -> void:
	_values["input/bindings"] = {}
	for action in _default_keys:
		if not InputMap.has_action(action):
			continue
		_erase_key_events(action)
		_add_key_event(action, int(_default_keys[action]))
	_save()
	bindings_changed.emit()
	changed.emit("input/bindings", {})


## Привязать клавишу. Если она уже занята другим действием — обмен (без дублей).
func rebind(action: String, keycode: int) -> void:
	if not InputMap.has_action(action):
		return
	var bindings: Dictionary = (get_value("input/bindings") as Dictionary).duplicate()
	var other := action_for_key(keycode)
	if other != "" and other != action:
		bindings[other] = current_key(action)
		_erase_key_events(other)
		_add_key_event(other, int(bindings[other]))
	bindings[action] = keycode
	_erase_key_events(action)
	_add_key_event(action, keycode)
	_values["input/bindings"] = bindings
	_save()
	bindings_changed.emit()
	changed.emit("input/bindings", bindings)


func action_for_key(keycode: int) -> String:
	for action in ACTION_LABELS:
		if current_key(action) == keycode:
			return action
	return ""


func current_key(action: String) -> int:
	if not InputMap.has_action(action):
		return 0
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return (event as InputEventKey).physical_keycode
	return 0


## Подпись текущей клавиши действия (для HUD и подсказок).
func binding_label(action: String) -> String:
	return Style.key_label(current_key(action))


func default_binding_label(action: String) -> String:
	return Style.key_label(int(_default_keys.get(action, 0)))


func _erase_key_events(action: String) -> void:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			InputMap.action_erase_event(action, event)


func _add_key_event(action: String, keycode: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode as Key
	InputMap.action_add_event(action, event)


# ---------- Интерфейс ----------

func apply_interface(tree: SceneTree) -> void:
	for glass in tree.root.find_children("CourierHUD", "CanvasLayer", true, false):
		glass.ui_scale = float(get_value("interface/ui_scale"))
		glass.show_motion = bool(get_value("interface/show_motion"))
		if glass.has_method("set_glass_blur"):
			glass.call("set_glass_blur", bool(get_value("graphics/glass_blur")))
		if "drop_key" in glass:
			glass.drop_key = binding_label("throw_drop_item")
		if "notebook_key" in glass:
			glass.notebook_key = binding_label("inspect_or_open")
		if glass.has_method("_resize_layout"):
			glass.call_deferred("_resize_layout")


# ---------- Файл ----------

var _dirty := false
var _saving := false


func _save() -> void:
	# Записываем не чаще раза в 0.35 с: ползунок меняет значение каждый кадр.
	_dirty = true
	if _saving:
		return
	_saving = true
	await get_tree().create_timer(0.35, true, false, true).timeout
	if _dirty: flush()
	_saving = false


## Немедленная запись (тесты, выход из игры).
func flush() -> void:
	_dirty = false
	_write()


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE and _dirty:
		flush()


func _write() -> void:
	var cfg := ConfigFile.new()
	for key in _values:
		var parts := (key as String).split("/")
		cfg.set_value(parts[0], parts[1], _values[key])
	var error := cfg.save(PATH)
	if error != OK: push_warning("Не удалось сохранить настройки: " + error_string(error))


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for key in DEFAULTS:
		var parts := (key as String).split("/")
		var value: Variant = cfg.get_value(parts[0], parts[1], null)
		if value == null:
			continue
		if typeof(value) != typeof(DEFAULTS[key]) or not _valid_graphics_value(key, value):
			continue
		_values[key] = value
