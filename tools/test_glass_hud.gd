extends SceneTree
## Тест стеклянного HUD в игре: узел на месте, видимый, данные доходят из игры.
## Godot --headless --path . --script res://tools/test_glass_hud.gd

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
	await _frames(20)
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	await _frames(10)

	var glass := game.get_node_or_null("CourierHUD")
	var legacy := game.get_node_or_null("LegacyHUD")
	_check(glass != null, "CourierHUD не добавлен в сцену")
	_check(legacy != null, "прежний HUD не найден")
	if legacy != null:
		# Слой обязан быть видимым: в нём дневник, диалоги и загрузка.
		_check(legacy.visible, "прежний HUD скрыт целиком — это ломает дневник и диалоги")
	if glass == null:
		_finish()
		return

	_check(glass.visible, "CourierHUD невидим")
	var screen := glass.get_node_or_null("Screen")
	_check(screen != null, "нет узла Screen")
	# Сборка программная: проверяем по числу дочерних узлов в дереве.
	var total := _count_nodes(glass)
	print("узлов в CourierHUD: %d" % total)
	_check(total > 20, "HUD не собрал панели (%d узлов)" % total)

	# Мост: старый HUD должен найти стеклянный и передать данные.
	var legacy_script: Variant = legacy.get("glass") if legacy != null else null
	_check(legacy_script != null, "старый HUD не нашёл стеклянный (мост не подключён)")

	# Выдаём заказ — в HUD должны появиться адрес и таймер.
	var parcel = load("res://core/ParcelData.gd").new()
	parcel.id = "0714"
	parcel.target_cell = Vector3i(3, 0, -4)
	parcel.target_address = "Регистратор 12"
	gm.set("active_parcel", parcel)
	gm.emit_signal("parcel_assigned", parcel)
	await _frames(20)

	var texts := _collect_text(glass)
	print("текстов HUD: %d" % texts.size())
	var joined := " | ".join(texts)
	print("фрагмент: ", joined.substr(0, 260))
	_check(joined.contains("0714"), "номер заказа не попал в HUD")
	# HUD печатает адрес в верхнем регистре (стиль консоли чипа).
	_check(joined.to_upper().contains("РЕГИСТРАТОР 12"), "адрес не попал в HUD")

	# Чип: аномалия должна дойти до панели
	var chip = legacy.get("chip")
	chip.add_anomaly(0.55, "тест")
	await _frames(20)
	var texts2 := " | ".join(_collect_text(glass))
	print("chip.anomaly=%.3f  tier=%d" % [chip.anomaly, chip.tier])
	print("аномалия в HUD: ", "да" if texts2.contains("%") else "нет")
	_check(texts2.contains("55") or texts2.contains("54") or texts2.contains("ПРОВЕРКА"),
		"аномалия не отображается в HUD")

	_finish()


func _count_nodes(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += _count_nodes(ch)
	return c


func _collect_text(n: Node) -> Array[String]:
	var out: Array[String] = []
	if n is Label:
		var t: String = (n as Label).text
		if not t.strip_edges().is_empty():
			out.append(t)
	if n is RichTextLabel:
		out.append((n as RichTextLabel).text)
	for ch in n.get_children():
		out.append_array(_collect_text(ch))
	return out


func _finish() -> void:
	if _fails.is_empty():
		print("GLASS HUD PASS")
		quit(0)
	else:
		print("GLASS HUD FAIL (%d) " % _fails.size(), "; ".join(_fails.slice(0, 15)))
		quit(1)
