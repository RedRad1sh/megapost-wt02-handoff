class_name ParkourMotor
extends RefCounted
## ParkourMotor — ядро паркура из faith-runner (crates/faith_move) для курьера MegaPost.
## Механики 1, 2, 7, 8 + дирижёр состояний; стены/вольты/уступы — в ParkourWalls.gd.
##
## 1. Кривая спринта и инерция (TdPawn.SpeedCurve_LightWeapon): 4.0 -> 5.2 -> 6.5 -> 7.2 м/с
## 2. Боковой рывок (TdMove_DodgeJump): 30% скорости + 6 м/с вбок + 3 м/с вверх, кулдаун 0.3 с
## 7. Скоростной подкат и поджатие ног (TdMove_Slide / Jump Coil)
## 8. Приземления и кувырок по таймингу (TdMove_Landing / CanSkillRoll)
##
## Все числа — из FaithTuning; тело (CharacterBody3D) и его коллайдер передаёт курьер.

enum S { GROUND, AIR, DODGE, SLIDE, WALLRUN, WALLCLIMB, LEDGE_HANG, LEDGE_PULLUP, VAULT, ROLL, HARD_LANDING, LEDGE_DESCEND, LEDGE_LEAP }

var body: CharacterBody3D
var tuning: FaithTuning
var walls: ParkourWalls
var coach_ride := preload("res://player/parkour/CoachRide.gd").new()

var state: S = S.GROUND
var prev_state: S = S.GROUND

var yaw_rad: float = 0.0
var pitch_rad: float = 0.0

var sprint_timer: float = 0.0
var sprint_energy: float = 0.0
var was_jump_grounded: bool = false
var dodge_cooldown: float = 0.0
var dodge_sign: float = 0.0

var slide_dir: Vector3 = Vector3.FORWARD
var slide_elapsed: float = 0.0
var is_coiling: bool = false
var crouch_from_slide: bool = false
## Обычный присед на земле: выставляет курьер через _update_crouch (нужен _can_stand).
var crouch_walk: bool = false
var _crouch_was_held := false

var air_peak_y: float = 0.0
var last_roll_press: float = -10.0
var last_valid_roll_input: float = -10.0
var roll_elapsed: float = 0.0
var roll_dir: Vector3 = Vector3.FORWARD
var hard_landing_elapsed: float = 0.0
var clock: float = 0.0
## Остаток времени «сцепления» после касания: земля тормозит сильнее, чтобы не ехать.
var landing_brake_left: float = 0.0

var turn_180_active: bool = false
var turn_180_elapsed: float = 0.0
var turn_180_duration: float = 0.2
var turn_180_start_yaw: float = 0.0

var cap: CapsuleShape3D
var cap_height: float = 1.80
var cap_bottom: float = 0.0
## Последний применённый yaw: внешняя установка rotation.y (капчеры/тесты) перебивает мотор.
var _applied_yaw: float = 0.0
## Последний применённый pitch: внешняя установка camera.rotation.x (капчеры) перебивает мотор.
var _applied_pitch: float = 0.0
## Высота глаз: ведётся отдельно от капсулы и сглаженно, иначе вставание после
## подката/кувырка даёт скачок камеры вверх на 3 см за кадр.
var eye_height: float = 1.70

const STAND_KEY := "jump"
const CROUCH_KEY := "crouch"
const SPRINT_KEY := "sprint"
const TURN_KEY := "parkour_turn_180"
## Предельная скорость вертикального хода глаз (м/с): вставание из подката/кувырка
## должно читаться как подъём, а не как телепорт камеры.
const MAX_EYE_SPEED := 1.1


func _init(character: CharacterBody3D, t: FaithTuning, capsule: CapsuleShape3D) -> void:
	body = character
	tuning = t if t != null else FaithTuning.new()
	cap = capsule
	# Высоту стоя берём у самой капсулы проекта, чтобы коллайдер не менял габарит на старте.
	if cap != null and cap.height > 0.1:
		cap_height = cap.height
		tuning.standing_height = cap.height
	else:
		cap_height = tuning.standing_height
	walls = ParkourWalls.new(self)
	_ensure_actions()


