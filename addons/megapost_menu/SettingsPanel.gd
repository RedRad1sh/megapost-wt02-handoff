extends PanelContainer
## Страница настроек (одна за раз). Ею пользуются и меню паузы, и главное меню.
## show_page("video" | "graphics" | "audio" | "input" | "interface"); «Назад» → back_requested.
## Все значения применяются сразу и сохраняются через GameSettings.

signal back_requested

const Style = preload("res://addons/megapost_menu/MenuStyle.gd")
const KeyBindRow = preload("res://addons/megapost_menu/KeyBindRow.gd")

const PAGE_TITLES := {
	"video": ["ВИДЕО", "Окно · разрешение · синхронизация кадров"],
	"graphics": ["ГРАФИКА", "Качество 3D · освещение · эффекты"],
	"audio": ["ЗВУК", "Громкость звуковых шин"],
	"input": ["УПРАВЛЕНИЕ", "Мышь · клавиши"],
	"interface": ["ИНТЕРФЕЙС", "Масштаб и панели HUD"],
}
const AUDIO_DESCRIPTIONS := {
	"Master": "Все шины сразу",
	"Music": "Фоновые треки из assets/audio/music/ (если добавлены)",
	"SFX": "Шаги, сканеры, бумага, штампы",
	"Voice": "Радиоголоса и реплики персонажей",
	"Ambience": "Гул мегаструктуры",
}

var page := ""
var _title: Label
var _subtitle: Label
var _body: VBoxContainer
var _scroll: ScrollContainer
var _rows: Array[Node] = []
var _listening_row: Node = null
var _popups_open := 0
var _resolution_button: OptionButton = null
var _resolution_items: Array[String] = []
var _graphics_pickers: Dictionary = {}
var _graphics_checks: Dictionary = {}
var _graphics_summary: Label


var hidden_actions: Array[String] = []

func _ready() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)

	_title = Style.heading("", 22)
	column.add_child(_title)
	_subtitle = Style.mono("")
	column.add_child(_subtitle)
	column.add_child(Style.hairline())

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(640.0, 380.0)
	_scroll.follow_focus = true
	column.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 4)
	_scroll.add_child(_body)

	column.add_child(Style.hairline())
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	column.add_child(footer)
	var reset := Style.button("По умолчанию", 14, 170.0)
	reset.pressed.connect(_reset_page)
	footer.add_child(reset)
	footer.add_child(Style.spacer())
	var back := Style.button("Назад", 14, 120.0)
	back.pressed.connect(func() -> void: back_requested.emit())
	footer.add_child(back)
	GameSettings.changed.connect(_on_graphics_changed)


func show_page(name: String) -> void:
	page = name
	_title.text = PAGE_TITLES[name][0]
	_subtitle.text = PAGE_TITLES[name][1]
	_clear_rows()
	_scroll.scroll_vertical = 0
	match name:
		"video":
			_build_video()
		"graphics":
			_build_graphics()
		"audio":
			_build_audio()
		"input":
			_build_input()
		"interface":
			_build_interface()


func is_listening() -> bool:
	return _listening_row != null


## Перехват клавиши для переназначения. true — событие съедено.
func capture_key(event: InputEvent) -> bool:
	if _listening_row == null:
		return false
	return bool(_listening_row.call("capture", event))


func has_open_popup() -> bool:
	return _popups_open > 0


func _reset_page() -> void:
	GameSettings.reset_page(page)
	show_page(page)


func _clear_rows() -> void:
	_listening_row = null
	_popups_open = 0
	_resolution_button = null
	_graphics_pickers.clear()
	_graphics_checks.clear()
	_graphics_summary = null
	for row in _rows:
		_body.remove_child(row)
		row.queue_free()
	_rows.clear()


# ---------- Сборка страниц ----------

func _build_video() -> void:
	var mode := int(GameSettings.get_value("video/window_mode"))
	_row("Режим окна", "Оконный · без рамки на весь экран · полноэкранный",
		_option(GameSettings.WINDOW_MODES, mode, func(index: int) -> void:
			GameSettings.set_value("video/window_mode", index)
			_update_resolution_state()))

	var options := GameSettings.resolution_options()
	var current := String(GameSettings.get_value("video/resolution"))
	var selected := maxi(options.find(current), 0)
	_resolution_items = options
	var labels: Array[String] = []
	for res in options:
		labels.append(res.replace("x", " × "))
	_resolution_button = _option(labels, selected, func(index: int) -> void:
		GameSettings.set_value("video/resolution", _resolution_items[index]))
	_update_resolution_state()
	_row("Разрешение", "Размер окна в пикселях; в полноэкранном режиме — размер экрана", _resolution_button)

	var vsync := int(GameSettings.get_value("video/vsync"))
	_row("Вертикальная синхронизация", "Убирает разрывы кадра, добавляет задержку ввода",
		_option(GameSettings.VSYNC_MODES, vsync, func(index: int) -> void:
			GameSettings.set_value("video/vsync", index)))

	var fps := int(GameSettings.get_value("video/fps_limit"))
	_row("Ограничение кадров", "По профилю: 60 FPS, на высоком — без ограничения",
		_option(GameSettings.FPS_LABELS, maxi(GameSettings.FPS_LIMITS.find(fps), 0), func(index: int) -> void:
			GameSettings.set_value("video/fps_limit", GameSettings.FPS_LIMITS[index])))

	_row("Яркость", "Экспозиция окружения мегаструктуры",
		_slider(0.6, 1.4, 0.05, float(GameSettings.get_value("video/brightness")),
			func(v: float) -> void: GameSettings.set_value("video/brightness", v),
			func(v: float) -> String: return "%d %%" % roundi(v * 100.0)))


