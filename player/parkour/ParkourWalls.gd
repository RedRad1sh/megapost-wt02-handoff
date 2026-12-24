class_name ParkourWalls
extends RefCounted
## ParkourWalls — механики 3-6 из faith-runner (crates/faith_move) для ParkourMotor:
## 3. Контекстный вольт и авто-шаг (TdMove_SpeedVault / vault.rs)
## 4. Горизонтальный волран и отскок со стены (TdMove_WallRun / WallrunJump)
## 5. Вертикальный забег и разворот на 180° (TdMove_WallClimb)
## 6. Хват за уступ, подтягивание и перехват руками (TdMove_Grab)
##
## Скрипт не двигает тело сам: всё через m.body + m.move() и состояние в m.setState().

enum VKind { STEP_UP_FAST, STEP_UP_SLOW, VAULT_OVER, VAULT_ONTO, VAULT_OVER_HIGH, VAULT_ONTO_HIGH }

## Запас над кромкой препятствия в середине вольта: тело проходит верх, а не режет его.
const CAPSULE_CLEARANCE := 0.20
const Ledge := preload("res://player/parkour/LedgeGeometry.gd")
const LEDGE_KICK_LOOK_DOT := -0.20 # смотреть вдоль края или от стены, не на стену
const LEDGE_KICK_OUTWARD := 0.26

var m  # ParkourMotor

# Волран
var wall_normal: Vector3 = Vector3.ZERO
var wall_along: Vector3 = Vector3.ZERO
var wall_side: int = 0
var chain: int = 0
var looking_out: bool = false
var _exit_yaw := 0.0
var look_out_target_yaw: float = 0.0
var last_wall_normal: Vector3 = Vector3.ZERO

# Волклайм
var turn_180_active: bool = false
var turn_elapsed: float = 0.0
var turn_start_yaw: float = 0.0
var has_turned: bool = false
var kick_queued := false
var _turn_until := -1.0
var _jump_until := -1.0
var _apex_time := 0.0
var _turn_arc := 0.0

# Уступ
var ledge_pos: Vector3 = Vector3.ZERO
var ledge_lip: Vector3 = Vector3.ZERO
var ledge_normal: Vector3 = Vector3.ZERO
var grab_timer: float = 0.0
var _ledge_jump_queued := false
var shimmy_active: bool = false
var shimmy_dir: int = 0
var shimmy_progress: float = 0.0
var shimmy_start: Vector3 = Vector3.ZERO
var pullup_progress: float = 0.0
var pullup_start: Vector3 = Vector3.ZERO
var catch_progress := 1.0
var transfer_active := false
var transfer_progress := 0.0
var transfer_down := false
var descend_progress := 0.0
var leap_progress := 0.0
var leap_left := false
var _down_consumed := false
var _descend_from := Vector3.ZERO
var _descend_out := Vector3.ZERO
var _leap_from := Vector3.ZERO
var _leap_velocity := Vector3.ZERO
var _leap_time := 0.0
var _leap_elapsed := 0.0
var transfer_lead_left := true
var _held_edge: Dictionary = {}
var _next_edge: Dictionary = {}
var _catch_from := Vector3.ZERO
var _pull_crest := Vector3.ZERO
var _pull_landing := Vector3.ZERO
var _transfer_from := Vector3.ZERO
var _transfer_out := Vector3.ZERO
var _transfer_over := Vector3.ZERO
var _released_until := 0.0
var _retry_at := 0.0
var _pull_queued := false

# Вольт
var vault_kind: VKind = VKind.VAULT_OVER
var vault_from: Vector3 = Vector3.ZERO
var vault_apex: Vector3 = Vector3.ZERO
var vault_to: Vector3 = Vector3.ZERO
var vault_duration: float = 0.42
var vault_elapsed: float = 0.0
var vault_exit_speed: float = 4.0
var _vault_top_y := 0.0


func _init(motor) -> void:
	m = motor


# ============================================================ 3. VAULT / STEP

## Авто-шаг на бордюры до 48 см при беге вперёд (autostepuprightleg).
func try_auto_step() -> bool:
	var probe := probe_obstacle_ahead()
	if not probe.hit or probe.height <= 0.08 or probe.height > m.tuning.step_up_max_height:
		return false
	return begin_vault(VKind.STEP_UP_FAST, probe.top_point, probe.far_point, 0.18, maxf(m.hspeed(), m.tuning.speed_jog))


func try_vault_or_step(is_rising: bool) -> bool:
	var probe := probe_obstacle_ahead()
	if not probe.hit:
		return false
	var h: float = probe.height
	var depth: float = probe.depth
	var spd: float = m.hspeed()
	var t: FaithTuning = m.tuning
	if h <= t.step_up_max_height:
		return begin_vault(VKind.STEP_UP_FAST, probe.top_point, probe.far_point, 0.20, maxf(spd, t.speed_jog))
	if h <= t.vault_low_max_height:
		if spd < t.vault_min_speed or h < t.vault_low_min_height:
			return begin_vault(VKind.STEP_UP_SLOW, probe.top_point, probe.top_point, 0.38, t.speed_jog * 0.75)
		if probe.has_drop_beyond and depth <= maxf(0.45, spd * t.vault_clear_depth_time):
			return begin_vault(VKind.VAULT_OVER, probe.top_point, probe.far_point, t.vault_over_duration, spd)
		return begin_vault(VKind.VAULT_ONTO, probe.top_point, probe.top_point, t.vault_onto_duration, spd * 0.85)
	if is_rising and h <= t.vault_high_max_height:
		if probe.has_drop_beyond and depth <= maxf(0.50, spd * t.vault_clear_depth_time):
			return begin_vault(VKind.VAULT_OVER_HIGH, probe.top_point, probe.far_point, t.vault_high_duration, maxf(spd * 0.9, t.speed_jog))
		return begin_vault(VKind.VAULT_ONTO_HIGH, probe.top_point, probe.top_point, t.vault_high_duration, t.speed_jog)
	return false