func start() -> void:
	air_peak_y = body.global_position.y
	cap_height = tuning.standing_height
	eye_height = cap_height - 0.15
	_applied_yaw = yaw_rad
	_applied_pitch = pitch_rad


func reset_after_warp() -> void:
	coach_ride.reset()
	# Только следующий move_and_slide может подтвердить опору в новой точке.
	turn_180_active = false
	turn_180_elapsed = 0.0
	_crouch_was_held = Input.is_action_pressed(CROUCH_KEY)
	_slide_jump_buffer_left = 0.0
	landing_brake_left = 0.0
	dodge_cooldown = 0.0
	was_jump_grounded = false
	is_coiling = false
	crouch_from_slide = false
	sprint_timer = 0.0
	sprint_energy = 0.0
	last_roll_press = -10.0
	last_valid_roll_input = -10.0
	roll_elapsed = 0.0
	slide_elapsed = 0.0
	hard_landing_elapsed = 0.0
	walls.m = null
	walls = ParkourWalls.new(self)
	setState(S.AIR)
	air_peak_y = body.global_position.y
	yaw_rad = body.global_rotation.y
	var cam := body.get("camera") as Camera3D
	if cam != null:
		pitch_rad = cam.rotation.x
	eye_height = cap_bottom + cap_height - 0.15
	_apply_orientation()


# ------------------------------------------------------------------ helpers

func fwd() -> Vector3:
	return Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))


func right() -> Vector3:
	return Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))


func hvel() -> Vector3:
	var v: Vector3 = body.velocity
	return Vector3(v.x, 0.0, v.z)


func hspeed() -> float:
	var v: Vector3 = body.velocity
	return Vector2(v.x, v.z).length()


func yaw() -> float:
	return yaw_rad


func set_yaw(v: float) -> void:
	yaw_rad = v


func move() -> void:
	air_peak_y += coach_ride.move(body)


func ev(event_name: StringName, payload: Dictionary) -> void:
	body.call("on_parkour_event", event_name, payload)


func setState(next_state: S) -> void:
	if state == next_state:
		return
	prev_state = state
	if next_state != S.AIR:
		is_coiling = false
	state = next_state
	body.call("on_parkour_state_changed", prev_state, next_state)


func raycast(from: Vector3, to: Vector3) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, body.collision_mask, [body.get_rid()])
	return space.intersect_ray(q)


func set_sprint_from_speed(spd: float) -> void:
	sprint_timer = tuning.time_from_sprint_speed(spd)
	sprint_energy = clampf((spd - tuning.speed_jog) / (tuning.speed_sprint - tuning.speed_jog), 0.0, 1.0)


func turn_180_running() -> bool:
	return turn_180_active


## Только применение позы и капсулы — для ветвей, где движением управляет не мотор
## (лестница, граппл): иначе взгляд замирает, пока курьер лезет.
func apply_only(delta: float) -> void:
	_crouch_was_held = Input.is_action_pressed(CROUCH_KEY)
	var ext_yaw: float = body.global_rotation.y
	if not turn_180_active and absf(wrapf(ext_yaw - _applied_yaw, -PI, PI)) > 0.002:
		yaw_rad = ext_yaw
	_update_capsule(delta)
	_apply_orientation()


func crouch_pressed_now() -> bool:
	# Событие может прийти между двумя физическими тиками, в том числе от геймпада.
	return not _crouch_was_held and (Input.is_action_just_pressed(CROUCH_KEY) or Input.is_action_pressed(CROUCH_KEY))


func is_low_profile() -> bool:
	return state == S.SLIDE or state == S.ROLL


# ------------------------------------------------------------------ look

