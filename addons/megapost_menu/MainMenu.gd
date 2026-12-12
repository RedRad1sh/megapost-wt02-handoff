extends Node
## Главное меню: титул, запуск смены, настройки, лицензии, выход. Стиль — стеклянный HUD.
## Главная сцена проекта; настройки и лицензии открываются поверх в рамке (overlay).

const Style = preload("res://addons/megapost_menu/MenuStyle.gd")
const Plate = preload("res://addons/megapost_menu/MenuPlate.gd")
const SettingsPanel = preload("res://addons/megapost_menu/SettingsPanel.gd")
const BACKDROP = preload("res://addons/megapost_menu/MenuBackdrop.gdshader")
const LICENSES_PATH := "res://addons/megapost_menu/LICENSES.txt"
const SETTINGS_PAGES: Array[String] = ["video", "graphics", "audio", "input", "interface"]
const KEY_HINTS: Array[String] = [
	"move_forward", "sprint", "jump", "interact", "inspect_or_open", "throw_drop_item", "grapple", "pause_menu",
]

var _screen: Control
var _backdrop: ColorRect
var _layout: Control
var _column: VBoxContainer
var _side: VBoxContainer
var _side_stats: VBoxContainer
var _footer: Label
var _hint: Label
var _start_button: Button
var _overlay: PanelContainer
var _tabs: HBoxContainer
var _settings: PanelContainer
var _licenses: VBoxContainer
var _licenses_text: RichTextLabel
var _overlay_kind := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	GameSettings.changed.connect(_on_setting_changed)
	GameSettings.bindings_changed.connect(_refresh_side)
	_start_button.grab_focus.call_deferred()


func _input(event: InputEvent) -> void:
	if _settings.is_listening() and event is InputEventKey and event.pressed:
		_settings.capture_key(event)
		get_viewport().set_input_as_handled()
		return
	if _overlay.visible and event.is_action_pressed("ui_cancel"):
		_close_overlay()
		get_viewport().set_input_as_handled()


# ---------- Сборка ----------