func begin_vault(kind: VKind, apex: Vector3, target_end: Vector3, duration: float, exit_speed: float) -> bool:
	var body: CharacterBody3D = m.body
	var start := body.global_position
	var clearance := minf(CAPSULE_CLEARANCE, maxf(0.04, (apex.y - start.y) * 0.25))
	var high := maxf(apex.y, target_end.y) + clearance
	var up := Vector3(start.x, high, start.z)
	var across := Vector3(target_end.x, high, target_end.z)
	var goal := target_end + Vector3.UP * 0.025
	# Проверяем весь объём до смены состояния, включая козырёк над местом приземления.
	if not Ledge.clear(body, start, up) or not Ledge.clear(body, up, across) or not Ledge.clear(body, across, goal):
		return false
	vault_kind = kind
	vault_from = start
	vault_apex = apex
	_vault_top_y = high
	vault_to = target_end
	vault_duration = maxf(0.15, duration)
	vault_elapsed = 0.0
	vault_exit_speed = exit_speed
	m.is_coiling = false
	m.was_jump_grounded = false
	m.ev(&"vault", {"kind": kind, "height": apex.y - vault_from.y})
	m.setState(m.S.VAULT)
	return true


func tick_vault(delta: float) -> void:
	vault_elapsed += delta
	var t := clampf(vault_elapsed / vault_duration, 0.0, 1.0)
	# Сначала выносим ноги над кромкой, затем переносим капсулу и опускаем её за краем.
	var onto := vault_to.y >= vault_apex.y - 0.10
	var lift_end := 0.28 if vault_kind == VKind.STEP_UP_FAST else 0.38
	var lower_start := 0.80 if onto else 0.67
	var at := vault_from.lerp(vault_to, smoothstep(lift_end - 0.08, lower_start + 0.08, t))
	at.y = lerpf(vault_from.y, _vault_top_y, smoothstep(0.0, lift_end, t))
	at.y = lerpf(at.y, vault_to.y + 0.025, smoothstep(lower_start, 1.0, t))
	# Дверь или платформа могли перекрыть траекторию уже после начала вольта.
	if not Ledge.move_to(m.body, at):
		m.body.velocity = Vector3.ZERO
		m.air_peak_y = m.body.global_position.y
		m.setState(m.S.AIR)
		return
	if t >= 1.0:
		# После move_and_collide старый is_on_floor ещё относится к точке старта.
		m.body.velocity = Vector3.DOWN * (0.04 / maxf(0.001, delta))
		m.move()
		m.air_peak_y = m.body.global_position.y
		m.body.velocity = m.fwd() * vault_exit_speed
		m.set_sprint_from_speed(vault_exit_speed)
		m.setState(m.S.GROUND if m.body.is_on_floor() else m.S.AIR)


## Препятствие впереди: высота, толщина, точка верха и точка приземления за ним.
func probe_obstacle_ahead() -> Dictionary:
	var result := {"hit": false, "height": 0.0, "depth": 2.0, "top_point": Vector3.ZERO,
		"far_point": Vector3.ZERO, "has_drop_beyond": false}
	var fwd: Vector3 = m.fwd()
	var look: float = clampf(maxf(m.hspeed(), 3.0) * 0.28, 0.75, 1.65)
	var base: Vector3 = m.body.global_position
	var hit := {}
	for h_probe in [0.085, 0.30, 0.75, 1.25]:
		var from: Vector3 = base + Vector3(0.0, h_probe, 0.0)
		var r: Dictionary = m.raycast(from, from + fwd * look)
		if not r.is_empty() and absf(r["normal"].y) < 0.35:
			hit = r
			break
	# These profiles start a hang, never take the fast vault shortcut.
	if hit.is_empty() or Ledge.mark(hit) != 0:
		return result

	var top_from: Vector3 = hit["position"] + fwd * 0.22 + Vector3(0.0, m.tuning.vault_high_max_height + 0.25, 0.0)
	var top_to: Vector3 = hit["position"] + fwd * 0.22
	var top: Dictionary = m.raycast(top_from, top_to)
	if top.is_empty() or top["normal"].y < m.tuning.walkable_normal_y:
		return result

	var obs_h: float = top["position"].y - base.y
	if obs_h <= 0.08 or obs_h > m.tuning.vault_high_max_height:
		return result

	# Свободно ли тело над препятствием
	if not m.raycast(top["position"] + Vector3(0.0, 0.15, 0.0),
			top["position"] + Vector3(0.0, m.tuning.crouch_slide_height, 0.0)).is_empty():
		return result

	var depth := 2.0
	var has_drop := false
	var landing: Vector3 = top["position"]
	for d in [0.35, 0.55, 0.80, 1.10, 1.45]:
		var b_top: Vector3 = hit["position"] + fwd * d + Vector3(0.0, obs_h + 0.15, 0.0)
		var b_bot: Vector3 = hit["position"] + fwd * d - Vector3(0.0, 0.20, 0.0)
		var b: Dictionary = m.raycast(b_top, b_bot)
		if b.is_empty() or (top["position"].y - b["position"].y) > 0.35:
			depth = d
			has_drop = true
			landing = (b["position"] + fwd * 0.45) if not b.is_empty() else (hit["position"] + fwd * (d + 0.45))
			break

	# Точка схода должна быть на полу за препятствием, а не в воздухе перед ним.
	if has_drop:
		var over: Vector3 = Vector3(landing.x, hit["position"].y + obs_h + 0.5, landing.z)
		var floor_hit: Dictionary = m.raycast(over, over - Vector3(0.0, obs_h + 2.5, 0.0))
		if not floor_hit.is_empty() and floor_hit["normal"].y >= m.tuning.walkable_normal_y:
			landing = floor_hit["position"]
		else:
			# Нет подтверждённого пола за краем — встаём на препятствие.
			has_drop = false
			landing = top["position"]

	result["hit"] = true
	result["height"] = obs_h
	result["depth"] = depth
	result["top_point"] = top["position"]
	result["far_point"] = landing
	result["has_drop_beyond"] = has_drop
	return result