func _update_resolution_state() -> void:
	if _resolution_button == null:
		return
	var fullscreen := int(GameSettings.get_value("video/window_mode")) == 2
	_resolution_button.disabled = fullscreen
	_resolution_button.modulate.a = 0.55 if fullscreen else 1.0


func _build_graphics() -> void:
	_graphics_option("graphics/profile", "Профиль рендера", "Ручные параметры не сбрасываются",
		GraphicsProfile.PROFILE_LABELS, GraphicsProfile.PROFILES)
	_graphics_summary = Style.mono("", 12, Style.TEXT)
	_add_block(_graphics_summary)
	_note("КАЧЕСТВО РЕНДЕРА")
	_graphics_option("graphics/render_scale", "Масштаб 3D-рендера", "Меняет чёткость сцены, но не интерфейса",
		["По профилю", "50 %", "67 %", "75 %", "85 %", "100 %"])
	_graphics_option("graphics/msaa", "Сглаживание MSAA", "Сглаживает контуры; 4× сильнее нагружает GPU",
		["По профилю", "Выкл.", "2×", "4×"])
	_graphics_option("graphics/shadows", "Солнечные тени", "Дальность и точность теней в городе",
		["По профилю", "Выкл.", "Низкие · 80 м", "Средние · 112 м", "Высокие · 144 м"])
	_graphics_option("graphics/draw_distance", "Дальность города", "Дальние здания; не меняет коллизии рядом",
		["По профилю", "Ближняя · 1,5 км", "Средняя · 2,3 км", "Дальняя · 3,4 км"])
	_note("ПОСТОБРАБОТКА")
	_graphics_option("graphics/glow", "Свечение (Bloom)", "Мягкий ореол ярких источников в городе",
		["По профилю", "Выкл.", "Вкл."])
	_graphics_check("graphics/color_grade", "Цветокоррекция города", "Городская палитра поверх освещения")
	_note("КАМЕРА И ИНТЕРФЕЙС")
	_row("Поле зрения", "Угол камеры курьера, градусов",
		_slider(60.0, 100.0, 1.0, float(GameSettings.get_value("graphics/fov")),
			func(v: float) -> void: GameSettings.set_value("graphics/fov", v),
			func(v: float) -> String: return "%d°" % roundi(v)))
	_graphics_check("graphics/glass_blur", "Размытие стекла HUD", "Размытие сцены под панелями интерфейса")
	_on_graphics_changed("graphics/profile", GameSettings.get_value("graphics/profile"))


func _graphics_option(key: String, title: String, desc: String, labels: Array, values: Array = []) -> void:
	if values.is_empty(): values = GraphicsProfile.CUSTOM_VALUES[key]
	var pick := _option(labels, maxi(values.find(GameSettings.get_value(key)), 0), func(index: int) -> void:
		GameSettings.set_value(key, values[index]))
	pick.set_meta(&"setting_key", key)
	_graphics_pickers[key] = [pick, values]
	_row(title, desc, pick)


func _graphics_check(key: String, title: String, desc: String) -> void:
	var box := _check(bool(GameSettings.get_value(key)), func(on: bool) -> void:
		GameSettings.set_value(key, on))
	box.set_meta(&"setting_key", key)
	_graphics_checks[key] = box
	_row(title, desc, box)


func _on_graphics_changed(key: String, value: Variant) -> void:
	if not is_instance_valid(_graphics_summary) or not key.begins_with("graphics/"): return
	if _graphics_pickers.has(key):
		var entry: Array = _graphics_pickers[key]
		entry[0].select(maxi(entry[1].find(value), 0))
	if _graphics_checks.has(key):
		(_graphics_checks[key] as CheckBox).set_pressed_no_signal(bool(value))
	var options := GameSettings.effective_graphics()
	var aa := ["ВЫКЛ.", "2×", "4×"][int(options.msaa)] as String
	var shadow := "%d М" % int(GraphicsProfile.SHADOW_DISTANCE[options.shadows]) if options.shadows > 0 else "ВЫКЛ."
	_graphics_summary.text = "%d %%  ·  MSAA %s  ·  ТЕНИ %s" % [roundi(options.scale * 100.0), aa, shadow]