func add_look(d_yaw: float, d_pitch: float) -> void:
	if state == S.HARD_LANDING or turn_180_active:
		return
	# Резкий рывок мыши на спринте гасит накопленную скорость (locomotion.rs turn damping)
	if state == S.GROUND and sprint_energy > 0.1 and absf(d_yaw) > 0.03:
		var damped: float = maxf(tuning.speed_jog, hspeed() - absf(d_yaw) * tuning.turn_damping_factor * 4.0)
		sprint_timer = tuning.time_from_sprint_speed(damped)
	yaw_rad += d_yaw
	var lo: float = deg_to_rad(-85.0)
	# A hanging courier can check a foothold or the landing below. This only
	# widens the player's own mouse look; grabbing never moves the view for them.
	if state in [S.LEDGE_HANG, S.LEDGE_DESCEND, S.LEDGE_LEAP]:
		lo = deg_to_rad(-76.0)
	pitch_rad = clampf(pitch_rad + d_pitch, lo, deg_to_rad(85.0))


## Крен и посадка камеры от состояния. Возвращает true, если курьеру можно
## применять свой head bob (только GROUND), иначе позвоночник ведёт мотор.
func camera_mode() -> S:
	return state


# ------------------------------------------------------------------ main tick

# Слайд-буфер прыжка: одиночное нажатие в S.SLIDE переносится в первый кадр S.GROUND.
# Обнуляется во всех прочих состояниях, при расходе и при истечении времени.
var _slide_jump_buffer_left: float = 0.0

func tick(delta: float) -> void:
	clock += delta
	dodge_cooldown = maxf(0.0, dodge_cooldown - delta)

	# Внешняя установка rotation.y (капчеры, тесты, скриптовые маршруты) должна побеждать мотор.
	var ext_yaw: float = body.global_rotation.y
	if not turn_180_active and absf(wrapf(ext_yaw - _applied_yaw, -PI, PI)) > 0.002:
		yaw_rad = ext_yaw
	# То же для наклона камеры: сценарии съёмки задают camera.rotation.x напрямую.
	var cam: Node = body.get("camera")
	if cam is Camera3D and state != S.ROLL:
		var ext_pitch: float = (cam as Camera3D).rotation.x
		if absf(ext_pitch - _applied_pitch) > 0.002:
			pitch_rad = clampf(ext_pitch, deg_to_rad(-85.0), deg_to_rad(85.0))

	var mi: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var f_in: float = -mi.y
	var s_in: float = mi.x
	var jump_hit: bool = Input.is_action_just_pressed(STAND_KEY)
	var jump_held: bool = Input.is_action_pressed(STAND_KEY)
	var crouch_hit := crouch_pressed_now()
	var crouch_held: bool = Input.is_action_pressed(CROUCH_KEY)
	_crouch_was_held = crouch_held
	var turn_hit: bool = Input.is_action_just_pressed(TURN_KEY)

	# Тайминг кувырка: нажатие приседа в воздухе, не чаще 0.6 с (CanSkillRoll)
	if crouch_hit and not body.is_on_floor():
		if (clock - last_roll_press) >= tuning.roll_anti_mash_cooldown:
			last_valid_roll_input = clock
		last_roll_press = clock

	_update_turn_180(delta)

	# --- слайд-буфер прыжка ---------------------------------------------------
	# Захват: только отдельный тап (is_action_just_pressed уже исключает удержание)
	# и только пока мы фактически в подкате. На GROUND окно живёт и спокойно тикает.
	# На любом другом состоянии — жёсткий сброс, старый ввод не должен выстрелить позже.
	if tuning.slide_jump_buffer_time > 0.0:
		if state == S.SLIDE and jump_hit:
			_slide_jump_buffer_left = tuning.slide_jump_buffer_time
		elif state == S.SLIDE or state == S.GROUND:
			_slide_jump_buffer_left = maxf(0.0, _slide_jump_buffer_left - delta)
		else:
			_slide_jump_buffer_left = 0.0
	else:
		_slide_jump_buffer_left = 0.0

	# Расход: один раз, на реальной опоре и только если стоячая капсула проходит
	# по потолку (под рукавом _can_stand вернёт false — ждём, не выталкиваем тело).
	if state == S.GROUND and not jump_hit and _slide_jump_buffer_left > 0.0 \
			and body.is_on_floor() \
			and body.has_method(&"can_stand") and bool(body.call(&"can_stand")):
		jump_hit = true
		_slide_jump_buffer_left = 0.0
	# --------------------------------------------------------------------------

	match state:
		S.GROUND: _tick_ground(delta, f_in, s_in, jump_hit, crouch_hit, crouch_held, turn_hit)
		S.AIR: _tick_air(delta, f_in, s_in, jump_hit, jump_held, crouch_held, turn_hit)
		S.DODGE: _tick_dodge(delta)
		S.SLIDE: _tick_slide(delta, f_in, s_in, crouch_held)
		S.VAULT: walls.tick_vault(delta)
		S.ROLL: _tick_roll(delta)
		S.HARD_LANDING: _tick_hard_landing(delta)
		S.WALLRUN: walls.tick_wallrun(delta, f_in, s_in, jump_hit, turn_hit)
		S.WALLCLIMB: walls.tick_wallclimb(delta, f_in, s_in, jump_hit, turn_hit)
		S.LEDGE_HANG: walls.tick_ledge_hang(delta, f_in, s_in, jump_hit, crouch_hit, turn_hit)
		S.LEDGE_PULLUP: walls.tick_ledge_pullup(delta, f_in, crouch_hit)
		S.LEDGE_DESCEND: walls.tick_ledge_descend(delta, crouch_hit)
		S.LEDGE_LEAP: walls.tick_ledge_leap(delta, crouch_hit)

	_update_capsule(delta)
	_apply_orientation()