# ============================================================ 4. WALLRUN

func _climb_normal(forward_input: float, lead_time := 0.0) -> Vector3:
	if m.body.velocity.y <= -0.2 or forward_input < m.tuning.wallclimb_min_forward_input:
		return Vector3.ZERO
	var fwd: Vector3 = m.fwd()
	var approach := maxf(m.hvel().dot(fwd), 0.0)
	# Only the input preview extends this ray. Physical entry still uses the
	# original speed-dependent reach, including for a standing jump.
	var reach := minf(1.15, 0.45 + approach * 0.15) + approach * lead_time
	var chest: Vector3 = m.body.global_position + Vector3.UP
	var front: Dictionary = m.raycast(chest, chest + fwd * reach)
	if front.is_empty() or absf(front.normal.y) >= 0.25:
		return Vector3.ZERO
	var normal := Vector3(front.normal.x, 0.0, front.normal.z).normalized()
	if (-fwd).dot(normal) < cos(deg_to_rad(m.tuning.wallclimb_max_angle_deg)):
		return Vector3.ZERO
	if not check_wall_min_height(front.position, normal, m.tuning.wallclimb_min_wall_height):
		return Vector3.ZERO
	return normal


func note_climb_jump() -> void:
	_jump_until = m.clock + m.tuning.wallclimb_input_buffer


func buffer_approach_turn(forward_input: float, jump: bool) -> bool:
	if not m.was_jump_grounded or _climb_normal(forward_input, m.tuning.wallclimb_input_buffer).is_zero_approx():
		return false
	_turn_until = m.clock + m.tuning.wallclimb_input_buffer
	if jump: note_climb_jump()
	return true


func approach_turn_pending() -> bool:
	return m.clock <= _turn_until


func try_start_wallrun_or_climb(forward_input: float, strafe_input: float) -> bool:
	var normal := Vector3.ZERO if m.wall_jumps.active else _climb_normal(forward_input)
	if not normal.is_zero_approx():
		start_wallclimb(normal)
		return true
	if approach_turn_pending():
		return false
	var hv: Vector3 = m.hvel()
	var spd: float = hv.length()
	var fwd: Vector3 = m.fwd()
	var vel: Vector3 = m.body.velocity
	var chest: Vector3 = m.body.global_position + Vector3.UP
	if spd < m.tuning.wallrun_min_speed:
		return false
	if vel.y < 0.0 and is_ground_close(0.55):
		return false

	var dirs: Array[Vector3] = [
		(fwd - m.right() * 0.85).normalized(),
		(fwd + m.right() * 0.85).normalized(),
		-m.right(),
		m.right()
	]
	for dir in dirs:
		var hit: Dictionary = m.raycast(chest, chest + dir * 1.15)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		if absf(n.y) >= 0.25:
			continue
		var hn: Vector3 = Vector3(n.x, 0.0, n.z).normalized()
		if last_wall_normal != Vector3.ZERO and hn.dot(last_wall_normal) > 0.85:
			continue
		var into_wall: float = -hv.dot(hn)
		if not m.wall_jumps.allows_run(m.clock, into_wall):
			continue
		var input_world: Vector3 = fwd * forward_input + m.right() * strafe_input
		var pushing: bool = -input_world.dot(hn) > 0.15
		if into_wall < -0.2 and not pushing:
			continue
		var tangent: Vector3 = (fwd - hn * fwd.dot(hn)).normalized()
		if rad_to_deg(acos(clampf(fwd.dot(tangent), -1.0, 1.0))) > m.tuning.wallrun_max_angle_deg:
			continue
		if hv.dot(tangent) < m.tuning.wallrun_min_speed:
			continue
		if not check_wall_min_height(hit["position"], hn, m.tuning.wallrun_min_wall_height):
			continue
		start_wallrun(hn, tangent)
		return true
	return false


