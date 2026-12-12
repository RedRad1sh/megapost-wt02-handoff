extends SceneTree
## Автотест инструментов приемки: noclip (N), указка (U) + выбор ЛКМ, отчёт (Ctrl+U -> OK), метки входов (I).
## Ввод подаётся настоящими событиями через Input.parse_input_event.

const I := preload("res://world/city/CityInteriors.gd")
var fails: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _key(code: Key, ctrl := false) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.ctrl_pressed = ctrl
		e.pressed = pressed
		Input.parse_input_event(e)
	await process_frame
	await process_frame


func _click(button: MouseButton) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		e.position = root.get_visible_rect().size * 0.5
		Input.parse_input_event(e)
	await process_frame
	await process_frame


func _run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	current_scene = game
	var ws = game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var t0 := Time.get_ticks_msec()
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	var gm := root.get_node("GameManager")
	if gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	var qa := root.get_node("QATools")
	var cam := courier.get_node("Head/Camera3D") as Camera3D

	# --- noclip: летим сквозь стену башни (вперёд в стену галереи).
	await _key(KEY_N)
	if not qa._noclip or courier.collision_mask != 0:
		fails.append("noclip_on")
	var p0 := courier.global_position
	Input.action_press("move_forward")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_W
	ev.pressed = true
	Input.parse_input_event(ev)
	for i in 30:
		await process_frame
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	Input.action_release("move_forward")
	var moved := courier.global_position.distance_to(p0)
	print("QA noclip moved=%.1f m" % moved)
	if moved < 2.0:
		fails.append("noclip_move %.1f" % moved)
	await _key(KEY_N)
	if qa._noclip or courier.collision_mask == 0:
		fails.append("noclip_off")

	# --- указка: смотрим на стену башни у спавна и выбираем 2 объекта.
	courier.global_position = ws.spawn_point()
	courier.set_physics_process(false)
	var lift := (ws.P.lot(Vector2i.ZERO).lift_side as Vector2i)
	var side := Vector2i(1, 0) if lift != Vector2i(1, 0) else Vector2i(-1, 0)
	courier.rotation.y = atan2(float(side.x), 0.0)  # лицом к стене (−side)
	cam.rotation.x = deg_to_rad(10.0)
	for i in 10:
		await process_frame
	await _key(KEY_U)
	if not qa.pointer_on:
		fails.append("pointer_on")
	await _click(MOUSE_BUTTON_LEFT)
	cam.rotation.x = deg_to_rad(-25.0)
	for i in 5:
		await process_frame
	await _click(MOUSE_BUTTON_LEFT)
	print("QA picks=%d outlines=%d" % [qa.picks.size(), qa._outlines.get_child_count()])
	for p in qa.picks:
		print("QA  pick: ", p.label, " @", (p.point as Vector3).snapped(Vector3.ONE * 0.1))
	if qa.picks.size() != 2:
		fails.append("picks=%d" % qa.picks.size())
	# Повторный клик по второму — снимает, ещё один — возвращает.
	await _click(MOUSE_BUTTON_LEFT)
	if qa.picks.size() != 1:
		fails.append("toggle_off picks=%d" % qa.picks.size())
	await _click(MOUSE_BUTTON_LEFT)

	# --- Ctrl+U -> описание -> OK.
	await _key(KEY_U, true)
	for i in 5:
		await process_frame
	if not qa._dialog.visible:
		fails.append("dialog_not_visible")
	qa._text.text = "Автотест: пятно на стене галереи у спавна."
	var dir: String = qa._out_dir()
	var before := DirAccess.get_files_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray()
	qa._dialog.get_ok_button().pressed.emit()
	for i in 5:
		await process_frame
	var after := DirAccess.get_files_at(dir)
	var new_md := ""
	for f in after:
		if f.ends_with(".md") and not before.has(f):
			new_md = f
	if new_md == "":
		fails.append("no_report")
	else:
		var txt := FileAccess.get_file_as_string(dir.path_join(new_md))
		print("QA report=", dir.path_join(new_md), " bytes=", txt.length(), " png=", FileAccess.file_exists(dir.path_join(new_md.replace(".md", ".png"))))
		if not txt.contains("Автотест") or not txt.contains("## Объекты (2)"):
			fails.append("report_content")
	if qa.picks.size() != 0:
		fails.append("picks_not_cleared")

	# --- метки входов.
	await _key(KEY_I)
	print("QA beacons=%d" % qa._beacons.get_child_count())
	if qa._beacons.get_child_count() == 0:
		fails.append("no_beacons")
	await _key(KEY_I)

	print("QA RESULT ", "PASS" if fails.is_empty() else "FAIL", " ", fails)
	quit(0 if fails.is_empty() else 1)
