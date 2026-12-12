extends SceneTree
## Тест диегетического HUD-чипа: состояние (срок/рейтинг/аномалия/режим) и живая сцена.
## Godot --headless --path . --script res://tools/test_chip_hud.gd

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
	# --- 1. Логика чипа без сцены.
	var chip = load("res://ui/ChipState.gd").new()
	_check(chip.anomaly == 0.0 and chip.tier == 0, "чип стартует не в норме")
	_check(chip.route_text().contains("ОЖИДАНИЕ"), "нет текста ожидания без заказа")

	chip.order_started(60.0)
	_check(chip.has_order and chip.time_left > 59.0, "срок не начался")
	for _i in 60:
		chip.tick(0.1)
	_check(chip.time_left < 55.0, "срок не течёт")

	# Официальный маршрут: аномалия не растёт, рейтинг после доставки выше.
	var r0: float = chip.rating
	chip.on_delivered(true, false)
	_check(chip.rating > r0, "доставка по программе не подняла рейтинг")
	_check(not chip.has_order, "заказ не закрылся после доставки")

	# Срез: аномалия растёт, тир повышается, интерфейс деградирует.
	chip.set_route_mode(&"illegal")
	_check(chip.anomaly > 0.0, "срез не дал аномалии сразу")
	for _i in 200:
		chip.tick(0.1)
	_check(chip.anomaly > 0.5, "аномалия не накопилась на срезе (%.2f)" % chip.anomaly)
	_check(chip.tier >= 2, "тир надзора не поднялся (tier=%d)" % chip.tier)
	_check(chip.integrity() < 0.6, "чип не деградировал визуально (%.2f)" % chip.integrity())
	_check(chip.route_text().contains("ОБХОД"), "режим маршрута не отражён в тексте")
	print("chip: anomaly=%.2f tier=%d (%s) integrity=%.2f rating=%.2f" % [
		chip.anomaly, chip.tier, chip.tier_name(), chip.integrity(), chip.rating])

	# Возврат на официальный путь остужает аномалию.
	chip.set_route_mode(&"official")
	var before: float = chip.anomaly
	for _i in 300:
		chip.tick(0.1)
	_check(chip.anomaly < before, "официальный маршрут не остужает аномалию")

	# --- 2. Живая сцена: чип в HUD, линия маршрута, реакция на паркур.
	var game := load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	await _frames(10)
	var hud := game.get_node_or_null("HUD")
	_check(hud != null, "HUD не найден")
	if hud == null:
		_finish()
		return
	_check(hud.get("chip") != null, "чип не создан в HUD")
	var route_line := hud.get_node_or_null("RootControl/ChipRouteLine")
	_check(route_line != null, "нет узла ChipRouteLine")
	var panel := hud.get_node_or_null("RootControl/ChipPanel")
	_check(panel != null, "нет панели чипа")

	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	await _frames(10)

	# Выдаём заказ: панель должна показать адрес и срок.
	var parcel = load("res://core/ParcelData.gd").new()
	parcel.id = "CHIP-1"
	parcel.target_cell = Vector3i(2, 0, -3)
	parcel.target_address = "СЕКТОР 2-C"
	gm.set("active_parcel", parcel)
	gm.emit_signal("parcel_assigned", parcel)
	await _frames(20)
	var chip_live = hud.get("chip")
	_check(chip_live.has_order, "HUD не начал срок по выдаче заказа")
	var deadline_label := hud.get_node("RootControl/ChipPanel/VBox/ChipDeadline") as Label
	_check(deadline_label.text.length() == 5 and deadline_label.text.contains(":"), "срок не отображается (%s)" % deadline_label.text)
	_check(bool(route_line.get("has_target")), "линия маршрута не наведена на цель")
	print("hud: deadline=%s route=%s" % [deadline_label.text, (hud.get_node("RootControl/ChipPanel/VBox/ChipRoute") as Label).text])

	# Паркур вне программы (волран/уступ) должен переключить чип в «обход».
	var motor = courier.get("parkour")
	_check(motor != null, "мотор паркура не найден")
	if motor != null:
		motor.setState(motor.S.WALLRUN)
		await _frames(10)
		_check(chip_live.route_mode == &"illegal", "волран не помечен как обход программы")
		motor.setState(motor.S.GROUND)
		await _frames(10)
		_check(chip_live.route_mode == &"official", "возврат на землю не вернул официальный маршрут")

	_finish()


func _finish() -> void:
	if _fails.is_empty():
		print("CHIP HUD PASS")
		quit(0)
	else:
		print("CHIP HUD FAIL (%d) " % _fails.size(), "; ".join(_fails.slice(0, 20)))
		quit(1)