func start_wallrun(normal: Vector3, tangent: Vector3) -> void:
	wall_normal = normal
	wall_along = tangent
	wall_side = -1 if m.right().dot(-normal) < 0.0 else 1
	looking_out = false
	_exit_yaw = 0.0
	var v := wall_along * _wallrun_along_speed()
	if chain == 0:
		var lift: float = m.tuning.wallrun_initial_lift
		if m.body.velocity.y > 0.0:
			lift *= 0.75
		v.y = sqrt(2.0 * m.tuning.wallrun_gravity * lift)
	else:
		v.y = maxf(0.0, m.body.velocity.y * 0.25)
	m.body.velocity = v
	last_wall_normal = normal
	m.was_jump_grounded = false
	m.ev(&"wallrun_start", {"side": wall_side, "chain": chain})
	m.setState(m.S.WALLRUN)


func _wallrun_along_speed() -> float:
	return clampf(m.hvel().dot(wall_along), 0.0, minf(m.tuning.wallrun_max_speed, m.tuning.speed_sprint))


# A simultaneous turn and jump leaves the wall on the very first tick.
# Finish only the unspent part of Q, adding to (never overwriting) mouse yaw.
func finish_side_turn(delta: float) -> void:
	if is_zero_approx(_exit_yaw): return
	var step := 0.5 * PI * delta / maxf(m.tuning.wallrun_look_out_tau, 0.01)
	var change := clampf(_exit_yaw, -step, step)
	m.set_yaw(m.yaw() + change)
	_exit_yaw -= change


func tick_wallrun(delta: float, forward_input: float, strafe_input: float, jump_pressed: bool, turn_pressed: bool) -> void:
	var t = m.tuning

	# Q — плавно перевести взгляд перпендикулярно от стены (dt / 0.15)
	if turn_pressed:
		looking_out = true
		look_out_target_yaw = atan2(-wall_normal.x, -wall_normal.z)
	if looking_out:
		var diff: float = wrapf(look_out_target_yaw - m.yaw(), -PI, PI)
		m.set_yaw(m.yaw() + diff * minf(1.0, delta / t.wallrun_look_out_tau))

	var along_speed := _wallrun_along_speed()
	if jump_pressed:
		# Отскок переводит часть разбега наружу, а не добавляет к нему второй разгон.
		var jump_speed := minf(t.speed_sprint, maxf(along_speed, t.wallrun_jump_out_speed_min))
		var strafe_away: bool = (wall_side == -1 and strafe_input > t.dodge_input_threshold) \
			or (wall_side == 1 and strafe_input < -t.dodge_input_threshold)
		if strafe_away and m.dodge_cooldown <= 0.0:
			chain += 1
			m.start_dodge(signf(strafe_input), wall_along * along_speed, jump_speed)
			return
		var look: Vector3 = m.fwd()
		var along: float = clampf(look.dot(wall_along), 0.0, 1.0)
		var out: float = clampf(look.dot(wall_normal), 0.0, 1.0)
		if looking_out:
			_exit_yaw = wrapf(look_out_target_yaw - m.yaw(), -PI, PI)
			out = 1.0
			along = t.wallrun_jump_along_min_ratio
		var push := minf(lerpf(t.wallrun_jump_out_speed_min, t.wallrun_jump_out_speed_max, out), jump_speed)
		var kept := minf(along_speed * lerpf(t.wallrun_jump_along_min_ratio, 1.0, along),
			sqrt(maxf(0.0, jump_speed * jump_speed - push * push)))
		var launch := wall_along * kept + wall_normal * push
		launch.y = t.wallrun_jump_up_speed * maxf(0.65, 1.0 - float(chain) * 0.12)
		m.body.velocity = launch
		chain += 1
		m.air_peak_y = m.body.global_position.y
		m.wall_jumps.launch(wall_normal)
		m.ev(&"wallrun_jump", {"out": out})
		m.setState(m.S.AIR)
		m.move()
		return

	# Стена кончилась или игрок отвалился
	var probe_from: Vector3 = m.body.global_position + Vector3(0.0, 1.0, 0.0)
	if m.raycast(probe_from, probe_from - wall_normal * 1.25).is_empty():
		chain += 1
		m.air_peak_y = m.body.global_position.y
		m.setState(m.S.AIR)
		return

	var eff_grav: float = t.wallrun_gravity + float(chain) * t.wallrun_chain_extra_gravity
	var v := wall_along * along_speed - wall_normal * 1.5
	v.y = m.body.velocity.y - eff_grav * delta
	m.body.velocity = v
	m.move()
	# Прижим нужен только на этом шаге коллизии. Не переносим его в разбег или сход.
	var carried := wall_along * _wallrun_along_speed()
	m.body.velocity.x = carried.x
	m.body.velocity.z = carried.z

	if m.body.is_on_floor() or m.body.velocity.y <= t.wallrun_end_fall_speed:
		chain += 1
		m.air_peak_y = m.body.global_position.y
		m.setState(m.S.GROUND if m.body.is_on_floor() else m.S.AIR)


# ============================================================ 5. WALLCLIMB

func start_wallclimb(normal: Vector3) -> void:
	wall_normal = normal
	last_wall_normal = normal
	turn_180_active = false
	turn_elapsed = 0.0
	has_turned = false
	kick_queued = false
	_apex_time = 0.0
	if approach_turn_pending():
		_begin_climb_turn()
	_turn_until = -1.0
	var boost: float = m.tuning.wallclimb_base_boost_height + m.sprint_energy * m.tuning.wallclimb_sprint_boost_height
	m.body.velocity = Vector3(-normal.x * 1.5, sqrt(2.0 * m.tuning.wallclimb_gravity * boost), -normal.z * 1.5)
	m.was_jump_grounded = false
	m.ev(&"wallclimb_start", {"boost": boost})
	m.setState(m.S.WALLCLIMB)


