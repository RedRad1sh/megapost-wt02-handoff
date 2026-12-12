extends CanvasLayer
## Меню паузы: Esc — открыть / назад. Ставит дерево на паузу и показывает мышь.
## Страницы: сводка смены, настройки (видео · графика · звук · управление · интерфейс), лицензии.
## Стиль — стеклянный HUD: DejaVu, палитра консоли курьера, тонкие линии.

const Style = preload("res://addons/megapost_menu/MenuStyle.gd")
const Plate = preload("res://addons/megapost_menu/MenuPlate.gd")
const SettingsPanel = preload("res://addons/megapost_menu/SettingsPanel.gd")
const MAIN_MENU_SCENE := "res://addons/megapost_menu/MainMenu.tscn"
const LICENSES_PATH := "res://addons/megapost_menu/LICENSES.txt"
const SETTINGS_PAGES: Array[String] = ["video", "graphics", "audio", "input", "interface"]
const SUMMARY_ACTIONS: Array[String] = [
	"move_forward", "sprint", "jump", "crouch", "interact", "throw_drop_item", "grapple", "inspect_or_open", "regenerate_route", "pause_menu",
]
const FRAME_MAX := Vector2(1080.0, 650.0)

var hidden_actions: Array[String] = []
var scenario_address: Callable
var restart_scenario: Callable
var _restart: Button
var _restart_pending := false
var page := "summary"

var _screen: Control
var _layout: Control
var _frame: PanelContainer
var _nav: VBoxContainer
var _nav_buttons: Dictionary = {}
var _summary: VBoxContainer
var _summary_order: VBoxContainer
var _summary_keys: GridContainer
var _settings: PanelContainer
var _licenses: VBoxContainer
var _licenses_text: RichTextLabel
var _footer: Label
var _status: Label
var _mouse_was_captured := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false
	_screen.resized.connect(_relayout)
	GameSettings.changed.connect(_on_setting_changed)
	_relayout.call_deferred()


func _input(event: InputEvent) -> void:
	if _settings.is_listening() and event is InputEventKey and event.pressed:
		_settings.capture_key(event)
		get_viewport().set_input_as_handled()
		return
	if not _is_pause_pressed(event):
		return
	if not visible:
		# Дневник закрывается тем же Esc — не перехватываем.
		if GameManager.is_notebook_open:
			return
		open()
	elif _settings.visible and _settings.has_open_popup():
		return  # открытый список OptionButton закроется сам
	else:
		_back()
	get_viewport().set_input_as_handled()


func _is_pause_pressed(event: InputEvent) -> bool:
	if InputMap.has_action("pause_menu"):
		return event.is_action_pressed("pause_menu")
	return event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE


# ---------- Открытие / закрытие ----------

func open() -> void:
	if visible:
		return
	_mouse_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = true
	visible = true
	_show_page("summary")


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	if _mouse_was_captured:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _back() -> void:
	if page == "summary":
		close()
	else:
		_show_page("summary")


func _confirm_restart() -> void:
	if not _restart_pending:
		_restart_pending = true
		_restart.text = "Сбросить заказ и начать?"
		return
	close()
	restart_scenario.call_deferred()


func _show_page(name: String) -> void:
	_restart_pending = false
	if _restart:
		_restart.text = "Начать пролог заново"
	page = name
	_summary.visible = name == "summary"
	_settings.visible = SETTINGS_PAGES.has(name)
	_licenses.visible = name == "licenses"
	if _settings.visible:
		_settings.show_page(name)
	if _summary.visible:
		_refresh_summary()
	if _licenses.visible:
		_ensure_licenses()
	for key in _nav_buttons:
		(_nav_buttons[key] as Button).set_pressed_no_signal(key == name)
	_footer.text = "[Esc] назад   ·   [↑↓] выбор   ·   [Enter] подтвердить" if page != "summary" \
		else "[Esc] продолжить   ·   [↑↓] выбор   ·   [Enter] подтвердить"
	var first: Button = _nav_buttons.get("summary") if page == "summary" else _nav_buttons.get(name)
	if first != null:
		first.grab_focus.call_deferred()


