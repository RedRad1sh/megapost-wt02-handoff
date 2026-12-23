class_name ParkourMotor
extends RefCounted
## ParkourMotor — ядро паркура из faith-runner (crates/faith_move) для курьера MegaPost.
## Механики 1, 2, 7, 8 + дирижёр состояний; стены/вольты/уступы — в ParkourWalls.gd.
##
## 1. Кривая спринта и инерция (TdPawn.SpeedCurve_LightWeapon): 4.0 -> 5.5 -> 6.6 -> 7.2 м/с
## 2. Боковой рывок (TdMove_DodgeJump): 30% скорости + 6 м/с вбок + 3 м/с вверх, кулдаун 0.3 с
## 7. Скоростной подкат и поджатие ног (TdMove_Slide / Jump Coil)
## 8. Приземления и кувырок по таймингу (TdMove_Landing / CanSkillRoll)
##
## Все числа — из FaithTuning; тело (CharacterBody3D) и его коллайдер передаёт курьер.

enum S { GROUND, AIR, DODGE, SLIDE, WALLRUN, WALLCLIMB, LEDGE_HANG, LEDGE_PULLUP, VAULT, ROLL, HARD_LANDING, LEDGE_DESCEND, LEDGE_LEAP }

var body: CharacterBody3D
var tuning: FaithTuning
var walls: ParkourWalls
var wall_jumps := preload("res://player/parkour/WallJumpChain.gd").new()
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
var _slide_rise := false
var is_coiling: bool = false
var crouch_from_slide: bool = false
## Обычный присед на земле: выставляет курьер через _update_crouch (нужен _can_stand).
var crouch_walk: bool = false
var _crouch_was_held := false
var _edge_left := 0.0
var _jump_left := 0.0
var _slide_jump_buffer_left := 0.0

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
	wall_jumps.reset()
	# Только следующий move_and_slide может подтвердить опору в новой точке.
	turn_180_active = false
	turn_180_elapsed = 0.0
	_crouch_was_held = Input.is_action_pressed(CROUCH_KEY)
	_clear_jump_windows()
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
	_slide_rise = state == S.SLIDE and next_state in [S.GROUND, S.AIR]
	if next_state != S.AIR:
		wall_jumps.reset()
		is_coiling = false
	if next_state != S.GROUND or state not in [S.AIR, S.SLIDE]:
		_clear_jump_windows()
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
	wall_jumps.reset()
	_clear_jump_windows()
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

func _clear_jump_windows() -> void:
	_edge_left = 0.0
	_jump_left = 0.0
	_slide_jump_buffer_left = 0.0


