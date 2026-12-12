extends SceneTree
## Проверка геометрии меню: ничто не обрезано, строки не пересекаются, всё внутри рамки.
## Работает без рендера: Godot --headless --path . --resolution 1440x810 --script res://tools/menu_geometry_check.gd

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _run() -> void:
	print("viewport: %s" % root.get_visible_rect().size)
	var menu: Node = (load("res://addons/megapost_menu/MainMenu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(4)
	var settings: Node = root.get_node_or_null("GameSettings")
	_check_tree(menu, "главное меню")
	for page in ["video", "graphics", "audio", "input", "interface"]:
		menu.call("_open_settings", page)
		await _frames(3)
		_check_tree(menu, "настройки/" + page)
	menu.call("_open_licenses")
	await _frames(3)
	_check_tree(menu, "лицензии")
	menu.call("_close_overlay")
	for ui_scale in [1.25, 0.75, 1.0]:
		settings.call("set_value", "interface/ui_scale", ui_scale)
		await _frames(3)
		_check_tree(menu, "главное меню scale=%.2f" % ui_scale)
		menu.call("_open_settings", "input")
		await _frames(3)
		_check_tree(menu, "настройки/input scale=%.2f" % ui_scale)
		menu.call("_close_overlay")
	menu.queue_free()
	await _frames(1)

	var game: Node = (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	current_scene = game
	await _frames(6)
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	var pause: Node = game.get_node("PauseMenu")
	pause.call("open")
	await _frames(3)
	_check_tree(pause, "пауза/сводка")
	for page in ["video", "graphics", "audio", "input", "interface"]:
		pause.call("_show_page", page)
		await _frames(3)
		_check_tree(pause, "пауза/" + page)
	pause.call("_show_page", "licenses")
	await _frames(3)
	_check_tree(pause, "пауза/лицензии")
	pause.call("close")
	# Компактное окно.
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_size(Vector2i(960, 540))
		await _frames(4)
		pause.call("open")
		pause.call("_show_page", "input")
		await _frames(3)
		_check_tree(pause, "пауза/input 960x540")
		pause.call("close")
	if _fails.is_empty():
		print("MENU GEOMETRY PASS")
		quit(0)
	else:
		print("MENU GEOMETRY FAIL (%d) " % _fails.size(), "; ".join(_fails.slice(0, 30)))
		quit(1)


func _check_tree(root_node: Node, where: String) -> void:
	var frame := _find_frame(root_node)
	var frame_rect := Rect2()
	if frame != null and frame.is_visible_in_tree():
		frame_rect = (frame as Control).get_global_rect()
	for control in root_node.find_children("*", "Control", true, false):
		if control is Window or not control.is_visible_in_tree():
			continue
		var c := control as Control
		var minimum := c.get_combined_minimum_size()
		if c.size.x + 0.5 < minimum.x or c.size.y + 0.5 < minimum.y:
			_fails.append("%s: %s меньше минимума %s < %s" % [where, c.get_path(), c.size, minimum])
		if not _has_scroll_ancestor(c) and not Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1.0).encloses(c.get_global_rect()):
			_fails.append("%s: %s выходит за экран %s" % [where, c.get_path(), c.get_global_rect()])
		# Пересечения соседей внутри контейнеров.
		if c is Container and not (c is ScrollContainer):
			var previous: Control = null
			for child in c.get_children():
				if child is Control and child.is_visible_in_tree():
					var rect := (child as Control).get_global_rect()
					if previous != null and rect.intersects(previous.get_global_rect()):
						var overlap := rect.intersection(previous.get_global_rect())
						if overlap.size.x > 1.0 and overlap.size.y > 1.0:
							_fails.append("%s: пересечение %s / %s в %s" % [where, previous.name, child.name, c.get_path()])
					previous = child
	if frame_rect.size.x > 0.0:
		for control in frame.find_children("*", "Control", true, false):
			if not (control is Control) or not control.is_visible_in_tree():
				continue
			if _has_scroll_ancestor(control):
				continue
			var rect := (control as Control).get_global_rect()
			# Внутри прокрутки содержимое может выходить за рамку — его не проверяем.
			if not frame_rect.grow(1.0).encloses(rect):
				_fails.append("%s: %s выходит за рамку %s" % [where, control.get_path(), rect])
				break


func _has_scroll_ancestor(node: Node) -> bool:
	var parent := node.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			return true
		parent = parent.get_parent()
	return false


func _find_frame(node: Node) -> Control:
	if node is Control and (node as Control).get_script() != null and String((node as Control).get_script().resource_path).ends_with("MenuPlate.gd") and (node as Control).get("framed") == true:
		return node
	for child in node.get_children():
		if child is CanvasLayer or child is Control:
			var found := _find_frame(child)
			if found != null:
				return found
	return null