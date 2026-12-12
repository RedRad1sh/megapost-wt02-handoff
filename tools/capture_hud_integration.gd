extends SceneTree
## Снимки прежних элементов HUD рядом со стеклянным: дневник, диалог, загрузка.
## Godot --path . --resolution 1280x720 --script res://tools/capture_hud_integration.gd

var game: Node3D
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
	legacy = game.get_node("LegacyHUD")
	await _frames(40)
	await _shot("res://captures/integration_00_base.png")

	# Дневник
	legacy.call("open_personal_notebook")
	await _frames(20)
	await _shot("res://captures/integration_01_notebook.png")
	print("дневник visible=", (legacy.get_node("RootControl/NotebookModal") as Control).visible)
	legacy.call("close_personal_notebook")
	await _frames(15)

	# Диалог
	var lines: Array[String] = ["Смена началась. Посылки не вскрывать.", "Маршрут придёт на чип."]
	var choices: Array[String] = ["[1 / E] Принять"]
	gm.call("open_dialogue", "СТАРШИЙ СМЕНЫ КОРНЕЛИЙ", lines, choices, Callable())
	await _frames(15)
	await _shot("res://captures/integration_02_dialogue.png")
	print("диалог visible=", (legacy.get_node("RootControl/DialogueModal") as Control).visible)
	gm.call("close_dialogue")
	await _frames(10)
	quit(0)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