func _begin_climb_turn() -> void:
	turn_180_active = true
	turn_start_yaw = m.yaw()
	var outward := atan2(-wall_normal.x, -wall_normal.z)
	# Aim at the normal even on an oblique approach. Always turn to the right.
	_turn_arc = -fposmod(turn_start_yaw - outward, TAU)
	kick_queued = m.clock <= _jump_until


func tick_wallclimb(delta: float, forward_input: float, strafe_input: float, jump_pressed: bool, turn_pressed: bool) -> void:
	var t = m.tuning
	if jump_pressed:
		note_climb_jump()
	if not turn_180_active and not has_turned:
		if turn_pressed:
			_begin_climb_turn()
		elif try_grab_ledge():
			return

	if turn_180_active or has_turned:
		kick_queued = kick_queued or jump_pressed
	if turn_180_active:
		turn_elapsed += delta * (2.0 if kick_queued else 1.0)
		var k := clampf(turn_elapsed / t.wallclimb_turn_180_duration, 0.0, 1.0)
		m.set_yaw(turn_start_yaw + _turn_arc * smoothstep(0.0, 1.0, k))
		if k >= 1.0:
			turn_180_active = false
			has_turned = true

	if kick_queued and has_turned:
		kick_queued = false
		_jump_until = -1.0
		m.body.velocity = Vector3(wall_normal.x * t.wallclimb_kick_back_speed,
			sqrt(2.0 * t.gravity * t.wallclimb_kick_up_height),
			wall_normal.z * t.wallclimb_kick_back_speed)
		last_wall_normal = wall_normal
		m.air_peak_y = m.body.global_position.y
		m.wall_jumps.launch(wall_normal)
		m.ev(&"wallclimb_kick_180", {})
		m.setState(m.S.AIR)
		m.move()
		return

	if jump_pressed and not kick_queued and absf(strafe_input) >= t.dodge_input_threshold and m.dodge_cooldown <= 0.0:
		m.start_dodge(signf(strafe_input), Vector3.ZERO)
		return

	var v: Vector3 = m.body.velocity
	v.y -= t.wallclimb_gravity * delta
	# Give the last foothold a short downslope. An accepted kick can finish
	# the turn, but losing the surface below still cancels it.
	var exhausted := false
	if v.y <= -0.5:
		_apex_time += delta
		exhausted = _apex_time > t.wallclimb_kick_grace and not kick_queued
		if not exhausted:
			v.y = -0.5
	m.body.velocity = v
	m.move()

	var probe_from: Vector3 = m.body.global_position + Vector3(0.0, 1.1, 0.0)
	var wall_gone: bool = m.raycast(probe_from, probe_from - wall_normal * 1.2).is_empty()
	if exhausted or wall_gone or (forward_input < 0.1 and not turn_180_active and not has_turned):
		kick_queued = false
		_jump_until = -1.0
		m.air_peak_y = m.body.global_position.y
		m.setState(m.S.AIR)


# ============================================================ 6. LEDGE GRAB

func try_grab_ledge() -> bool:
	if m.body.velocity.y > 3.5 or m.clock < _released_until:
		return false
	var base: Vector3 = m.body.global_position
	var fwd: Vector3 = m.fwd()
	var chest := base + Vector3.UP * 1.45
	var hit: Dictionary = m.raycast(chest, chest + fwd * 0.95)
	if Ledge.mark(hit) == 0 and _take_edge(Ledge.edge_from_hit(m, hit, base.y + 1.55, base.y + 2.35)):
		return true
	# Search bottom-up. A chest ray can pass above the first lip while an
	# overhead ray already sees the second one through the same short jump.
	# These extra checks only run during an airborne reach, never on the ground.
	for h: float in [1.17, 1.40, 1.63, 1.86, 2.09]:
		var at := base + Vector3.UP * h
		var rail: Dictionary = m.raycast(at, at + fwd * 0.95)
		var kind:=Ledge.mark(rail)
		if kind > 0 and _take_edge(Ledge.edge_from_hit(m, rail, base.y + 1.32, base.y + 2.32)):
			return true
		# Thin unmarked canopies can be above the chest probe. Only
		# accept an actual walkable shelf, never a pipe or a trim strip.
		if h>=1.63 and kind==0 and not rail.is_empty() and hit.is_empty():
			var edge:=Ledge.edge_from_hit(m,rail,base.y+1.55,base.y+2.32)
			if not edge.is_empty() and Ledge.landing(m,edge).is_finite() and _take_edge(edge):
				return true
	return false

func _take_edge(edge: Dictionary) -> bool:
	if edge.is_empty() or (edge.normal as Vector3).dot(m.fwd()) > -0.27: return false
	var body: CharacterBody3D = m.body
	var at := body.global_position
	if not Ledge.clear(body, at, edge.hang): return false
	_set_edge(edge)
	_catch_from = at
	catch_progress = 0.0
	grab_timer = 0.0
	_ledge_jump_queued = false
	_retry_at = 0.0
	_pull_queued = false
	shimmy_active = false
	transfer_active = false
	m.is_coiling = false
	m.was_jump_grounded = false
	body.velocity = Vector3.ZERO
	m.ev(&"ledge_grab", {"y": (edge.lip as Vector3).y})
	m.setState(m.S.LEDGE_HANG)
	return true