# ------------------------------------------------------------------ 1. GROUND

func _tick_ground(delta: float, f_in: float, s_in: float, jump_hit: bool, crouch_hit: bool, crouch_held: bool, turn_hit: bool) -> void:
	walls.chain = 0
	walls.last_wall_normal = Vector3.ZERO
	is_coiling = false
	if not crouch_held:
		crouch_from_slide = false

	if not body.is_on_floor():
		air_peak_y = body.global_position.y
		setState(S.AIR)
		_tick_air(delta, f_in, s_in, jump_hit, Input.is_action_pressed(STAND_KEY), crouch_held, turn_hit)
		return

	if turn_hit and not turn_180_active:
		begin_180_turn(tuning.turn_180_run_duration if hspeed() > 1.5 else tuning.turn_180_stand_duration)

	# Сцепление после приземления: лишний накат гасится, а не переносится дальше.
	var braking_extra: float = 0.0
	if landing_brake_left > 0.0:
		landing_brake_left = maxf(0.0, landing_brake_left - delta)
		# Квадратичное затухание: в момент касания торможение максимально, к концу окна
		# падает почти до нуля — накат тянется и мягко сходит, а не обрывается.
		var k: float = landing_brake_left / maxf(0.01, tuning.landing_brake_time)
		braking_extra = tuning.landing_brake_decel * k * k

	var wish: Vector3 = fwd() * f_in + right() * s_in
	if wish.length() > 1.0:
		wish = wish.normalized()

	var hv: Vector3 = hvel()
	var sprint_held: bool = Input.is_action_pressed(SPRINT_KEY)
	var walk_limit: float = _speed_limit()

	if sprint_held and not crouch_walk and walk_limit > tuning.speed_jog and f_in > 0.5 and absf(s_in) < 0.7:
		sprint_timer = minf(7.0, maxf(0.4, sprint_timer) + delta)
		var target: float = minf(tuning.sample_sprint_speed_curve(sprint_timer), walk_limit)
		hv = hv.move_toward(wish.normalized() * target, 18.0 * delta)
	elif wish.length_squared() > 0.01:
		# Стрейф или бег назад сливают накопленный спринт к базовой скорости
		var base: float = minf(_base_walk_speed(), walk_limit)
		var drained: float = base
		if sprint_timer > 0.0:
			drained = clampf(maxf(base, hspeed() - tuning.sprint_drain_rate * delta), base, walk_limit)
			sprint_timer = tuning.time_from_sprint_speed(drained) if drained > tuning.speed_jog else 0.0
			hv = hv.move_toward(wish.normalized() * drained, 14.0 * delta)
		else:
			hv = hv.move_toward(wish.normalized() * drained, 22.0 * delta)
	else:
		hv = hv.move_toward(Vector3.ZERO, (tuning.braking_deceleration + braking_extra) * delta)
		sprint_timer = tuning.time_from_sprint_speed(hspeed()) if hspeed() > tuning.speed_jog else 0.0

	# Накат остаётся и при зажатом вперёд, но гасится: скорость не возвращается
	# к полной сразу, поэтому приземление читается как приземление.
	# Пол по базовой скорости — только если игрок действительно бежит дальше;
	# без ввода накат обязан дойти до нуля, иначе персонаж «едет» сам.
	if braking_extra > 0.0 and wish.length_squared() > 0.01 and hspeed() > tuning.speed_jog:
		# Срезаем только лишнюю скорость, сохраняя уже рассчитанные торможение и поворот.
		var keep: float = maxf(tuning.speed_jog, hspeed() - braking_extra * delta)
		hv = hv.limit_length(keep)

	body.velocity.x = hv.x
	body.velocity.z = hv.z
	body.velocity.y = -0.5
	sprint_energy = clampf((hspeed() - tuning.speed_jog) / (tuning.speed_sprint - tuning.speed_jog), 0.0, 1.0)

	# Подкат: присед на ходу вдоль взгляда >= 3.5 м/с (TdMove_Slide)
	if crouch_hit and not crouch_walk and hvel().dot(fwd()) >= tuning.slide_min_speed:
		_start_slide(fwd(), hspeed())
		return

	if jump_hit:
		# Back + jump at a genuine rear lip lowers into a hang; elsewhere it still jumps.
		if f_in < -0.55 and absf(s_in) < 0.45 and walls.try_descend_from_deck():
			return
		# 1. Боковой рывок при полном боковом инпуте (TdMove_DodgeJump)
		if absf(s_in) >= tuning.dodge_input_threshold and dodge_cooldown <= 0.0:
			start_dodge(signf(s_in), hv)
			return
		# 2. Контекстный вольт/шаг перед собой
		if f_in > 0.2 and walls.try_vault_or_step(true):
			return
		# 3. Обычный прыжок: 6.3 м/с вверх + 1.0 м/с вперёд
		body.velocity.y = tuning.jump_velocity
		if f_in > 0.1:
			var jh: Vector3 = hv + fwd() * tuning.jump_forward_boost
			var cap_spd: float = maxf(hv.length() + tuning.jump_forward_boost, tuning.speed_sprint)
			if jh.length() > cap_spd:
				jh = jh.normalized() * cap_spd
			body.velocity.x = jh.x
			body.velocity.z = jh.z
		was_jump_grounded = true
		air_peak_y = body.global_position.y
		ev(&"jump", {"speed": hspeed()})
		setState(S.AIR)
		move()
		return

	if f_in > 0.5 and walls.try_auto_step():
		return

	move()
	if not body.is_on_floor():
		air_peak_y = body.global_position.y
		setState(S.AIR)


