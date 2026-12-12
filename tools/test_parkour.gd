extends SceneTree
## Headless-тест механик паркура из faith-runner на реальном PlayerCourier.
## Run: Godot --headless --path <project> --script res://tools/test_parkour.gd
## Печатает "PARKOUR PASS"/"PARKOUR FAIL <причины>". Классы проекта по имени не упоминаются.

var _fails: Array[String] = []
var _log: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)


func _note(msg: String) -> void:
	_log.append(msg)
	print("  · ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await physics_frame


func _box(parent: Node3D, pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.position = pos
	parent.add_child(body)
	return body


func _release_all() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "crouch", "sprint", "parkour_turn_180"]:
		if InputMap.has_action(a):
			Input.action_release(a)


func _place(player: CharacterBody3D, pos: Vector3, yaw: float) -> void:
	_release_all()
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.rotation.y = yaw
	if player.get("parkour") != null:
		var m = player.get("parkour")
		m.yaw_rad = yaw
		m.pitch_rad = 0.0
		m.sprint_timer = 0.0
		m.sprint_energy = 0.0
		m.setState(m.S.GROUND)
	await _frames(6)


func _run() -> void:
	var world := Node3D.new()
	world.name = "ParkourSandbox"
	root.add_child(world)
	# Пол и «улица» вдоль -Z
	_box(world, Vector3(0, -0.5, 0), Vector3(40, 1, 200))
	# 1. невысокий бордюр 0.42 м
	_box(world, Vector3(0, 0.21, -8), Vector3(6, 0.42, 0.8))
	# 2. тонкая стена 1.1 м для вольта
	_box(world, Vector3(0, 0.55, -24), Vector3(6, 1.1, 0.35))
	# 3. высокая гладкая стена для волклайма/волрана
	_box(world, Vector3(-6.0, 6.0, -52), Vector3(0.6, 12, 18))
	# 4. уступ на 2.0 м
	_box(world, Vector3(10.0, 5.0, -70), Vector3(8, 10, 8))

	var player := (load("res://player/PlayerCourier.tscn") as PackedScene).instantiate() as CharacterBody3D
	player.position = Vector3(0, 0.05, 4)
	world.add_child(player)
	await _frames(6)
	var gm := root.get_node_or_null("GameManager")
	if gm and gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	await _frames(10)

	var motor = player.get("parkour")
	_check(motor != null, "player.parkour не создан")
	if motor == null:
		_finish()
		return
	_check(InputMap.has_action("parkour_turn_180"), "нет действия parkour_turn_180")
	_check(motor.tuning.gravity > 15.0 and absf(motor.tuning.jump_velocity - 6.3) < 0.01, "тюнинг не из faith-runner")

	# --- 1. Кривая спринта: 4.0 -> растёт до >5.2
	await _place(player, Vector3(0, 0.05, 4), 0.0)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(50)
	var v1 := Vector2(player.velocity.x, player.velocity.z).length()
	await _frames(120)
	var v2 := Vector2(player.velocity.x, player.velocity.z).length()
	_release_all()
	_note("спринт 0.8с=%.2f м/с, 2.8с=%.2f м/с" % [v1, v2])
	_check(v1 >= 3.9, "спринт не набрал базовые 4.0 м/с (%.2f)" % v1)
	_check(v2 > v1 + 0.4, "кривая спринта не растёт (%.2f -> %.2f)" % [v1, v2])
	_check(v2 <= 7.25, "спринт превысил 7.2 м/с (%.2f)" % v2)

	# --- 2. Додж: полный боковой инпут + прыжок
	await _place(player, Vector3(0, 0.05, 4), 0.0)
	Input.action_press("move_right")
	await _frames(12)
	Input.action_press("jump")
	await _frames(3)
	var side_spd: float = absf(player.velocity.x)
	var climbing: bool = player.velocity.y > 1.5
	_release_all()
	_note("додж: vx=%.2f vy=%.2f" % [side_spd, player.velocity.y])
	_check(side_spd > 3.5, "додж не выбросил вбок (vx=%.2f)" % side_spd)
	_check(climbing or side_spd > 4.0, "додж без вертикального импульса")

	# --- 3. Авто-шаг по бордюру 0.42 м
	await _place(player, Vector3(0, 0.05, -4.0), 0.0)
	Input.action_press("move_forward")
	var max_y := 0.0
	for _i in 90:
		await physics_frame
		max_y = maxf(max_y, player.global_position.y)
	_release_all()
	_note("бордюр: max_y=%.2f z=%.2f" % [max_y, player.global_position.z])
	_check(max_y > 0.33 and player.global_position.z < -8.0, "не перешагнул бордюр 0.42 м (max_y=%.2f)" % max_y)

	# --- 4. Вольт через стену 1.1 м
	await _place(player, Vector3(0, 0.05, -14.0), 0.0)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	# Ждём подхода к стене (z=-23.8) и жмём прыжок в пределах дистанции пробы вольта.
	for _i in 200:
		await physics_frame
		if player.global_position.z < -22.5:
			break
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	var voy := false
	for _i in 120:
		await physics_frame
		if int(motor.state) == int(motor.S.VAULT):
			voy = true
			break
	var past: bool = player.global_position.z < -24.4
	_release_all()
	_note("вольт: state=%d z=%.2f" % [int(motor.state), player.global_position.z])
	_check(voy, "вольт не сработал на стене 1.1 м")
	await _frames(40)
	_check(player.global_position.z < -24.4 or past, "не оказался за стеной после вольта (z=%.2f)" % player.global_position.z)

	# --- 5. Подкат с ходу
	await _place(player, Vector3(0, 0.05, 4), 0.0)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(90)
	var slide_seen := false
	Input.action_press("crouch")
	for _i in 40:
		await physics_frame
		if int(motor.state) == int(motor.S.SLIDE):
			slide_seen = true
			break
	var slide_h: float = (player.get_node("CollisionShape3D") as CollisionShape3D).shape.height
	await _frames(14)
	slide_h = (player.get_node("CollisionShape3D") as CollisionShape3D).shape.height
	_release_all()
	_note("подкат: state=%d капсула=%.2f" % [int(motor.state), slide_h])
	_check(slide_seen, "подкат не начался на скорости")
	_check(slide_h < 1.45, "капсула в подкате не сжалась (%.2f)" % slide_h)
	await _frames(110)
	_check((player.get_node("CollisionShape3D") as CollisionShape3D).shape.height > 1.75, "капсула не вернулась после подката")
	await _frames(60)
	Input.action_release("crouch")
	await _frames(20)

	# --- 6. Волклайм: бег в стену + прыжок
	await _place(player, Vector3(-3.4, 0.05, -46.0), deg_to_rad(90.0))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(40)
	Input.action_press("jump")
	var wall_state := -1
	for _i in 40:
		await physics_frame
		if int(motor.state) in [int(motor.S.WALLRUN), int(motor.S.WALLCLIMB)]:
			wall_state = int(motor.state)
			break
	Input.action_release("jump")
	var climbed_y: float = player.global_position.y
	for _i in 30:
		await physics_frame
	climbed_y = maxf(climbed_y, player.global_position.y)
	_release_all()
	_note("стена: state=%d y=%.2f" % [wall_state, climbed_y])
	_check(wall_state >= 0, "волран/волклайм не включился у гладкой стены")

	# --- 7. Кувырок по таймингу: падение с 4 м, присед за 0.2 с до земли
	await _place(player, Vector3(16.0, 4.2, 20.0), 0.0)
	var roll_seen := false
	for _i in 120:
		await physics_frame
		if player.global_position.y < 0.9 and not roll_seen:
			Input.action_press("crouch")
		if int(motor.state) == int(motor.S.ROLL):
			roll_seen = true
			break
		if player.is_on_floor():
			break
	Input.action_release("crouch")
	_note("кувырок: state=%d y=%.2f" % [int(motor.state), player.global_position.y])
	_check(roll_seen, "кувырок не сработал при падении с 4 м")
	await _frames(80)

	# --- 8. Жёсткое приземление с 11 м без кувырка (порог мегаструктуры — 9 м)
	await _place(player, Vector3(16.0, 11.4, 20.0), 0.0)
	var hard := false
	for _i in 220:
		await physics_frame
		if int(motor.state) == int(motor.S.HARD_LANDING):
			hard = true
			break
	_note("жёсткая посадка: state=%d" % int(motor.state))
	_check(hard, "нет жёсткого приземления с 11 м")
	# Камера из faith-runner должна получить импульс от события жёсткой посадки.
	var fx = player.get("camera_fx")
	_check(fx != null, "camera_fx не создан")
	if fx != null:
		_note("камера: trauma=%.2f dip_vel=%.2f roll=%.3f" % [fx.trauma, fx.dip_velocity, fx.current_roll])
		_check(fx.trauma > 0.3 or fx.dip_velocity < -1.0, "камера не среагировала на жёсткую посадку")
	# Контроль: падение с 5 м не должно парализовать (порог поднят под мегаструктуру).
	await _place(player, Vector3(16.0, 5.4, 20.0), 0.0)
	await _frames(120)
	_note("падение 5 м: state=%d" % int(motor.state))
	_check(int(motor.state) != int(motor.S.HARD_LANDING), "падение с 5 м парализует игрока")

	world.queue_free()
	await _frames(4)
	_finish()


func _finish() -> void:
	_release_all()
	if _fails.is_empty():
		print("PARKOUR PASS")
		quit(0)
	else:
		print("PARKOUR FAIL (%d) " % _fails.size(), "; ".join(_fails.slice(0, 20)))
		quit(1)
