extends SceneTree
## Снимки меню для визуальной проверки: главное меню, страницы настроек, лицензии,
## пауза в игре поверх живого мира.
## Godot --path . --resolution 1440x810 --script res://tools/capture_menu.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var menu: Node = (load("res://addons/megapost_menu/MainMenu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(6)
	await _shot("res://captures/menu_00_main.png")
	menu.call("_open_settings", "video")
	await _frames(3)
	await _shot("res://captures/menu_01_video.png")
	menu.call("_show_settings_page", "input")
	await _frames(3)
	await _shot("res://captures/menu_02_input.png")
	menu.call("_open_licenses")
	await _frames(3)
	await _shot("res://captures/menu_03_licenses.png")
	menu.queue_free()
	await _frames(1)

	var game: Node = (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	current_scene = game
	await _frames(20)
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	var streamer := game.get_node("WorldStreamer")
	var deadline := Time.get_ticks_msec() + 90000
	while not bool(streamer.get("stream_ready")) and Time.get_ticks_msec() < deadline:
		await process_frame
	await _frames(30)
	var pause: Node = game.get_node("PauseMenu")
	pause.call("open")
	await _frames(4)
	await _shot("res://captures/menu_04_pause_summary.png")
	pause.call("_show_page", "audio")
	await _frames(3)
	await _shot("res://captures/menu_05_audio.png")
	pause.call("_show_page", "graphics")
	await _frames(3)
	await _shot("res://captures/menu_06_graphics.png")
	pause.call("_show_page", "interface")
	await _frames(3)
	await _shot("res://captures/menu_07_interface.png")
	pause.call("_show_page", "video")
	await _frames(3)
	await _shot("res://captures/menu_08_video_pause.png")
	pause.call("close")
	await _frames(2)
	quit(0)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_viewport().get_texture().get_image()
	image.save_png(path)
	_dump_rects(path + ".rects.json", image.get_size())
	print("saved ", path)


## Прямоугольники видимых текстов в пикселях снимка — для проверки контраста без глаз.
func _dump_rects(path: String, image_size: Vector2i) -> void:
	var viewport_size := root.get_visible_rect().size
	var to_px := Vector2(image_size) / viewport_size
	var items: Array = []
	for node in current_scene.find_children("*", "Control", true, false):
		var c := node as Control
		if not (c is Label or c is Button) or not c.is_visible_in_tree():
			continue
		var text := str(c.get("text"))
		if text.strip_edges() == "":
			continue
		var rect := Rect2(c.global_position * to_px, c.size * to_px)
		var color: Color = c.get_theme_color("font_color")
		items.append({
			"path": String(c.get_path()),
			"text": text,
			"rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y],
			"color": [color.r, color.g, color.b, color.a],
			"font_size_px": c.get_theme_font_size("font") * c.get_global_transform().get_scale().x * to_px.x,
		})
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(items))
	file.close()