func _build() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)

	_screen = Control.new()
	_screen.name = "Screen"
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen.theme = Style.build_theme()
	layer.add_child(_screen)

	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = BACKDROP
	_backdrop.material = material
	_screen.add_child(_backdrop)

	_layout = Control.new()
	_layout.name = "Layout"
	_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(_layout)

	# Левая колонка: титул и навигация.
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 6)
	_layout.add_child(_column)
	_column.add_child(Style.mono("СЛУЖБА ДОСТАВКИ   ·   ЯЧЕЙКА 884   ·   СМЕНА ОТКРЫТА", 12))
	var title := Style.label(ProjectSettings.get_setting("application/config/name"), 66, Style.TEXT, Style.BOLD)
	_column.add_child(title)
	_column.add_child(Style.mono("СИМУЛЯТОР КУРЬЕРА В БЕСКОНЕЧНОЙ ПОЧТОВОЙ МЕГАСТРУКТУРЕ", 13, Style.TEXT))
	_column.add_child(Style.spacer(false))
	var rule := Style.hairline()
	rule.custom_minimum_size.x = 340.0
	_column.add_child(rule)
	_column.add_child(Style.spacer(false))

	_start_button = _nav_button("Начать смену", _start_game)
	_nav_button("Пролог · За стенкой", _start_prologue)
	_nav_button("Полоса препятствий", _start_course)
	_nav_button("Настройки", func() -> void: _open_settings("video"))
	_nav_button("Лицензии", _open_licenses)
	_nav_button("Выход", func() -> void: get_tree().quit())

	# Правая колонка: личное дело и подсказки клавиш.
	_side = VBoxContainer.new()
	_side.add_theme_constant_override("separation", 10)
	_layout.add_child(_side)
	var stats_box := _side_box("ЛИЧНОЕ ДЕЛО")
	_side_stats = VBoxContainer.new()
	_side_stats.add_theme_constant_override("separation", 3)
	stats_box.add_child(_side_stats)
	var keys_plate := _side_box("УПРАВЛЕНИЕ · МЕНЯЕТСЯ В НАСТРОЙКАХ")
	var keys_grid := GridContainer.new()
	keys_grid.columns = 2
	keys_grid.add_theme_constant_override("h_separation", 16)
	keys_grid.add_theme_constant_override("v_separation", 4)
	keys_plate.add_child(keys_grid)
	for action in KEY_HINTS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(Style.keycap(GameSettings.binding_label(action)))
		row.add_child(Style.label(GameSettings.ACTION_LABELS.get(action, action), 14, Style.MUTED))
		keys_grid.add_child(row)

	_footer = Style.mono("GODOT %s   ·   ШРИФТЫ DEJAVU (СВОБОДНАЯ ЛИЦЕНЗИЯ)   ·   КОД MIT   ·   АССЕТЫ CC0 / CC BY / OFL — СМ. «ЛИЦЕНЗИИ»" % Engine.get_version_info().string)
	_layout.add_child(_footer)
	_hint = Style.mono("[↑↓] выбор   ·   [Enter] подтвердить   ·   [Esc] назад")
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_layout.add_child(_hint)
	_refresh_side()

	# Поверх: настройки и лицензии.
	_overlay = Plate.new()
	_overlay.visible = false
	_layout.add_child(_overlay)
	var overlay_box := VBoxContainer.new()
	overlay_box.add_theme_constant_override("separation", 10)
	_overlay.add_child(overlay_box)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 4)
	overlay_box.add_child(_tabs)
	for settings_page in SETTINGS_PAGES:
		var tab := Style.button(SettingsPanel.PAGE_TITLES[settings_page][0], 14, 0.0)
		tab.toggle_mode = true
		tab.pressed.connect(func() -> void:
			_click()
			_show_settings_page(settings_page))
		_tabs.add_child(tab)
	_settings = SettingsPanel.new()
	_settings.back_requested.connect(_close_overlay)
	overlay_box.add_child(_settings)

	_licenses = VBoxContainer.new()
	_licenses.add_theme_constant_override("separation", 8)
	overlay_box.add_child(_licenses)
	_ensure_licenses()

	_relayout.call_deferred()
	_screen.resized.connect(_relayout)
	# Минимальный размер overlay меняется при смене страницы — рамку надо переукладывать.
	_overlay.minimum_size_changed.connect(func() -> void: _relayout.call_deferred())


func _nav_button(text: String, handler: Callable) -> Button:
	var button := Style.button(text, 17, 320.0)
	button.custom_minimum_size.y = 44.0
	button.pressed.connect(handler)
	button.pressed.connect(_click)
	_column.add_child(button)
	return button


func _side_box(header: String) -> VBoxContainer:
	var plate := Plate.new()
	plate.framed = false
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.custom_minimum_size.x = 360.0
	_side.add_child(plate)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	plate.add_child(box)
	box.add_child(Style.mono(header, 11))
	return box


func _refresh_side() -> void:
	if _side_stats == null:
		return
	for child in _side_stats.get_children():
		_side_stats.remove_child(child)
		child.queue_free()
	_stat_line("ДОСТАВЛЕНО ПОСЫЛОК", "%d" % JournalManager.deliveries_total)
	_stat_line("ПИСЕМ ПРОЧИТАНО", "%d" % JournalManager.read_letters.size())
	_stat_line("ЯЧЕЕК ПОСЕЩЕНО", "%d" % JournalManager.visited_cells.size())
	_stat_line("ПРОФИЛЬ РЕНДЕРА", GraphicsProfile.label(String(GameSettings.get_value("graphics/profile"))))