func _base_walk_speed() -> float:
	if body.has_method("normal_walk_speed"):
		return float(body.call("normal_walk_speed"))
	return tuning.speed_jog


## Верхний предел горизонтальной скорости на земле: присед важнее хромоты после падения.
func _speed_limit() -> float:
	if crouch_walk:
		return minf(tuning.crouch_move_speed, _base_walk_speed())
	if body.has_method("walk_speed"):
		return float(body.call("walk_speed"))
	return tuning.speed_sprint if Input.is_action_pressed(SPRINT_KEY) else _base_walk_speed()


# ------------------------------------------------------------------ 2. DODGE

func start_dodge(side_sign: float, prev_h_vel: Vector3, speed_limit: float = INF) -> void:
	dodge_sign = side_sign
	var new_h: Vector3 = prev_h_vel * tuning.dodge_keep_speed_ratio + right() * side_sign * tuning.dodge_side_speed
	new_h = new_h.limit_length(speed_limit)
	body.velocity = Vector3(new_h.x, tuning.dodge_up_speed, new_h.z)
	set_sprint_from_speed(new_h.length())
	was_jump_grounded = false
	air_peak_y = body.global_position.y
	ev(&"dodge", {"side": side_sign, "speed": new_h.length()})
	setState(S.DODGE)
	move()


