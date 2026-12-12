extends SceneTree
## Проверка, что перенос HUD не убил прежние элементы: дневник, диалоги, загрузка,
## баннер статуса, баг-репорт камеры. И что дубли панелей скрыты.
## Godot --headless --path . --script res://tools/test_hud_integration.gd

var _fails: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await physics_frame


func _run() -> void:
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	await _frames(25)
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	await _frames(10)

	var legacy := game.get_node_or_null("LegacyHUD")
	var glass := game.get_node_or_null("CourierHUD")
	_check(legacy != null, "LegacyHUD пропал из сцены")
	_check(glass != null, "CourierHUD пропал из сцены")
	if legacy == null:
		_finish()
		return

	# 1. Слой прежнего HUD должен быть видимым — иначе не видно дневник и диалоги.
	_check(legacy.visible, "LegacyHUD скрыт целиком (это убивает дневник и диалоги)")

	var root_control := legacy.get_node_or_null("RootControl")
	_check(root_control != null, "нет RootControl")
	if root_control == null:
		_finish()
		return
	_check(root_control.visible, "RootControl скрыт")

	# 2. Дубли панелей скрыты, но не удалены.
	var duplicates := {
		"TopBar": false,
		"OrderPanel": false,
		"ControlsHint": false,
		"ChipPanel": false,
	}
	for name in duplicates.keys():
		var n := root_control.get_node_or_null(name)
		_check(n != null, "узел %s потерян" % name)
		if n != null:
			_check(not (n as CanvasItem).visible, "%s не скрыт (дубль стеклянного HUD)" % name)

	# 3. Дневник жив и открывается.
	var notebook := root_control.get_node_or_null("NotebookModal")
	_check(notebook != null, "NotebookModal потерян")
	if notebook != null:
		_check(legacy.has_method("open_personal_notebook"), "метод дневника пропал")
		legacy.call("open_personal_notebook")
		await _frames(10)
		_check((notebook as Control).visible, "дневник не открылся")
		legacy.call("close_personal_notebook")
		await _frames(10)
		_check(not (notebook as Control).visible, "дневник не закрылся")

	# 4. Диалоги: открыть через GameManager и проверить, что модалка видна.
	var dlg := root_control.get_node_or_null("DialogueModal")
	_check(dlg != null, "DialogueModal потерян")
	if dlg != null and gm != null:
		var lines: Array[String] = ["строка"]
		var choices: Array[String] = ["[1] ок"]
		gm.call("open_dialogue", "ТЕСТ", lines, choices, Callable())
		await _frames(8)
		_check((dlg as Control).visible, "диалог не показался")
		gm.call("close_dialogue")
		await _frames(8)
		_check(not (dlg as Control).visible, "диалог не закрылся")

	# 5. Загрузка: панель существует и скрывается после готовности мира.
	var loading := root_control.get_node_or_null("LoadingPanel")
	_check(loading != null, "LoadingPanel потерян")
	var cover := root_control.get_node_or_null("StartupCover")
	_check(cover != null, "StartupCover потерян")

	# 6. Баннер статуса живой (в него пишут срыв/подбор и хромота).
	var banner := root_control.get_node_or_null("StatusBanner")
	_check(banner != null, "StatusBanner потерян")
	if banner != null and gm != null:
		gm.emit_signal("status_message", "тестовое сообщение")
		await _frames(4)
		_check((banner as Label).text.contains("тестовое"), "баннер статуса не пишет")

	# 7. Камера и баг-репорт: автозагрузки на месте и не скрыты.
	var cine := root.get_node_or_null("CineCam")
	var qa := root.get_node_or_null("QATools")
	_check(cine != null, "CineCam не загрузился")
	_check(qa != null, "QATools не загрузился")
	if cine != null:
		var post: CanvasLayer = cine.get("_post")
		if post != null:
			_check(post.visible, "слой кинокамеры скрыт (F6 не покажет свои элементы)")

	# 8. Прицел: ровно один (стеклянный), старый погашен.
	var cross := root_control.get_node_or_null("Crosshair") as Label
	if cross != null:
		_check(not cross.visible, "старый прицел виден — в центре две точки")

	_finish()


func _finish() -> void:
	if _fails.is_empty():
		print("HUD INTEGRATION PASS")
		quit(0)
	else:
		print("HUD INTEGRATION FAIL (%d) " % _fails.size(), "; ".join(_fails.slice(0, 15)))
		quit(1)