func _set_edge(edge: Dictionary) -> void:
	_held_edge = edge
	ledge_pos = edge.hang
	ledge_normal = edge.normal
	ledge_lip = edge.lip

func next_ledge_lip() -> Vector3:
	return _next_edge.get("lip", ledge_lip)

func release_ledge() -> void:
	shimmy_active = false
	_next_edge = {}
	transfer_active = false
	_pull_queued = false
	_released_until = m.clock + 0.24
	m.air_peak_y = m.body.global_position.y
	m.setState(m.S.AIR)

## Направление показываемой рукой и фактического отскока — одно и то же.
## Вдоль фасада оставляем наружную составляющую, чтобы не скользить по стене.
func ledge_jump_direction() -> Vector3:
	if m.state != m.S.LEDGE_HANG or ledge_normal.is_zero_approx():
		return Vector3.ZERO
	var look: Vector3 = m.fwd()
	var outward := look.dot(ledge_normal)
	if outward <= LEDGE_KICK_LOOK_DOT:
		return Vector3.ZERO
	if outward >= LEDGE_KICK_OUTWARD:
		return look
	return look.slide(ledge_normal).normalized() * sqrt(1.0 - LEDGE_KICK_OUTWARD ** 2) + ledge_normal * LEDGE_KICK_OUTWARD

func tick_ledge_hang(delta: float, forward_input: float, strafe_input: float, jump_pressed: bool, crouch_pressed: bool, turn_pressed: bool) -> void:
	var t = m.tuning
	var body: CharacterBody3D = m.body
	grab_timer += delta
	body.velocity = Vector3.ZERO
	if crouch_pressed or not Ledge.still_there(m, _held_edge):
		release_ledge()
		return
	if turn_pressed and not m.turn_180_running():
		m.begin_180_turn(t.turn_180_stand_duration)
	# A chord at the lip used to begin a pull-up before the camera turned.
	# Keep the catch moving and spend the jump once the turn has finished.
	if m.turn_180_running():
		_ledge_jump_queued = _ledge_jump_queued or jump_pressed
		_pull_queued = false
		jump_pressed = false
		forward_input = 0.0
		strafe_input = 0.0
	elif _ledge_jump_queued:
		_ledge_jump_queued = false
		jump_pressed = true
	var kick := ledge_jump_direction()
	var looking_away := not kick.is_zero_approx()
	if jump_pressed and looking_away:
		release_ledge()
		body.velocity = kick * t.wallclimb_kick_back_speed + Vector3.UP * 5.2
		m.wall_jumps.launch(ledge_normal)
		m.ev(&"ledge_kick_back", {"direction": kick})
		m.move()
		return
	if forward_input > -0.35: _down_consumed = false
	if catch_progress < 1.0:
		_pull_queued = _pull_queued or (jump_pressed and forward_input > -0.35 and absf(strafe_input) < 0.5)
		catch_progress = minf(1.0, grab_timer / t.ledge_catch_duration)
		var catch_weight := 1.0 - (1.0 - catch_progress) ** 2
		if not Ledge.move_to(body, _catch_from.lerp(ledge_pos, catch_weight)): release_ledge()
		return
	if transfer_active:
		_tick_transfer(delta)
		return
	# A/D is commonly pressed a tick before jump. The deliberate leap must
	# beat the repeat timer of the shimmy probe, even if that probe missed.
	if jump_pressed and absf(strafe_input) > 0.5 and not looking_away:
		if _begin_leap(signf(strafe_input)) or not shimmy_active:
			return
		jump_pressed = false
	if shimmy_active:
		var turn:=_next_edge.has("pivot")
		var duration:float=t.ledge_shimmy_step_duration
		if _held_edge.kind==Ledge.CORNICE:duration=0.65 if turn else 0.29
		var old:=smoothstep(0.0,1.0,shimmy_progress)
		shimmy_progress = minf(1.0, shimmy_progress + delta / duration)
		var f:=smoothstep(0.0,1.0,shimmy_progress)
		var target: Vector3 = _next_edge.hang
		var at:=shimmy_start.lerp(target,f)
		if turn:
			var pivot:Vector3=_next_edge.pivot
			at=shimmy_start.lerp(pivot,f*2) if f<0.5 else pivot.lerp(target,2*f-1)
			m.yaw_rad+=ledge_normal.signed_angle_to(_next_edge.normal,Vector3.UP)*(f-old)
		if not Ledge.still_there(m, _next_edge) or not Ledge.move_to(body, at):
			release_ledge()
		elif shimmy_progress >= 1.0:
			_set_edge(_next_edge)
			shimmy_active = false
		return
	if not looking_away and m.clock >= _retry_at and forward_input < -0.55 and not _down_consumed:
		_down_consumed = true
		_retry_at = m.clock + 0.14
		_begin_transfer(true)
		return
	if (jump_pressed or _pull_queued or forward_input > 0.5) and forward_input > -0.35 and not looking_away and m.clock >= _retry_at:
		_pull_queued = false
		_retry_at = m.clock + 0.18
		if _begin_pullup() or _begin_transfer(): return
		# On a lintel there may be no grip above until we move across.
		# A held W must not consume the sideways probe on every retry.
		if _held_edge.kind==Ledge.CORNICE and absf(strafe_input)>0.5:_retry_at=m.clock
	# A/D follows screen-left/right while facing the facade. Keep shimmy_dir
	# relative to the existing normal.cross(UP) convention used by the rig.
	if grab_timer >= t.ledge_shimmy_delay and not looking_away and absf(strafe_input) > 0.5 and m.clock >= _retry_at:
		_retry_at = m.clock + 0.14
		var dir := -1 if strafe_input > 0.0 else 1
		var offset: Vector3 = ledge_normal.cross(Vector3.UP) * (dir * t.ledge_shimmy_step_distance)
		var look := ledge_lip + offset - Vector3.UP * 0.14
		var wall: Dictionary = m.raycast(look + ledge_normal * 0.53, look - ledge_normal * 0.12)
		var next := Ledge.edge_from_hit(m, wall, ledge_lip.y - 0.055, ledge_lip.y + 0.055)
		if next.is_empty() and _held_edge.kind==Ledge.CORNICE:
			next=Ledge.corner(m,_held_edge,offset.normalized())
		if next.has("pivot") or (not next.is_empty() and (next.normal as Vector3).dot(ledge_normal) > 0.97 and Ledge.clear(body, body.global_position, next.hang)):
			_next_edge = next
			shimmy_active = true
			shimmy_dir = dir
			shimmy_progress = 0.0
			shimmy_start = body.global_position