func _tick_dodge(delta: float) -> void:
	body.velocity.y -= tuning.gravity * delta
	air_peak_y = maxf(air_peak_y, body.global_position.y)
	move()
	if body.is_on_floor():
		dodge_cooldown = tuning.dodge_cooldown
		_handle_touchdown(false)
		return
	if body.velocity.y < tuning.dodge_end_fall_speed:
		dodge_cooldown = tuning.dodge_cooldown
		setState(S.AIR)


# ------------------------------------------------------------------ AIR

func _tick_air(delta: float, f_in: float, s_in: float, jump_hit: bool, jump_held: bool, crouch_held: bool, turn_hit: bool) -> void:
	body.velocity.y -= tuning.gravity * delta
	air_peak_y = maxf(air_peak_y, body.global_position.y)

	if turn_hit and not turn_180_active and hvel().dot(fwd()) > 0.5:
		begin_180_turn(tuning.turn_180_air_duration)

	# Поджатие ног в прыжке: только после прыжка с движением вперёд (Coil)
	is_coiling = crouch_held and was_jump_grounded and not crouch_from_slide and hvel().dot(fwd()) > 1.0
	if not crouch_held:
		crouch_from_slide = false

	var wish: Vector3 = fwd() * f_in + right() * s_in
	if wish.length_squared() > 0.01:
		wish = wish.normalized()
		body.velocity.x += wish.x * tuning.air_control_accel * delta
		body.velocity.z += wish.z * tuning.air_control_accel * delta

	if f_in > 0.2 or jump_held or jump_hit:
		if f_in > 0.2 and walls.try_vault_or_step(body.velocity.y > 0.0):
			return
		if walls.try_grab_ledge():
			return
		if (jump_hit or jump_held) and f_in > 0.2:
			if walls.try_start_wallrun_or_climb(f_in, s_in):
				return

	move()
	if body.is_on_floor():
		is_coiling = false
		_handle_touchdown(was_jump_grounded)


# ------------------------------------------------------------------ 7. SLIDE

func _start_slide(initial_dir: Vector3, start_speed: float) -> void:
	slide_dir = initial_dir.normalized()
	slide_elapsed = 0.0
	crouch_from_slide = true
	body.velocity = Vector3(slide_dir.x * start_speed, body.velocity.y, slide_dir.z * start_speed)
	ev(&"slide_start", {"speed": start_speed})
	setState(S.SLIDE)
	# В первый тик подката игрок продолжает ехать, а не пропускает движение.
	move()


