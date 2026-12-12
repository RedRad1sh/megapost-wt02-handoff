extends SceneTree
## Тест системы меню: автозагрузка настроек, шины, главное меню, переназначение клавиш,
## сохранение, пауза в игре, применение настроек к сцене.
## Godot --headless --path . --script res://tools/test_menu.gd

var _fails: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _run() -> void:
	# 1. Автозагрузка, шины, InputMap
	var settings := root.get_node_or_null("GameSettings")
	_check(settings != null, "нет autoload GameSettings")
	if settings == null:
		_finish()
		return
	for bus in ["Music", "SFX", "Voice", "Ambience"]:
		_check(AudioServer.get_bus_index(bus) >= 0, "нет звуковой шины %s" % bus)
	_check(InputMap.has_action("pause_menu"), "нет действия pause_menu")
	_check(settings.call("binding_label", "interact") == "E", "клавиша interact не E: %s" % settings.call("binding_label", "interact"))
	_check(settings.call("binding_label", "pause_menu") == "Esc", "pause_menu не Esc")

	# 2. Главное меню
	var menu: Node = (load("res://addons/megapost_menu/MainMenu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(3)
	var texts := _collect_text(menu)
	print("текстов меню: %d" % texts.size())
	_check(texts.any(func(t: String) -> bool: return t == "MegaPost (ПОЧТА)"), "нет заголовка игры")
	for expected in ["НАЧАТЬ СМЕНУ", "ПРОЛОГ · ЗА СТЕНКОЙ", "НАСТРОЙКИ", "ЛИЦЕНЗИИ", "ВЫХОД"]:
		_check(texts.has(expected), "нет кнопки %s" % expected)
	var overlay: Control = menu.get("_overlay")
	_check(overlay != null and not overlay.visible, "overlay открыт при старте")
	var settings_panel: Control = menu.get("_settings")
	_check(settings_panel.get("_rows") != null, "панель настроек не собрана")

	menu.call("_open_settings", "video")
	await _frames(2)
	_check(overlay.visible and settings_panel.visible, "overlay настроек не открылся")
	_check(settings_panel.get("page") == "video", "страница video не открыта")
	_check((settings_panel.get("_rows") as Array).size() >= 5, "на странице «Видео» меньше 5 строк")
	_check(menu.get("_tabs").get_child(0).button_pressed == true, "вкладка «Видео» не подсвечена")
	menu.call("_show_settings_page", "input")
	await _frames(2)
	_check(settings_panel.get("page") == "input", "страница input не открыта")
	var key_rows := _find_grid_rows(settings_panel)
	_check(key_rows == (settings.get("ACTION_LABELS") as Dictionary).size(), "строк клавиш %d, действий %d" % [key_rows, (settings.get("ACTION_LABELS") as Dictionary).size()])

	# Переназначение: interact → T
	var row := _find_key_row(settings_panel, "interact")
	_check(row != null and row.get("listening") == false, "нет строки interact")
	if row != null:
		row.call("_start_listening")
		_check(settings_panel.call("is_listening"), "строка не слушает клавишу")
		_check(row.get("_key_button").text == "НАЖМИТЕ КЛАВИШУ…", "кнопка не показывает «нажмите клавишу»")
		var key := InputEventKey.new()
		key.physical_keycode = KEY_T
		key.pressed = true
		_check(settings_panel.call("capture_key", key), "клавиша не перехвачена")
		_check(settings.call("current_key", "interact") == KEY_T, "interact не переназначен на T")
		_check(settings.call("binding_label", "interact") == "T", "подпись клавиши не обновилась")
		_check(row.get("_key_button").text == "T", "кейкап строки не обновился")
		_check(not settings_panel.call("is_listening"), "строка всё ещё слушает")
	# Конфликт: jump → T, interact должен получить прежнюю клавишу jump (Пробел)
	settings.call("rebind", "jump", KEY_T)
	_check(settings.call("current_key", "interact") == KEY_SPACE, "обмен при конфликте: interact=%d" % settings.call("current_key", "interact"))
	_check(settings.call("current_key", "jump") == KEY_T, "jump не T")
	_check(InputMap.action_get_events("interact").size() == 1, "в InputMap дубли событий")
	_check(settings.call("binding_label", "interact") == "Пробел", "подпись interact не «Пробел»")
	settings.call("reset_bindings")
	_check(settings.call("current_key", "interact") == KEY_E and settings.call("current_key", "jump") == KEY_SPACE, "сброс привязок не вернул E / Пробел")
	_check((settings.get_value("input/bindings") as Dictionary).is_empty(), "привязки не очищены")

	# Сохранение и применение
	settings.call("set_value", "audio/Music", 0.5)
	settings.call("set_value", "audio/SFX", 0.0)
	settings.call("flush")
	var cfg := ConfigFile.new()
	_check(cfg.load("user://megapost_settings.cfg") == OK, "файл настроек не читается")
	_check(is_equal_approx(float(cfg.get_value("audio", "Music", -1.0)), 0.5), "музыка не сохранена в cfg")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), linear_to_db(0.5)), "громкость шины Music не применена")
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "шина SFX не заглушена при 0")

	# Лицензии
	menu.call("_open_licenses")
	await _frames(2)
	_check(menu.get("_licenses").visible and not settings_panel.visible, "страница лицензий не открылась")
	var license_text: String = menu.get("_licenses_text").text
	_check(license_text.contains("CC BY 4.0") and license_text.contains("DejaVu"), "текст лицензий неполный")
	menu.call("_close_overlay")
	await _frames(1)
	_check(not overlay.visible, "overlay не закрылся")
	menu.queue_free()
	await _frames(1)
	settings.call("reset_all")
	print("главное меню: проверено")

	# 3. Пауза в игре
	var t0 := Time.get_ticks_msec()
	var game: Node = (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	current_scene = game
	print("MainGame добавлен: %d мс" % (Time.get_ticks_msec() - t0))
	await _frames(20)
	print("MainGame: 20 кадров за %d мс" % (Time.get_ticks_msec() - t0))
	var gm := root.get_node("GameManager")
	if gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	var pause: Node = game.get_node_or_null("PauseMenu")
	_check(pause != null, "PauseMenu не добавлен в MainGame")
	if pause == null:
		_finish()
		return
	_check(not pause.visible and not paused, "пауза открыта при старте")
	_check(gm.get("_session_started") == true, "begin_session не вызван (вступление не запустится)")
	_press("pause_menu")
	await _frames(2)
	print("после Esc: visible=%s paused=%s" % [pause.visible, paused])
	_check(pause.visible and paused, "Esc не открыл паузу")
	_check(pause.get("page") == "summary", "стартовая страница не «Сводка»")
	_check(_collect_text(pause).any(func(t: String) -> bool: return t.contains("ДОСТАВЛЕНО ЗА ВСЁ ВРЕМЯ")), "на сводке нет статистики")
	for page_name in ["video", "graphics", "audio", "input", "interface"]:
		pause.call("_show_page", page_name)
		await _frames(1)
		_check(pause.get("_settings").visible and pause.get("_settings").get("page") == page_name, "страница %s не открылась" % page_name)
	pause.call("_show_page", "licenses")
	await _frames(1)
	_check(pause.get("_licenses").visible and (pause.get("_licenses_text").text as String).length() > 500, "лицензии в паузе не открылись")
	_press("pause_menu")
	await _frames(2)
	_check(pause.get("page") == "summary" and paused, "Esc не вернул к сводке")
	_press("pause_menu")
	await _frames(2)
	_check(not pause.visible and not paused, "Esc не закрыл паузу")

	# Применение к живой сцене
	var player: Node = game.get_node("PlayerCourier")
	settings.call("set_value", "input/invert_y", true)
	_check(player.get("invert_y") == true, "инверсия мыши не применена к игроку")
	settings.call("set_value", "input/sensitivity", 1.0)
	var base: float = player.get_meta("base_sensitivity") if player.has_meta("base_sensitivity") else -1.0
	settings.call("set_value", "input/sensitivity", 2.0)
	_check(is_equal_approx(player.get("mouse_sensitivity"), base * 2.0), "чувствительность мыши не применена")
	settings.call("set_value", "graphics/fov", 90.0)
	_check(is_equal_approx((player.get("camera") as Camera3D).fov, 90.0), "поле зрения не применено")
	var glass: Node = game.get_node("CourierHUD")
	settings.call("set_value", "interface/ui_scale", 1.2)
	_check(is_equal_approx(glass.get("ui_scale"), 1.2), "масштаб HUD не применён")
	settings.call("set_value", "graphics/glass_blur", false)
	_check(glass.get("use_glass_blur") == false, "размытие стекла не выключено")
	settings.call("set_value", "graphics/glass_blur", true)
	_check(glass.get("use_glass_blur") == true, "размытие стекла не включено обратно")
	settings.call("set_value", "graphics/profile", "high")
	_check(Engine.max_fps == 0 and is_equal_approx(root.scaling_3d_scale, 1.0), "профиль «высокий» не применён")
	settings.call("set_value", "graphics/profile", "low")
	_check(Engine.max_fps == 60 and is_equal_approx(root.scaling_3d_scale, 0.75), "профиль «низкий» не применён")
	settings.call("set_value", "video/fps_limit", 30)
	_check(Engine.max_fps == 30, "лимит FPS не применён")
	var streamer: Node = game.get_node("WorldStreamer")
	var env: Environment = (streamer.get("world_environment") as WorldEnvironment).environment
	var exposure: float = env.tonemap_exposure
	settings.call("set_value", "video/brightness", 1.2)
	_check(is_equal_approx(env.tonemap_exposure, exposure * 1.2), "яркость не применена (%s → %s)" % [exposure, env.tonemap_exposure])
	settings.call("reset_all")
	_finish()


func _collect_text(node: Node) -> Array[String]:
	var out: Array[String] = []
	if node is Label:
		out.append((node as Label).text)
	if node is Button:
		out.append((node as Button).text)
	for child in node.get_children():
		out.append_array(_collect_text(child))
	return out


func _find_grid_rows(panel: Node) -> int:
	for row in panel.get("_rows"):
		if row is GridContainer:
			return (row as GridContainer).get_child_count()
	return 0


func _find_key_row(panel: Node, action: String) -> Node:
	for row in panel.get("_rows"):
		if row is GridContainer:
			for child in (row as GridContainer).get_children():
				if child.get("action") == action:
					return child
	return null


func _finish() -> void:
	if _fails.is_empty():
		print("MENU PASS")
		quit(0)
	else:
		print("MENU FAIL (%d) " % _fails.size(), "; ".join(_fails.slice(0, 20)))
		quit(1)