func _to_main_menu() -> void:
	get_tree().paused = false
	visible = false
	# Leaving the shift abandons its modal, not its story callback. Otherwise
	# opening the obstacle course from the intro leaves the new courier frozen.
	if GameManager.is_dialogue_open:
		GameManager.current_dialogue_callback = Callable()
		GameManager.close_dialogue()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


# ---------- Сборка ----------

func _build() -> void:
	_screen = Control.new()
	_screen.name = "Screen"
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.theme = Style.build_theme()
	add_child(_screen)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.010, 0.018, 0.028, 0.64)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(dim)

	_layout = Control.new()
	_layout.name = "Layout"
	_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(_layout)

	_frame = Plate.new()
	_frame.name = "Frame"
	_layout.add_child(_frame)

	var frame_box := VBoxContainer.new()
	frame_box.add_theme_constant_override("separation", 10)
	_frame.add_child(frame_box)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame_box.add_child(columns)

	_nav = VBoxContainer.new()
	_nav.add_theme_constant_override("separation", 2)
	_nav.custom_minimum_size.x = 236.0
	columns.add_child(_nav)

	var divider := ColorRect.new()
	divider.color = Color(Style.RAIL_SOLID, 0.35)
	divider.custom_minimum_size.x = 1.0
	divider.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_child(divider)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_child(content)

	# Левая колонка: заголовок и навигация.
	var title := Style.heading("ПАУЗА", 24)
	_nav.add_child(title)
	_status = Style.mono("")
	_nav.add_child(_status)
	_nav.add_child(Style.hairline())
	var resume := Style.button("Продолжить", 15, 236.0)
	resume.pressed.connect(close)
	_nav_add(resume)
	if restart_scenario.is_valid():
		_restart = Style.button("Начать пролог заново", 15, 236.0)
		_restart.pressed.connect(_confirm_restart)
		_nav_add(_restart)
	_nav.add_child(Style.spacer())
	_nav_header("НАСТРОЙКИ")
	for settings_page in SETTINGS_PAGES:
		_nav_page(settings_page, SettingsPanel.PAGE_TITLES[settings_page][0])
	_nav_header("СЛУЖЕБНОЕ")
	_nav_page("summary", "Сводка смены")
	_nav_page("licenses", "Лицензии")
	_nav.add_child(Style.spacer())
	_nav.add_child(Style.hairline())
	var main_menu := Style.button("Главное меню", 15, 236.0)
	main_menu.pressed.connect(_to_main_menu)
	_nav_add(main_menu)
	var quit := Style.button("Выход", 15, 236.0)
	quit.pressed.connect(func() -> void: get_tree().quit())
	_nav_add(quit)

	# Правая колонка: страницы.
	_summary = VBoxContainer.new()
	_summary.add_theme_constant_override("separation", 10)
	_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(_summary)

	_settings = SettingsPanel.new()
	_settings.hidden_actions = hidden_actions
	_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings.back_requested.connect(_show_page.bind("summary"))
	content.add_child(_settings)

	_licenses = VBoxContainer.new()
	_licenses.add_theme_constant_override("separation", 6)
	_licenses.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_licenses.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_licenses)

	frame_box.add_child(Style.hairline())
	_footer = Style.mono("")
	frame_box.add_child(_footer)


func _nav_header(text: String) -> void:
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 4)
	pad.add_child(Style.mono(text, 11, Color(Style.MUTED, 0.85)))
	_nav.add_child(pad)


func _nav_add(button: Button) -> void:
	button.pressed.connect(_click)
	_nav.add_child(button)


func _nav_page(key: String, text: String) -> void:
	var button := Style.button(text, 15, 236.0)
	button.toggle_mode = true
	button.pressed.connect(_show_page.bind(key))
	_nav_add(button)
	_nav_buttons[key] = button


func _click() -> void:
	if AudioDirector.get("sfx_player") != null:
		AudioDirector.play_tone_burst(1180.0, 0.035)