func _tick_slide(delta: float, f_in: float, s_in: float, crouch_held: bool) -> void:
	slide_elapsed += delta
	if not body.is_on_floor():
		air_peak_y = body.global_position.y
		setState(S.AIR)
		return

	# Тело подруливает к взгляду на 0.2 * угол/с, A/D добавляют 11°/с, обзор ±55°
	var slide_yaw: float = atan2(-slide_dir.x, -slide_dir.z)
	var max_look: float = deg_to_rad(tuning.slide_max_look_angle_deg)
	var diff: float = clampf(wrapf(yaw_rad - slide_yaw, -PI, PI), -max_look, max_look)
	yaw_rad = slide_yaw + diff
	slide_yaw += diff * tuning.slide_view_steer_rate * delta - deg_to_rad(tuning.slide_key_steer_deg_per_sec) * s_in * delta
	slide_dir = Vector3(-sin(slide_yaw), 0.0, -cos(slide_yaw)).normalized()

	var spd: float = maxf(0.0, hspeed() - tuning.ground_friction * tuning.slide_friction_multiplier * 3.6 * delta)
	body.velocity = Vector3(slide_dir.x * spd, -0.5, slide_dir.z * spd)
	move()

	if not body.is_on_floor():
		air_peak_y = body.global_position.y
		setState(S.AIR)
		return
	var release: bool = (not crouch_held) and (slide_elapsed >= tuning.slide_min_duration)
	if spd < tuning.slide_end_speed or f_in < -0.4 or release:
		body.velocity.x *= tuning.slide_exit_speed_multiplier
		body.velocity.z *= tuning.slide_exit_speed_multiplier
		set_sprint_from_speed(hspeed())
		setState(S.GROUND)


# ------------------------------------------------------------------ 8. LANDINGS

func _handle_touchdown(from_normal_jump: bool) -> void:
	var drop: float = maxf(0.0, air_peak_y - body.global_position.y)
	was_jump_grounded = false

	# Кувырок: присед нажат не позже 0.2 с до касания или удерживается в момент касания.
	# Без второго условия долгое падение не погасить: нажатие в начале полёта истекает
	# раньше земли, и вместо кувырка срабатывает жёсткая посадка.
	var timed: bool = (clock - last_valid_roll_input) <= tuning.roll_input_window
	if not timed and Input.is_action_pressed(CROUCH_KEY):
		timed = true
	if drop >= tuning.roll_min_drop_height and timed:
		_start_roll()
		return

	if drop >= tuning.hard_landing_drop_height:
		body.velocity = Vector3.ZERO
		sprint_timer = 0.0
		sprint_energy = 0.0
		hard_landing_elapsed = 0.0
		ev(&"hard_landing", {"drop_height": drop})
		setState(S.HARD_LANDING)
		return

	# Приземление после обычного прыжка съедает 1.65 м/с (TdMove_Landing)
	if from_normal_jump:
		var hv: Vector3 = hvel()
		var spd: float = hv.length()
		if spd > 0.01:
			var ns: float = maxf(0.0, spd - tuning.jump_landing_speed_loss - drop * tuning.landing_speed_loss_per_meter)
			hv = hv.normalized() * ns
			body.velocity.x = hv.x
			body.velocity.z = hv.z
			sprint_timer = tuning.time_from_sprint_speed(ns) if ns > tuning.speed_jog else 0.0

	# Сцепление включается на любом приземлении с высоты: иначе после прыжка несёт.
	if drop > 0.6:
		landing_brake_left = tuning.landing_brake_time

	var amount: float = clampf(remap(drop, 0.5, tuning.hard_landing_drop_height, 0.2, 1.0), 0.2, 1.0)
	ev(&"landing", {"drop_height": drop, "amount": amount})
	body.call("on_landed", drop)
	setState(S.GROUND)


func _start_roll() -> void:
	roll_elapsed = 0.0
	var hv: Vector3 = hvel()
	roll_dir = hv.normalized() if hv.length() > 0.5 else fwd()
	last_valid_roll_input = -10.0
	# Кувырок гасит падение целиком: следующий отрыв от земли не должен
	# пересчитывать высоту от начала прошлого падения.
	air_peak_y = body.global_position.y
	ev(&"skill_roll", {})
	setState(S.ROLL)