func _stat_line(title: String, value: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var t := Style.mono(title, 11)
	t.custom_minimum_size.x = 160.0
	row.add_child(t)
	row.add_child(Style.label(value, 14, Style.TEXT, Style.MONO))
	_side_stats.add_child(row)


# ---------- Раскладка ----------

func _relayout() -> void:
	var screen := _screen.size
	if screen.x <= 0.0 or screen.y <= 0.0:
		return
	var factor := Style.scale_factor(screen, float(GameSettings.get_value("interface/ui_scale")))
	_layout.scale = Vector2.ONE * factor
	var logical := screen / factor
	_layout.size = logical
	(_backdrop.material as ShaderMaterial).set_shader_parameter("rect_size", Vector2(logical))
	_column.position = Vector2(120.0, maxf(120.0, logical.y * 0.17))
	# Правая колонка прижата к правому отступу; если не помещается рядом с левой — скрывается.
	var side_width := _side.size.x
	if side_width <= 0.0:
		side_width = _side.get_combined_minimum_size().x
	var side_x := logical.x - 120.0 - side_width
	_side.visible = side_x >= _column.position.x + _column.size.x + 24.0 and not _overlay.visible
	_side.position = Vector2(side_x, _column.position.y)
	_footer.position = Vector2(120.0, logical.y - 36.0)
	_hint.position = Vector2(logical.x - 120.0 - 420.0, logical.y - 36.0)
	_hint.size = Vector2(420.0, 18.0)
	var overlay_size := Vector2(minf(logical.x - 64.0, 1080.0), minf(logical.y - 64.0, 650.0))
	_overlay.size = overlay_size
	_overlay.position = ((logical - _overlay.size) * 0.5).floor()


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key == "interface/ui_scale":
		_relayout.call_deferred()
	elif key == "graphics/profile":
		_refresh_side()


func _click() -> void:
	if AudioDirector.get("sfx_player") != null:
		AudioDirector.play_tone_burst(1180.0, 0.035)


# ---------- Overlay ----------

func _start_game() -> void:
	get_tree().change_scene_to_file(GameSettings.MAIN_SCENE)


func _start_prologue() -> void:
	get_tree().change_scene_to_file("res://world/prologue_v3/PrologueV3.tscn")


func _start_course() -> void:
	get_tree().change_scene_to_file("res://world/parkour/course/ServiceCourse.tscn")


func _set_overlay(shown: bool) -> void:
	_overlay.visible = shown
	_column.visible = not shown
	_side.visible = false
	_footer.visible = not shown
	_hint.visible = not shown
	if not shown:
		_relayout()


func _open_settings(page: String) -> void:
	_overlay_kind = "settings"
	_tabs.visible = true
	_settings.visible = true
	_licenses.visible = false
	_set_overlay(true)
	_show_settings_page(page)


func _show_settings_page(page: String) -> void:
	_settings.show_page(page)
	for tab in _tabs.get_children():
		if tab is Button:
			(tab as Button).set_pressed_no_signal((tab as Button).text == SettingsPanel.PAGE_TITLES[page][0])
	var first: Button = _tabs.get_child(maxi(SETTINGS_PAGES.find(page), 0))
	first.grab_focus.call_deferred()


func _open_licenses() -> void:
	_overlay_kind = "licenses"
	_tabs.visible = false
	_settings.visible = false
	_licenses.visible = true
	_set_overlay(true)
	var back: Button = _licenses.get_node("Footer/Back")
	back.grab_focus.call_deferred()


func _close_overlay() -> void:
	if not _overlay.visible:
		return
	_overlay_kind = ""
	_set_overlay(false)
	_start_button.grab_focus.call_deferred()


func _ensure_licenses() -> void:
	_licenses.add_child(Style.heading("ЛИЦЕНЗИИ И АВТОРЫ", 22))
	_licenses.add_child(Style.mono("Что входит в сборку и на каких условиях — краткая выписка; полный список в CREDITS.md"))
	_licenses.add_child(Style.hairline())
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
	_licenses.add_child(Style.hairline())
	var footer := HBoxContainer.new()
	footer.name = "Footer"
	_licenses.add_child(footer)
	footer.add_child(Style.spacer())
	var back := Style.button("Назад", 14, 120.0)
	back.name = "Back"
	back.pressed.connect(_close_overlay)
	footer.add_child(back)