func _relayout() -> void:
	var screen := _screen.size
	if screen.x <= 0.0 or screen.y <= 0.0:
		return
	var factor := Style.scale_factor(screen, float(GameSettings.get_value("interface/ui_scale")))
	_layout.scale = Vector2.ONE * factor
	var logical := screen / factor
	_layout.size = logical
	var frame_size := Vector2(minf(logical.x - 32.0, FRAME_MAX.x), minf(logical.y - 32.0, FRAME_MAX.y))
	_frame.set_deferred("size", frame_size)
	_frame.position = (logical - frame_size) * 0.5


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key == "interface/ui_scale":
		_relayout.call_deferred()


# ---------- Страница «Сводка» ----------

func _refresh_summary() -> void:
	var parcel: Variant = GameManager.get("active_parcel")
	var order_text := "НЕТ АКТИВНОГО ЗАКАЗА"
	if parcel != null:
		order_text = "ЗАКАЗ %s   ·   %s" % [parcel.get("id"), parcel.get("target_address")]
	_status.text = "ДОСТАВЛЕНО: %d   ·   ПРОФИЛЬ: %s" % [
		GameManager.deliveries_total,
		String(GameSettings.get_value("graphics/profile")).to_upper(),
	]
	for child in _summary.get_children():
		_summary.remove_child(child)
		child.queue_free()

	var order := Plate.new()
	order.framed = false
	order.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_summary.add_child(order)
	_summary_order = VBoxContainer.new()
	_summary_order.add_theme_constant_override("separation", 3)
	order.add_child(_summary_order)
	if scenario_address.is_valid():
		order_text = scenario_address.call()
	_summary_line("ЗАКАЗ", order_text, Style.CAUTION if parcel == null else Style.TEXT)
	_summary_line("ДОСТАВЛЕНО ЗА ВСЁ ВРЕМЯ", "%d" % GameManager.deliveries_total)
	_summary_line("ПИСЕМ ПРОЧИТАНО", "%d" % JournalManager.read_letters.size())
	_summary_line("ЯЧЕЕК ПОСЕЩЕНО", "%d" % JournalManager.visited_cells.size())

	var controls := Plate.new()
	controls.framed = false
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_summary.add_child(controls)
	var controls_box := VBoxContainer.new()
	controls_box.add_theme_constant_override("separation", 6)
	controls.add_child(controls_box)
	controls_box.add_child(Style.mono("УПРАВЛЕНИЕ · НАЗНАЧЕНИЕ МЕНЯЕТСЯ В РАЗДЕЛЕ «УПРАВЛЕНИЕ»", 11))
	_summary_keys = GridContainer.new()
	_summary_keys.columns = 2
	_summary_keys.add_theme_constant_override("h_separation", 18)
	_summary_keys.add_theme_constant_override("v_separation", 3)
	controls_box.add_child(_summary_keys)
	for action in SUMMARY_ACTIONS:
		if action in hidden_actions:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(Style.keycap(GameSettings.binding_label(action)))
		row.add_child(Style.label(GameSettings.ACTION_LABELS.get(action, action), 14, Style.MUTED))
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_summary_keys.add_child(row)

	_summary.add_child(Style.mono("%s   ·   GODOT %s   ·   %s" % [
		ProjectSettings.get_setting("application/config/name"),
		Engine.get_version_info().string,
		GraphicsProfile.label(String(GameSettings.get_value("graphics/profile"))),
	]))


func _summary_line(title: String, value: String, color: Color = Style.TEXT) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var t := Style.mono(title, 11)
	t.custom_minimum_size.x = 190.0
	row.add_child(t)
	row.add_child(Style.label(value, 15, color, Style.MONO))
	_summary_order.add_child(row)


# ---------- Страница «Лицензии» ----------

func _ensure_licenses() -> void:
	if _licenses_text != null:
		return
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_licenses.add_child(scroll)
	_licenses_text = RichTextLabel.new()
	_licenses_text.bbcode_enabled = true
	_licenses_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_licenses_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_licenses_text.selection_enabled = true
	var file := FileAccess.open(LICENSES_PATH, FileAccess.READ)
	_licenses_text.text = file.get_as_text() if file != null else "Файл лицензий не найден: " + LICENSES_PATH
	scroll.add_child(_licenses_text)