func _leave_edge() -> void:
	air_peak_y = body.global_position.y
	setState(S.AIR)
	_edge_left = tuning.edge_grace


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

	# Only an actual walk-off creates grace. An intentional jump, wall kick,
	# warp or vault never grants a second takeoff.
	_edge_left = maxf(0.0, _edge_left - delta)
	_jump_left = maxf(0.0, _jump_left - delta)
	_slide_jump_buffer_left = maxf(0.0, _slide_jump_buffer_left - delta)
	if state == S.AIR and jump_hit and body.velocity.y < 0.0:
		_jump_left = tuning.landing_jump_buffer
	if state == S.SLIDE and jump_hit:
		_slide_jump_buffer_left = tuning.slide_jump_buffer_time
	if state == S.GROUND and body.is_on_floor():
		if _jump_left > 0.0 or (_slide_jump_buffer_left > 0.0 and not crouch_walk):
			jump_hit = true
		_jump_left = 0.0
		if jump_hit: _slide_jump_buffer_left = 0.0

	# Holding the approach jump and tapping turn is also a deliberate wall kick.
	var wall_jump := jump_hit or (turn_hit and jump_held)
	match state:
		S.GROUND: _tick_ground(delta, f_in, s_in, jump_hit, crouch_hit, crouch_held, turn_hit)
		S.AIR: _tick_air(delta, f_in, s_in, jump_hit, jump_held, crouch_held, turn_hit)
		S.DODGE: _tick_dodge(delta)
		S.SLIDE:
			# Forward is not a steering input. Holding W must not weaken A/D.
			_tick_slide(delta, f_in, Input.get_axis("move_left", "move_right"), crouch_held, jump_hit)
		S.VAULT: walls.tick_vault(delta)
		S.ROLL: _tick_roll(delta)
		S.HARD_LANDING: _tick_hard_landing(delta)
		S.WALLRUN: walls.tick_wallrun(delta, f_in, s_in, wall_jump, turn_hit)
		S.WALLCLIMB: walls.tick_wallclimb(delta, f_in, s_in, wall_jump, turn_hit)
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

	var hv := hvel()
	var limit := _speed_limit()
	var sprint := Input.is_action_pressed(SPRINT_KEY) and not crouch_walk and limit > tuning.speed_jog and f_in > 0.5
	if crouch_hit and can_slide():
		_start_slide()
		move()
		return
	if wish.length_squared() > 0.01:
		var target := minf(_base_walk_speed(), limit)
		if sprint:
			sprint_timer = minf(tuning.SPRINT_TIME, sprint_timer + delta)
			target = minf(tuning.sample_sprint_speed_curve(sprint_timer), limit)
		# Turning costs actual momentum, independent of mouse polling rate.
		var turn := 1.0 - clampf(hv.normalized().dot(wish), 0.0, 1.0)
		var accel := lerpf(tuning.ground_accel, tuning.turn_accel, turn) if hv.length_squared() > 1.0 else tuning.ground_accel
		hv = hv.move_toward(wish.normalized() * target, accel * delta)
	else:
		hv = hv.move_toward(Vector3.ZERO, (tuning.braking_deceleration + braking_extra) * delta)
	if not sprint:
		sprint_timer = tuning.time_from_sprint_speed(hv.length())

	body.velocity.x = hv.x
	body.velocity.z = hv.z
	body.velocity.y = -0.5
	sprint_energy = clampf((hspeed() - tuning.speed_jog) / (tuning.speed_sprint - tuning.speed_jog), 0.0, 1.0)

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
		_takeoff(wish)
		return

	if f_in > 0.5 and walls.try_auto_step():
		return

	move()
	if not body.is_on_floor():
		_leave_edge()


func _takeoff(wish: Vector3) -> void:
	var hv := hvel()
	if wish.dot(fwd()) > 0.1:
		# Cap only voluntary boost. A moving support can supply a larger velocity.
		var limit := maxf(hv.length(), tuning.speed_sprint + tuning.jump_forward_boost)
		hv = (hv + wish.normalized() * tuning.jump_forward_boost).limit_length(limit)
	body.velocity = hv + Vector3.UP * tuning.jump_velocity
	was_jump_grounded = true
	landing_brake_left = 0.0
	air_peak_y = body.global_position.y
	_clear_jump_windows()
	ev(&"jump", {"speed": hspeed()})
	setState(S.AIR)
	move()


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

	if wall_jumps.active and (jump_hit or (turn_hit and jump_held)):
		wall_jumps.request(clock, tuning.wall_jump_buffer)
	if wall_jumps.pending(clock):
		turn_hit = false
	if prev_state == S.WALLRUN and not turn_hit and not turn_180_active:
		walls.finish_side_turn(delta)
	if jump_hit and was_jump_grounded and body.velocity.y > 0.0:
		walls.note_climb_jump()
	if turn_hit and not turn_180_active and hvel().dot(fwd()) > 0.5:
		if not walls.buffer_approach_turn(f_in, jump_hit or jump_held):
			begin_180_turn(tuning.turn_180_air_duration)

	# Поджатие ног в прыжке: только после прыжка с движением вперёд (Coil)
	is_coiling = crouch_held and was_jump_grounded and not crouch_from_slide and hvel().dot(fwd()) > 1.0
	if not crouch_held:
		crouch_from_slide = false

	var wish := fwd() * f_in + right() * s_in
	if jump_hit and _edge_left > 0.0:
		_takeoff(wish)
		return
	if wish.length_squared() > 0.01:
		var hv := hvel()
		var direction := hv.normalized()
		var input := wish.normalized()
		var correction := input * tuning.air_control_accel
		if was_jump_grounded:
			# Strong lateral control without turning strafing into extra thrust.
			var along := maxf(0.0, input.dot(direction))
			correction += (input - direction * along) * (tuning.air_steer_accel - tuning.air_control_accel)
		var cap_speed := maxf(hv.length(), tuning.speed_sprint + tuning.jump_forward_boost + tuning.air_control_accel * 2.0 * tuning.jump_velocity / tuning.gravity)
		hv = (hv + correction * delta).limit_length(cap_speed)
		body.velocity.x = hv.x
		body.velocity.z = hv.z

	if f_in > 0.2 or jump_held or jump_hit:
		if f_in > 0.2 and walls.try_vault_or_step(body.velocity.y > 0.0):
			return
		if walls.try_grab_ledge():
			return
		if f_in > 0.2 and (jump_hit or jump_held or walls.approach_turn_pending()):
			if walls.try_start_wallrun_or_climb(f_in, s_in):
				return

	var incoming := hvel()
	move()
	if body.is_on_floor():
		is_coiling = false
		_handle_touchdown(was_jump_grounded)
	elif wall_jumps.after_move(self, incoming):
		_clear_jump_windows()