func _begin_transfer(down := false) -> bool:
	var next := Ledge.lower_grip(m, _held_edge) if down else Ledge.upper_grip(m, _held_edge)
	if next.is_empty(): return false
	var body: CharacterBody3D = m.body
	var from := body.global_position
	var target: Vector3 = next.hang
	# Move out first only if the next sill protrudes farther than this one.
	var step_out := (target - from).dot(ledge_normal)
	var out := step_out + 0.03 if step_out > 0.015 else 0.0
	var bend := from + ledge_normal * out
	var above := target + ledge_normal * (0.03 if out > 0.0 else 0.0)
	if not Ledge.clear(body, from, bend) or not Ledge.clear(body, bend, above) or not Ledge.clear(body, above, target): return false
	_next_edge = next
	_transfer_from = from
	_transfer_out = bend
	_transfer_over = above
	transfer_progress = 0.0
	transfer_down = down
	var lateral := (target - from).dot(Vector3.UP.cross(ledge_normal))
	transfer_lead_left = not transfer_lead_left if absf(lateral) < 0.06 else lateral < 0.0
	transfer_active = true
	m.ev(&"ledge_lower" if down else &"ledge_transfer", {"y": (next.lip as Vector3).y})
	return true

func _tick_transfer(delta: float) -> void:
	if not Ledge.still_there(m, _next_edge):
		release_ledge()
		return
	var duration:float=m.tuning.ledge_transfer_duration
	if _held_edge.kind==Ledge.CORNICE:duration=minf(0.46,duration)
	transfer_progress = minf(1.0, transfer_progress + delta / duration)
	var f := transfer_progress
	var at := _transfer_from.lerp(_transfer_out, smoothstep(0.0, 0.14, f))
	at = at.lerp(_transfer_over, smoothstep(0.12, 0.90, f))
	at = at.lerp(_next_edge.hang, smoothstep(0.90, 1.0, f))
	if not Ledge.move_to(m.body, at):
		release_ledge()
	elif f >= 1.0:
		_set_edge(_next_edge)
		transfer_active = false
		_retry_at = m.clock + (0.04 if _held_edge.kind==Ledge.CORNICE else 0.16)

func try_descend_from_deck() -> bool:
	var body: CharacterBody3D = m.body
	if m.crouch_walk or m.cap_height < m.tuning.standing_height - 0.07: return false
	var at := body.global_position
	var edge := Ledge.rear_edge(m, at, -m.fwd())
	if edge.is_empty(): return false
	var lift := at + Vector3.UP * 0.07
	var hang: Vector3 = edge.hang
	var outside := Vector3(hang.x, lift.y, hang.z)
	if not Ledge.clear(body, at, lift) or not Ledge.clear(body, lift, outside) or not Ledge.clear(body, outside, hang): return false
	_set_edge(edge)
	_next_edge = {}
	_descend_from = at
	_descend_out = outside
	descend_progress = 0.0
	catch_progress = 1.0
	shimmy_active = false
	transfer_active = false
	_down_consumed = true
	_pull_queued = false
	m.was_jump_grounded = false
	body.velocity = Vector3.ZERO
	m.ev(&"ledge_descend", {})
	m.setState(m.S.LEDGE_DESCEND)
	return true

func descend_pose() -> float:
	# Same contact poses as the ascent, timed to the horizontal move and lower.
	var k := descend_progress
	return 1.0 - 0.35 * smoothstep(0.08, 0.43, k) - 0.65 * smoothstep(0.43, 0.98, k)

func tick_ledge_descend(dt: float, drop: bool) -> void:
	var body: CharacterBody3D = m.body
	if drop or not Ledge.still_there(m, _held_edge):
		release_ledge()
		return
	descend_progress = minf(1.0, descend_progress + dt / 1.04)
	var k := descend_progress
	var lift := _descend_from + Vector3.UP * 0.07 * smoothstep(0.0, 0.10, k)
	var at := lift.lerp(_descend_out, smoothstep(0.10, 0.46, k))
	at = at.lerp(ledge_pos, smoothstep(0.46, 1.0, k))
	if not Ledge.move_to(body, at):
		release_ledge()
	elif k >= 1.0:
		grab_timer = m.tuning.ledge_catch_duration
		_retry_at = m.clock + 0.14
		m.setState(m.S.LEDGE_HANG)