func _tick_roll(delta: float) -> void:
	roll_elapsed += delta
	var spd: float = maxf(hspeed(), tuning.roll_forward_speed)
	# Скатились с края во время кувырка — продолжаем вращение, но падаем с обычной гравитацией.
	var vy := -0.5 if body.is_on_floor() else body.velocity.y - tuning.gravity * delta
	body.velocity = Vector3(roll_dir.x * spd, vy, roll_dir.z * spd)
	move()
	if body.is_on_floor():
		air_peak_y = body.global_position.y
	if roll_elapsed >= tuning.roll_duration:
		set_sprint_from_speed(hspeed())
		setState(S.GROUND if body.is_on_floor() else S.AIR)


func _tick_hard_landing(delta: float) -> void:
	hard_landing_elapsed += delta
	body.velocity = Vector3.DOWN * 0.5
	move()
	if not body.is_on_floor():
		air_peak_y = body.global_position.y
		setState(S.AIR)
	elif hard_landing_elapsed >= tuning.hard_landing_duration:
		setState(S.GROUND)


# ------------------------------------------------------------------ 180 turn

func begin_180_turn(dur: float) -> void:
	turn_180_active = true
	turn_180_elapsed = 0.0
	turn_180_duration = maxf(0.1, dur)
	turn_180_start_yaw = yaw_rad
	ev(&"turn_180", {"duration": dur})


func _update_turn_180(delta: float) -> void:
	if not turn_180_active:
		return
	turn_180_elapsed += delta
	var k: float = clampf(turn_180_elapsed / turn_180_duration, 0.0, 1.0)
	# Все развороты в faith-runner идут вправо
	yaw_rad = turn_180_start_yaw - PI * k
	if k >= 1.0:
		turn_180_active = false


# ------------------------------------------------------------------ capsule

func _update_capsule(delta: float) -> void:
	var target_h: float = tuning.standing_height
	var target_bottom: float = 0.0
	if is_low_profile():
		target_h = tuning.crouch_slide_height
	elif crouch_walk:
		target_h = tuning.crouch_height
	elif is_coiling:
		# Coil поднимает низ капсулы на 0.60 м, чтобы пролететь над перилами
		target_h = tuning.standing_height - tuning.air_coil_leg_tuck
		target_bottom = tuning.air_coil_leg_tuck

	cap_height = lerpf(cap_height, target_h, minf(1.0, delta * 18.0))
	cap_bottom = lerpf(cap_bottom, target_bottom, minf(1.0, delta * 18.0))
	if cap != null:
		cap.height = cap_height
		if body.has_method("apply_capsule"):
			body.call("apply_capsule", cap_bottom + cap_height * 0.5)


## Мгновенно выставить капсулу (присед по Ctrl идёт без плавного сжатия, как раньше).
func snap_capsule(height: float, bottom: float) -> void:
	cap_height = height
	cap_bottom = bottom
	if cap != null:
		cap.height = height
	if body.has_method("apply_capsule"):
		body.call("apply_capsule", bottom + height * 0.5)


func _apply_orientation() -> void:
	var target_eye: float = cap_bottom + cap_height - 0.15
	if absf(target_eye - eye_height) > 0.0005:
		# Вертикальный ход глаз ограничен по скорости: рост капсулы не должен дёргать камеру.
		eye_height = move_toward(eye_height, target_eye, MAX_EYE_SPEED * body.get_physics_process_delta_time())
	if body.has_method("apply_parkour_orientation"):
		body.call("apply_parkour_orientation", yaw_rad, pitch_rad, eye_height)
	_applied_yaw = yaw_rad
	_applied_pitch = pitch_rad


func _ensure_actions() -> void:
	var defaults := {
		"move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D,
		"jump": KEY_SPACE, "crouch": KEY_CTRL, "sprint": KEY_SHIFT, TURN_KEY: KEY_Q
	}
	for action_name in defaults.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		var has_event := false
		for e in InputMap.action_get_events(action_name):
			if e is InputEventKey:
				has_event = true
				break
		if not has_event:
			var evk := InputEventKey.new()
			evk.physical_keycode = defaults[action_name]
			InputMap.action_add_event(action_name, evk)
