extends SceneTree
## Снимки чипа в живом мире: официальный маршрут, срез (обход), высокий надзор.
## Godot --path . --resolution 1280x720 --script res://tools/capture_chip.gd

var game: Node3D
var hud: CanvasLayer
var courier: CharacterBody3D
var chip


func _initialize() -> void:
	game = load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	await _frames(20)
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	hud = game.get_node_or_null("HUD") as CanvasLayer
	var streamer := game.get_node("WorldStreamer")
	var deadline := Time.get_ticks_msec() + 60000
	while not bool(streamer.get("stream_ready")) and Time.get_ticks_msec() < deadline:
		await process_frame
	courier = game.get_node("PlayerCourier") as CharacterBody3D
	chip = hud.get("chip")
	await _frames(40)

	# Выдаём заказ, чтобы линия маршрута навелась на цель.
	var parcel = load("res://core/ParcelData.gd").new()
	parcel.id = "CHIP-CAP"
	parcel.target_cell = Vector3i(3, 0, -4)
	parcel.target_address = "СЕКТОР 3-D · ПРИЁМНАЯ"
	gm.set("active_parcel", parcel)
	gm.emit_signal("parcel_assigned", parcel)
	await _frames(30)

	await _shot("res://captures/chip_00_official.png")
	var panel := hud.get_node("RootControl/ChipPanel") as Control
	var vp := root.get_viewport()
	print("panel rect=%s  viewport=%s  root_size=%s" % [
		panel.get_global_rect(), vp.get_visible_rect().size,
		(hud.get_node("RootControl") as Control).size])

	# Срез: волран/уступ — линия ломается и дрожит.
	chip.set_route_mode(&"illegal")
	await _frames(40)
	await _shot("res://captures/chip_01_break.png")

	# Накручиваем надзор до максимума: интерфейс деградирует.
	for _i in 60:
		chip.add_anomaly(0.02, "")
	chip.set_route_mode(&"illegal")
	await _frames(60)
	print("chip: anomaly=%.2f tier=%d integrity=%.2f" % [chip.anomaly, chip.tier, chip.integrity()])
	await _shot("res://captures/chip_02_surveillance.png")

	quit(0)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