func _begin_leap(side: float) -> bool:
	var body: CharacterBody3D = m.body
	var from := body.global_position
	var arrivals := Ledge.side_grips(m, _held_edge, side)
	for next: Dictionary in arrivals:
		var target: Vector3 = next.hang
		var diff := target - from
		var horizontal := diff.slide(Vector3.UP)
		var time := clampf(0.49 + horizontal.length() * 0.082, 0.58, 0.90)
		var vel: Vector3 = horizontal / time + Vector3.UP * (diff.y / time + 0.5 * m.tuning.gravity * time)
		var previous := from
		var free := true
		for i in range(1, 13):
			var next_pos := _leap_point(from, vel, time * float(i)/12.0, time)
			if not Ledge.clear(body, previous, next_pos):
				free = false
				break
			previous = next_pos
		if not free: continue
		_next_edge = next
		_leap_from = from
		_leap_time = time
		_leap_velocity = vel
		_leap_elapsed = 0.0
		leap_progress = 0.0
		leap_left = side < 0.0
		shimmy_active = false
		transfer_active = false
		_pull_queued = false
		m.was_jump_grounded = false
		body.velocity = Vector3.ZERO
		m.ev(&"ledge_leap", {"side": side})
		m.setState(m.S.LEDGE_LEAP)
		return true
	return false

func _leap_point(from: Vector3, velocity: Vector3, age: float, duration: float) -> Vector3:
	return from + velocity * age - Vector3.UP * (0.5 * m.tuning.gravity * age * age) + ledge_normal * (0.10 * sin(PI * age / duration))

func tick_ledge_leap(dt: float, drop: bool) -> void:
	var body: CharacterBody3D = m.body
	if drop or not Ledge.still_there(m, _next_edge):
		body.velocity = _leap_velocity - Vector3.UP * (m.tuning.gravity * _leap_elapsed)
		release_ledge()
		return
	_leap_elapsed = minf(_leap_time, _leap_elapsed + dt)
	leap_progress = _leap_elapsed / _leap_time
	if not Ledge.move_to(body, _leap_point(_leap_from, _leap_velocity, _leap_elapsed, _leap_time)):
		body.velocity = Vector3.DOWN * 1.15
		release_ledge()
	elif leap_progress >= 1.0:
		_set_edge(_next_edge)
		_next_edge = {}
		grab_timer = m.tuning.ledge_catch_duration
		catch_progress = 1.0
		_retry_at = m.clock + 0.16
		m.ev(&"ledge_grab", {"y": ledge_lip.y})
		m.setState(m.S.LEDGE_HANG)


func _begin_pullup() -> bool:
	var target := Ledge.landing(m, _held_edge)
	if not target.is_finite(): return false
	var body: CharacterBody3D = m.body
	var start := body.global_position
	var crest := Vector3(start.x, target.y + Ledge.CLEARANCE, start.z)
	if not Ledge.clear(body, start, crest) or not Ledge.clear(body, crest, target + Vector3.UP * Ledge.CLEARANCE): return false
	pullup_start = start
	_pull_crest = crest
	_pull_landing = target
	pullup_progress = 0.0
	m.ev(&"ledge_pullup", {})
	m.setState(m.S.LEDGE_PULLUP)
	return true

func tick_ledge_pullup(delta: float, forward_input: float, crouch_pressed: bool) -> void:
	var body: CharacterBody3D = m.body
	if crouch_pressed or not Ledge.still_there(m, _held_edge):
		release_ledge()
		return
	pullup_progress = minf(1.0, pullup_progress + delta / m.tuning.ledge_pullup_duration)
	var k := pullup_progress
	body.velocity = Vector3.ZERO
	if k < 0.93:
		var up := smoothstep(0.10, 0.65, k)
		var across := smoothstep(0.65, 0.91, k)
		var at := pullup_start.lerp(_pull_crest, up).lerp(_pull_landing + Vector3.UP * Ledge.CLEARANCE, across)
		if not Ledge.move_to(body, at): release_ledge()
	else:
		# Refresh CharacterBody3D's real floor contact instead of setting GROUND
		# above thin air. If W is still held, hand off to forward movement during
		# the last 12 cm; with just a jump press, settle in place.
		var snap := body.floor_snap_length
		body.floor_snap_length = 0.0
		body.velocity = Vector3.DOWN * 1.65
		if forward_input > 0.5 and m.fwd().dot(ledge_normal) < -0.5:
			body.velocity -= ledge_normal * 2.5
		m.move()
		body.floor_snap_length = snap
		if body.is_on_floor():
			m.air_peak_y = body.global_position.y
			m.setState(m.S.GROUND)
		elif body.global_position.y < _pull_landing.y - 0.06:
			release_ledge()


# ============================================================ helpers

func check_wall_min_height(hit_pos: Vector3, wall_n: Vector3, min_h: float) -> bool:
	var origin: Vector3 = Vector3(hit_pos.x, m.body.global_position.y + min_h * 0.85, hit_pos.z) + wall_n * 0.35
	return not m.raycast(origin, origin - wall_n * 0.75).is_empty()


func is_ground_close(max_dist: float) -> bool:
	var base: Vector3 = m.body.global_position
	return not m.raycast(base + Vector3(0.0, 0.1, 0.0), base - Vector3(0.0, max_dist, 0.0)).is_empty()
