extends SceneTree
## Тест тела-заглушки: манекен в сцене курьера, клипы играют напрямую (общий скелет UAL2).
## Godot --headless --path . --script res://tools/test_courier_avatar.gd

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
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 200)
	cs.shape = box
	floor_body.add_child(cs)
	floor_body.position = Vector3(0, -0.5, 0)
	world.add_child(floor_body)

	var player := (load("res://player/PlayerCourier.tscn") as PackedScene).instantiate() as CharacterBody3D
	player.position = Vector3(0, 0.05, 0)
	world.add_child(player)
	await _frames(8)
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	await _frames(10)

	var avatar: Node = player.get_node_or_null("Body")
	_check(avatar != null, "нет узла Body в сцене курьера")
	if avatar == null:
		_finish()
		return
	await _frames(6)
	_check(bool(avatar.call("is_ready")), "CourierAvatar не собрался (скелет/клипы)")
	var clips: PackedStringArray = avatar.call("clip_list")
	# These are separate actions on the same skinned body, not aliases for a generic jump/climb.
	for action in ["Catch", "Hang", "Shimmy_L", "Shimmy_R", "Heave", "Climb", "VaultOver", "VaultOnto", "VaultHigh", "PipeCatch", "PipeClimb", "PipeSlide", "PipePush", "PipeOpen", "PipeBrake", "SlideEnter", "SlideLow", "RollTuck", "Brace"]:
		_check(("travel/" + str(action)) in clips, "не загружена фаза: %s" % action)
	_check(clips.size() > 40, "клипы не подхватились: %d" % clips.size())
	print("клипов в теле: %d" % clips.size())

	# В FPS: модель рук на камере видна, тело на земле урезано до таза и ног (без головы, торса и рук).
	_check(bool(avatar.get("show_in_first_person")), "FPS-режим не включён по умолчанию")
	# Камера Mirror's Edge: тело без головы и шеи + полная копия только для тени.
	var body: MeshInstance3D = avatar.get("_body")
	var shadow: MeshInstance3D = avatar.get("_shadow")
	_check(body != null and shadow != null, "нет меша тела или теневой копии")
	if body != null and shadow != null:
		var tri_body := 0
		var tri_full := 0
		for si in body.mesh.get_surface_count():
			tri_body += (body.mesh.surface_get_arrays(si)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		for si in shadow.mesh.get_surface_count():
			tri_full += (shadow.mesh.surface_get_arrays(si)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		print("треугольники тела: целое=%d без головы=%d" % [tri_full, tri_body])
		_check(tri_body > tri_full * 0.7 and tri_body < tri_full, "голова не вырезана: %d из %d" % [tri_body, tri_full])
		_check(shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and shadow.visible, "теневая копия не в режиме «только тень»")
		_check(body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "видимое тело бросает тень (двойная тень)")
	avatar.call("set_first_person", false)
	_check(body.mesh == shadow.mesh and not shadow.visible, "в спектаторе тело должно быть целым")
	avatar.call("set_first_person", true)
	# Стартовый наклон референса и привязка объектива к анимированной голове при беге.
	var cam: Camera3D = player.get_node("Head/Camera3D")
	_check(absf(rad_to_deg(cam.rotation.x) + 20.0) < 0.01, "нет стартового наклона референса (-20°)")
	cam.rotation.x = 0.0
	var test_skeleton: Skeleton3D = avatar.get("_skeleton")
	var test_head := test_skeleton.find_bone("Head")
	Input.action_press("move_forward")
	await _frames(30)
	var eye_error := 0.0
	for _i in 20:
		await physics_frame
		# Таймер срабатывает после _process: проверяем штатное обновление камеры.
		await create_timer(0.0).timeout
		var pose := test_skeleton.get_bone_global_pose(test_head)
		var eye := test_skeleton.to_global(pose.origin + pose.basis.orthonormalized() * Vector3(0.0, 0.08, 0.09))
		eye_error = maxf(eye_error, cam.global_position.distance_to(eye))
	Input.action_release("move_forward")
	await _frames(30)
	# Сглаживание отстаёт от движущейся кости, но не должно менять кадрирование бега.
	print("отклонение сглаженной камеры от позиции глаз при беге: %.4f м" % eye_error)
	_check(eye_error < 0.02, "камера ушла от привязки глаз больше чем на 2 см (%.4f м)" % eye_error)
	_check(is_equal_approx(cam.fov, 59.0) and is_equal_approx(cam.near, 0.05), "проекция не из референса")
	var fwd0 := -player.global_basis.z
	var z0 := cam.global_position.dot(fwd0)
	cam.rotation.x = deg_to_rad(-70.0)
	await _frames(30)
	var moved_fwd := cam.global_position.dot(fwd0) - z0
	var swan: Vector2 = avatar.get("_swan")
	print("TdSwanNeck при взгляде -70°: вперёд %.3f м, вниз %.3f м; таз назад %.3f м; камера итого вперёд %.3f м" % [swan.x, swan.y, float(avatar.get("_hips")), moved_fwd])
	# Формула DICE при -70°: 0.35·t·cos(t·π/4), t=(70-15)/74 -> 0.217 м.
	_check(absf(swan.x - 0.217) < 0.02, "TdSwanNeck вперёд не по формуле (%.3f)" % swan.x)
	_check(moved_fwd > 0.05, "камера не ушла вперёд (%.3f)" % moved_fwd)
	cam.rotation.x = 0.0
	await _frames(20)

	# Скелет реально двигается клипом
	var skel: Skeleton3D = null
	var stack: Array = [avatar]
	while not stack.is_empty():
		var x = stack.pop_back()
		if x is Skeleton3D:
			skel = x
		for c in x.get_children():
			stack.append(c)
	_check(skel != null, "скелет тела не найден")
	if skel == null:
		_finish()
		return
	print("костей в теле: %d" % skel.get_bone_count())

	var head_i: int = skel.find_bone("Head")
	var leg_i: int = skel.find_bone("thigh_l")
	var before_head: Vector3 = skel.get_bone_global_pose(head_i).origin
	var before_leg: Vector3 = skel.get_bone_global_pose(leg_i).origin

	# Идём вперёд: должен включиться Walk или Run и кости двинуться.
	Input.action_press("move_forward")
	await _frames(40)
	var walk_clip: String = String(avatar.call("current_clip"))
	var moved := 0.0
	for _i in 30:
		await physics_frame
		var hn: Vector3 = skel.get_bone_global_pose(head_i).origin
		var ln: Vector3 = skel.get_bone_global_pose(leg_i).origin
		moved = maxf(moved, maxf(before_head.distance_to(hn), before_leg.distance_to(ln)))
	Input.action_release("move_forward")
	print("клип ходьбы=%s  макс сдвиг костей=%.3f м" % [walk_clip, moved])
	_check(walk_clip in ["Walk", "Jog_Fwd", "Sprint"], "на ходу не Walk/Jog/Sprint (%s)" % walk_clip)
	_check(moved > 0.01, "скелет не двигается клипом (%.3f)" % moved)

	# Остановка -> Idle
	await _frames(60)
	var idle_clip: String = String(avatar.call("current_clip"))
	print("клип покоя=%s" % idle_clip)
	_check(idle_clip == "Idle", "после остановки не Idle (%s)" % idle_clip)

	# Подкат: разгоняемся и жмём присед на ходу — мотор сам войдёт в SLIDE.
	var motor = player.get("parkour")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(70)
	Input.action_press("crouch")
	await _frames(6)
	var slide_clip: String = String(avatar.call("current_clip"))
	var slide_playing: String = str(avatar.get("_anim").assigned_animation)
	_check(slide_playing in ["travel/SlideEnter", "travel/SlideLow"], "камера курьера: неверный подкат %s" % slide_playing)
	var slide_state: int = int(motor.state)
	Input.action_release("crouch")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	print("подкат: state=%d клип=%s" % [slide_state, slide_clip])
	_check(slide_state == int(motor.S.SLIDE), "мотор не вошёл в подкат (%d)" % slide_state)
	_check(slide_clip == "pov/Slide_Start" or slide_clip == "pov/Slide", "в подкате не Slide (%s)" % slide_clip)
	var saw_slide_exit := false
	for i in 100:
		await physics_frame
		saw_slide_exit = saw_slide_exit or str(avatar.get("_anim").assigned_animation) == "travel/SlideRise"
	_check(saw_slide_exit, "отпустили Ctrl на открытой площадке, анимация выхода из подката пропущена")

	# Прыжок вверх
	motor.setState(motor.S.GROUND)
	await _frames(4)
	Input.action_press("jump")
	await _frames(6)
	Input.action_release("jump")
	var air_clip: String = String(avatar.call("current_clip"))
	var jump_playing: String = str(avatar.get("_anim").assigned_animation)
	_check(jump_playing in ["travel/Rise", "travel/Float"], "камера курьера: неверный прыжок %s" % jump_playing)
	print("клип в прыжке=%s" % air_clip)
	_check(air_clip == "Jump_Start" or air_clip == "Jump",
		"в воздухе не клип прыжка (%s)" % air_clip)

	# Бег по стене: клип по стороне стены (реальный мотор, но без стены в песочнице).
	for side in [-1, 1]:
		motor.state = motor.S.WALLRUN
		motor.walls.wall_side = side
		avatar.call("_update_clip", motor)
		var wc := String(avatar.call("current_clip"))
		print("бег по стене side=%d клип=%s" % [side, wc])
		_check(wc == ("pov/WallRun_L" if side < 0 else "pov/WallRun_R"), "на стене не тот клип (%s)" % wc)
		_check(String(avatar.get("_anim").assigned_animation) == wc, "подмена волрана клипом с выносом свободной руки")

	_finish()


func _finish() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "crouch", "sprint"]:
		if InputMap.has_action(a):
			Input.action_release(a)
	if _fails.is_empty():
		print("AVATAR PASS")
		quit(0)
	else:
		print("AVATAR FAIL (%d) " % _fails.size(), "; ".join(_fails.slice(0, 20)))
		quit(1)