func _build_audio() -> void:
	for bus in GameSettings.BUSES:
		_row(String(GameSettings.BUS_LABELS[bus]), String(GameSettings.AUDIO_DESCRIPTIONS[bus]),
			_slider(0.0, 1.0, 0.01, float(GameSettings.get_value("audio/" + bus)),
				func(v: float) -> void: GameSettings.set_value("audio/" + bus, v),
				func(v: float) -> String: return "выкл" if v <= 0.001 else "%d %%" % roundi(v * 100.0)))


func _build_input() -> void:
	_row("Чувствительность мыши", "Множитель от базовой настройки",
		_slider(0.3, 2.5, 0.05, float(GameSettings.get_value("input/sensitivity")),
			func(v: float) -> void: GameSettings.set_value("input/sensitivity", v),
			func(v: float) -> String: return "%d %%" % roundi(v * 100.0)))
	_row("Инверсия по вертикали", "Мышь вниз — взгляд вверх",
		_check(bool(GameSettings.get_value("input/invert_y")), func(on: bool) -> void:
			GameSettings.set_value("input/invert_y", on)))
	_note("КЛАВИШИ · нажмите на клавишу, затем новую; Esc — отмена, занятая клавиша меняется местами")

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 2)
	for action in GameSettings.ACTION_LABELS:
		if action in hidden_actions:
			continue
		var row := KeyBindRow.new(action)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.listening_started.connect(_on_listening_started)
		grid.add_child(row)
	_add_block(grid)
	_note("ЛКМ — бросок груза / удар · колесо — скорость в режиме наблюдателя")


func _build_interface() -> void:
	_row("Масштаб интерфейса", "Размер панелей HUD и меню, 75–125 %",
		_slider(0.75, 1.25, 0.05, float(GameSettings.get_value("interface/ui_scale")),
			func(v: float) -> void: GameSettings.set_value("interface/ui_scale", v),
			func(v: float) -> String: return "%d %%" % roundi(v * 100.0)))
	_row("Панель скорости и высоты", "Телеметрия слева внизу экрана",
		_check(bool(GameSettings.get_value("interface/show_motion")), func(on: bool) -> void:
			GameSettings.set_value("interface/show_motion", on)))


# ---------- Примитивы строк ----------

func _row(title: String, desc: String, control: Control) -> void:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Style.soft_box())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 1)
	text.add_child(Style.label(title, 15))
	if not desc.is_empty():
		text.add_child(Style.mono(desc, 11))
	row.add_child(text)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(control)
	_add_block(box)
	control.focus_entered.connect(_queue_reveal_row.bind(box))


func _queue_reveal_row(row: Control) -> void:
	_reveal_row.call_deferred(row)


## Follow the label and description as well as the focused widget.
func _reveal_row(row: Control) -> void:
	if not is_instance_valid(row) or not row.is_visible_in_tree() or not _scroll.is_ancestor_of(row):
		return
	var row_to_scroll := _scroll.get_global_transform().affine_inverse() * row.get_global_transform()
	var top := row_to_scroll.origin.y
	var bottom := (row_to_scroll * Vector2(0.0, row.size.y)).y
	if top < 0.0:
		_scroll.scroll_vertical += floori(top)
	elif bottom > _scroll.size.y:
		_scroll.scroll_vertical += ceili(bottom - _scroll.size.y)


func _note(text: String) -> void:
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_left", 4)
	pad.add_child(Style.mono(text, 11, Color(Style.MUTED, 0.85)))
	_add_block(pad)


func _add_block(node: Node) -> void:
	if node is Control:
		(node as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(node)
	_rows.append(node)


func _option(items: Array, selected: int, on_pick: Callable) -> OptionButton:
	var button := OptionButton.new()
	button.fit_to_longest_item = false
	button.custom_minimum_size.x = 260.0
	for index in items.size():
		button.add_item(String(items[index]).to_upper(), index)
	button.select(selected)
	button.item_selected.connect(on_pick)
	var popup := button.get_popup()
	popup.prefer_native_menu = false
	popup.about_to_popup.connect(func() -> void: _popups_open += 1)
	popup.popup_hide.connect(func() -> void: _popups_open = maxi(0, _popups_open - 1))
	return button


func _check(value: bool, on_toggle: Callable) -> CheckBox:
	var box := CheckBox.new()
	box.button_pressed = value
	box.toggled.connect(on_toggle)
	return box


func _slider(minimum: float, maximum: float, step: float, value: float, on_change: Callable, format: Callable) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size.x = 250.0
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(170.0, 18.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value_label := Style.mono(format.call(value), 13, Style.TEXT)
	value_label.custom_minimum_size.x = 58.0
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(v: float) -> void:
		value_label.text = format.call(v)
		on_change.call(v))
	box.add_child(slider)
	box.add_child(value_label)
	return box


func _on_listening_started(row: Node) -> void:
	if _listening_row != null and _listening_row != row:
		_listening_row.call("cancel")
	_listening_row = row
	row.connect("listening_ended", _on_listening_ended)


func _on_listening_ended(row: Node) -> void:
	if _listening_row == row:
		_listening_row = null
