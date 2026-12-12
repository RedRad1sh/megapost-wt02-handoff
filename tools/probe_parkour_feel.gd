extends SceneTree
## Замер: сколько метров персонаж проезжает после приземления без ввода, и работает ли кувырок.

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await physics_frame


func _box(parent: Node3D, pos: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	b.add_child(cs)
	b.position = pos
	parent.add_child(b)


func _release() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "crouch", "sprint", "parkour_turn_180"]:
		if InputMap.has_action(a):
			Input.action_release(a)


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	_box(world, Vector3(0, -0.5, -60), Vector3(80, 1, 260))
	var player := (load("res://player/PlayerCourier.tscn") as PackedScene).instantiate() as CharacterBody3D
	player.position = Vector3(0, 0.05, 60)
	world.add_child(player)
	await _frames(6)
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	await _frames(10)
	var m = player.get("parkour")

	# --- A. Скорость после приземления: спринт до упора, прыжок, отпустить всё, замер торможения.
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(150)
	print("A sprint=%.2f" % Vector2(player.velocity.x, player.velocity.z).length())
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var landed_at := Vector3.ZERO
	var landed := false
	for _i in 200:
		await physics_frame
		if not landed and player.is_on_floor() and int(m.state) == int(m.S.GROUND):
			landed = true
			landed_at = player.global_position
			print("A landing speed=%.2f drop=%.2f" % [
				Vector2(player.velocity.x, player.velocity.z).length(),
				float(m.air_peak_y) - player.global_position.y])
			break
	var dist := 0.0
	var t := 0.0
	for _i in 240:
		await physics_frame
		t += 1.0 / 60.0
		dist = Vector2(player.global_position.x - landed_at.x, player.global_position.z - landed_at.z).length()
		if Vector2(player.velocity.x, player.velocity.z).length() < 0.4:
			break
	print("A post-landing slide=%.2f m in %.2f s" % [dist, t])

	# --- B. То же, но с зажатым Ctrl за 0.5 с до земли (раннее нажатие).
	_release()
	player.global_position = Vector3(0, 6.0, 0)
	player.velocity = Vector3(0, -0.1, 0)
	await _frames(4)
	var roll_b_held := false
	var pressed_early := false
	for _i in 200:
		await physics_frame
		if not pressed_early and player.global_position.y < 5.0:
			Input.action_press("crouch")
			pressed_early = true
			print("B нажал Ctrl на высоте %.2f, скорость падения %.2f" % [player.global_position.y, player.velocity.y])
		if int(m.state) == int(m.S.ROLL):
			roll_b_held = true
			break
		if player.is_on_floor() and int(m.state) != int(m.S.ROLL):
			break
	Input.action_release("crouch")
	print("B roll при зажатом Ctrl заранее: %s (state=%d)" % [roll_b_held, int(m.state)])
	await _frames(90)

	# --- C. Точно в окне 0.2 с до земли.
	_release()
	player.global_position = Vector3(0, 4.0, 0)
	player.velocity = Vector3(0, -0.1, 0)
	await _frames(4)
	var roll_c := false
	for _i in 200:
		await physics_frame
		if player.global_position.y < 0.75 and player.velocity.y < -3.0:
			Input.action_press("crouch")
		if int(m.state) == int(m.S.ROLL):
			roll_c = true
			break
		if player.is_on_floor() and int(m.state) != int(m.S.ROLL):
			break
	Input.action_release("crouch")
	print("C roll при нажатии в окне: %s (state=%d)" % [roll_c, int(m.state)])

	# --- D. Спринт-прыжок, W держим до касания, потом отпускаем: сколько проезжает.
	_release()
	player.global_position = Vector3(0, 0.05, 40)
	player.velocity = Vector3.ZERO
	await _frames(6)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(200)
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	var d_land := Vector3.ZERO
	for _i in 200:
		await physics_frame
		if player.is_on_floor() and int(m.state) == int(m.S.GROUND):
			d_land = player.global_position
			break
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var d_speed := Vector2(player.velocity.x, player.velocity.z).length()
	await _frames(60)
	var d_dist := Vector2(player.global_position.x - d_land.x, player.global_position.z - d_land.z).length()
	print("D спринт-прыжок: скорость при касании=%.2f, проехал за 1 с=%.2f м, остаток=%.2f" % [
		d_speed, d_dist, Vector2(player.velocity.x, player.velocity.z).length()])

	# --- E. То же, но W держим ещё 0.3 с после касания (как играет человек).
	_release()
	player.global_position = Vector3(0, 0.05, 20)
	player.velocity = Vector3.ZERO
	await _frames(6)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(200)
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	for _i in 200:
		await physics_frame
		if player.is_on_floor() and int(m.state) == int(m.S.GROUND):
			break
	var e_land := player.global_position
	await _frames(18)
	_release()
	await _frames(90)
	var e_dist := Vector2(player.global_position.x - e_land.x, player.global_position.z - e_land.z).length()
	print("E с задержкой W 0.3 с: проехал=%.2f м" % e_dist)

	# --- F. Дёрганье камеры на выходе из кувырка: max |Δ head.rotation.x| по кадрам.
	_release()
	player.global_position = Vector3(0, 3.6, 0)
	player.velocity = Vector3(0, -0.1, 0)
	await _frames(4)
	var head := player.get_node("Head") as Node3D
	var prev_x: float = head.rotation.x
	var max_jump := 0.0
	var jump_frame := -1
	var roll_started := false
	for i in 240:
		await physics_frame
		if not roll_started:
			if int(m.state) == int(m.S.ROLL):
				roll_started = true
			elif player.global_position.y < 0.85 and player.velocity.y < -3.0:
				Input.action_press("crouch")
			prev_x = head.rotation.x
			continue
		var dx: float = absf(wrapf(head.rotation.x - prev_x, -PI, PI))
		if dx > max_jump:
			max_jump = dx
			jump_frame = i
		prev_x = head.rotation.x
		if int(m.state) == int(m.S.GROUND) and i > 20:
			break
	Input.action_release("crouch")
	print("F кувырок: max Δhead.x за кадр=%.4f рад (%.1f°) на кадре %d, финал=%.4f" % [
		max_jump, rad_to_deg(max_jump), jump_frame, head.rotation.x])
	await _frames(30)
	print("F через 0.5 с: head.x=%.4f" % head.rotation.x)

	# --- G. Рывок именно на выходе: кадр перехода ROLL -> GROUND и следующие 20 кадров.
	_release()
	player.global_position = Vector3(0, 3.6, 0)
	player.velocity = Vector3(0, -0.1, 0)
	await _frames(4)
	var was_roll := false
	var exit_delta := 0.0
	var prev2: float = head.rotation.x
	for _i in 240:
		await physics_frame
		var in_roll: bool = int(m.state) == int(m.S.ROLL)
		if not in_roll and player.global_position.y < 0.85 and player.velocity.y < -3.0 and not was_roll:
			Input.action_press("crouch")
		if was_roll and not in_roll:
			exit_delta = maxf(exit_delta, absf(wrapf(head.rotation.x - prev2, -PI, PI)))
			for _j in 20:
				await physics_frame
				exit_delta = maxf(exit_delta, absf(wrapf(head.rotation.x - prev2, -PI, PI)))
				prev2 = head.rotation.x
			break
		if in_roll:
			was_roll = true
		prev2 = head.rotation.x
	Input.action_release("crouch")
	print("G рывок на выходе из кувырка: max Δ=%.4f рад (%.2f°)" % [exit_delta, rad_to_deg(exit_delta)])

	# --- H. Остальные каналы камеры на выходе: высота головы, крен, FOV.
	_release()
	player.global_position = Vector3(0, 3.6, 0)
	player.velocity = Vector3(0, -0.1, 0)
	await _frames(4)
	var cam := player.get_node("Head/Camera3D") as Camera3D
	var was_roll2 := false
	var dy_max := 0.0
	var dz_max := 0.0
	var dfov_max := 0.0
	var prev_y: float = head.position.y
	var prev_z: float = cam.rotation.z
	var prev_fov: float = cam.fov
	for _i in 300:
		await physics_frame
		var in_roll3: bool = int(m.state) == int(m.S.ROLL)
		if not in_roll3 and player.global_position.y < 0.85 and player.velocity.y < -3.0 and not was_roll2:
			Input.action_press("crouch")
		if was_roll2 and not in_roll3:
			for _j in 24:
				await physics_frame
				dy_max = maxf(dy_max, absf(head.position.y - prev_y))
				dz_max = maxf(dz_max, absf(cam.rotation.z - prev_z))
				dfov_max = maxf(dfov_max, absf(cam.fov - prev_fov))
				prev_y = head.position.y
				prev_z = cam.rotation.z
				prev_fov = cam.fov
			break
		if in_roll3:
			was_roll2 = true
		prev_y = head.position.y
		prev_z = cam.rotation.z
		prev_fov = cam.fov
	Input.action_release("crouch")
	print("H выход из кувырка: max Δy=%.3f м, max Δroll=%.4f рад (%.2f°), max Δfov=%.2f°" % [
		dy_max, dz_max, rad_to_deg(dz_max), dfov_max])

	# --- I. Зажатый Ctrl с начала падения гасит и тяжёлое приземление (14 м).
	_release()
	player.global_position = Vector3(0, 14.2, 0)
	player.velocity = Vector3(0, -0.1, 0)
	await _frames(4)
	Input.action_press("crouch")
	var hold_result := "не сработал"
	for _i in 400:
		await physics_frame
		if int(m.state) == int(m.S.ROLL):
			hold_result = "кувырок"
			break
		if player.is_on_floor() and int(m.state) != int(m.S.ROLL):
			hold_result = "приземление state=%d" % int(m.state)
			break
	Input.action_release("crouch")
	print("I зажатый Ctrl с 14 м: %s" % hold_result)
	await _frames(90)

	# --- J. Без Ctrl тяжёлое приземление остаётся жёстким (механика не ослаблена).
	_release()
	player.global_position = Vector3(0, 14.2, 0)
	player.velocity = Vector3(0, -0.1, 0)
	await _frames(4)
	var heavy := false
	for _i in 400:
		await physics_frame
		if int(m.state) == int(m.S.HARD_LANDING):
			heavy = true
			break
		if player.is_on_floor() and int(m.state) == int(m.S.GROUND):
			await _frames(6)
			heavy = int(m.state) == int(m.S.HARD_LANDING)
			break
	print("J без Ctrl с 14 м: жёсткая посадка=%s (state=%d)" % [heavy, int(m.state)])
	await _frames(120)

	world.queue_free()
	await _frames(3)
	print("PROBE DONE")
	quit(0)