# ------------------------------------------------------------------ 7. SLIDE

func can_slide() -> bool:
	return not crouch_walk and hvel().dot(fwd()) >= tuning.slide_min_speed


func _start_slide() -> void:
	# The caller owns movement. A landing has already consumed this physics tick.
	slide_dir = hvel().normalized()
	slide_elapsed = 0.0
	crouch_from_slide = true
	landing_brake_left = 0.0
	body.velocity.y = -0.5
	ev(&"slide_start", {"speed": hspeed()})
	setState(S.SLIDE)
	snap_capsule(tuning.crouch_slide_height, 0.0)


func _tick_slide(delta: float, f_in: float, s_in: float, crouch_held: bool, jump_hit: bool) -> void:
	slide_elapsed += delta
	if not body.is_on_floor():
		_leave_edge()
		_tick_air(delta, f_in, s_in, jump_hit, Input.is_action_pressed(STAND_KEY), crouch_held, false)
		return
	if (jump_hit or _slide_jump_buffer_left > 0.0) and body.can_stand():
		snap_capsule(tuning.standing_height, 0.0)
		_takeoff(slide_dir if f_in > 0.1 else Vector3.ZERO)
		return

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
		_leave_edge()
		return
	var release: bool = (not crouch_held) and (slide_elapsed >= tuning.slide_min_duration)
	if hspeed() < tuning.slide_end_speed or f_in < -0.4 or release:
		body.velocity.x *= tuning.slide_exit_speed_multiplier
		body.velocity.z *= tuning.slide_exit_speed_multiplier
		set_sprint_from_speed(hspeed())
		setState(S.GROUND)


# ------------------------------------------------------------------ 8. LANDINGS

func _handle_touchdown(from_normal_jump: bool) -> void:
	# The bottom of the tucked capsule, not its local origin, touched the floor.
	# Realign the feet before measuring the drop or changing to a low pose.
	if cap_bottom > 0.0:
		body.global_position.y += cap_bottom
		eye_height -= cap_bottom
		snap_capsule(cap_height, 0.0)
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

	# Carry a clean landing into the next stride, but do not stack the jump bonus.
	if from_normal_jump:
		var hv: Vector3 = hvel()
		var spd: float = hv.length()
		if spd > 0.01:
			var ns: float = maxf(0.0, spd - tuning.jump_landing_speed_loss - drop * tuning.landing_speed_loss_per_meter)
			ns = minf(ns, tuning.speed_sprint)
			hv = hv.normalized() * ns
			body.velocity.x = hv.x
			body.velocity.z = hv.z
			set_sprint_from_speed(ns)

	# Сцепление включается на любом приземлении с высоты: иначе после прыжка несёт.
	if drop > 0.6:
		landing_brake_left = tuning.landing_brake_time

	var amount: float = clampf(remap(drop, 0.5, tuning.hard_landing_drop_height, 0.2, 1.0), 0.2, 1.0)
	ev(&"landing", {"drop_height": drop, "amount": amount})
	body.call("on_landed", drop)
	# A late Ctrl joins the two moves. Holding a tuck from takeoff stays a tuck.
	if from_normal_jump and _jump_left <= 0.0 and not crouch_from_slide \
			and clock - last_roll_press <= tuning.landing_slide_buffer \
			and Input.is_action_pressed(CROUCH_KEY) and can_slide():
		_start_slide()
		return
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
		var rate := MAX_EYE_SPEED
		if state == S.SLIDE:
			rate = 5.4
		elif _slide_rise and eye_height < target_eye:
			rate = 3.6
		eye_height = move_toward(eye_height, target_eye, rate * body.get_physics_process_delta_time())
	if crouch_walk or eye_height >= tuning.standing_height - 0.151:
		_slide_rise = false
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
