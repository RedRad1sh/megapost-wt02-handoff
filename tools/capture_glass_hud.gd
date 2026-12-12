extends SceneTree
## Снимки стеклянного HUD в игре: ожидание, заказ, высокая аномалия.
## Godot --path . --resolution 1280x720 --script res://tools/capture_glass_hud.gd

var game: Node3D
var glass: CanvasLayer
var legacy: CanvasLayer


func _initialize() -> void:
	game = load("res://world/MainGame.tscn").instantiate() as Node3D
	root.add_child(game)
	await _frames(20)
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	var streamer := game.get_node("WorldStreamer")
	var dl := Time.get_ticks_msec() + 60000
	while not bool(streamer.get("stream_ready")) and Time.get_ticks_msec() < dl:
		await process_frame
	await _frames(40)
	glass = game.get_node("CourierHUD")
	legacy = game.get_node("LegacyHUD")

	await _shot("res://captures/glass_00_idle.png")

	# Заказ: адрес, дистанция, срок, груз в руках.
	var parcel = load("res://core/ParcelData.gd").new()
	parcel.id = "0714"
	parcel.target_cell = Vector3i(3, 0, -6)
	parcel.target_address = "Регистратор 12"
	gm.set("active_parcel", parcel)
	gm.emit_signal("parcel_assigned", parcel)
	await _frames(30)
	await _shot("res://captures/glass_01_order.png")

	# Аномалия до «проверки»: цвет предупреждения.
	var chip = legacy.get("chip")
	for _i in 30:
		chip.add_anomaly(0.02, "")
	await _frames(30)
	print("anomaly=%.2f tier=%d" % [chip.anomaly, chip.tier])
	await _shot("res://captures/glass_02_caution.png")

	# Высокий надзор: красный.
	for _i in 30:
		chip.add_anomaly(0.02, "")
	await _frames(30)
	print("anomaly=%.2f tier=%d" % [chip.anomaly, chip.tier])
	await _shot("res://captures/glass_03_alert.png")
	quit(0)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
