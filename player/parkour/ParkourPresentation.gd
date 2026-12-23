extends RefCounted
## Chooses body acting, never movement/camera. Empty name means keep the ordinary gait.
## One-shots cannot outlive their owning motor state. Driven actions follow physical progress.
const S := ParkourMotor.S
const V := ParkourWalls.VKind
const LIBRARY_PATH := "res://assets/models/courier/anim/TravelActions.tres"
const SLIDE_EXIT_TIME := 0.18
const REBOUND_TIME := 0.25
var phase := -1.0 # normalized sample, -1 = normal playback
var rate := 1.0
var _one := ""
var _owner := -1
var _remaining := 0.0
var _rebound := false
var _was_pipe := false
var _pipe_age := 0.0
var _previous_state := -1
var _slide_exit_grace := 0.0

var _lock_angle := 0.0
var _lock_weight := 0.0
var body_offset_yaw := 0.0
var pipe_reach := 0.0

func reset() -> void:
	_one = ""; _remaining = 0.0; _previous_state = -1; _was_pipe = false
	_slide_exit_grace = 0.0
	_lock_weight = 0.0; body_offset_yaw = 0.0; pipe_reach = 0.0
	phase = -1.0; rate = 1.0

func _hold(clip: String, state: int, duration: float) -> void:
	_one = clip; _owner = state; _remaining = duration
	_rebound = false

func on_move(event: StringName, info: Dictionary, m: ParkourMotor) -> void:
	match event:
		&"wall_rebound":
			var normal: Vector3 = info.normal
			var side := normal.dot(m.right())
			var clip := "travel/KickAway"
			if absf(side) > 0.6:
				clip = "pov/WallRun_Jump_L" if side > 0.0 else "pov/WallRun_Jump_R"
			_hold(clip, S.AIR, REBOUND_TIME)
			_rebound = true
		&"wallrun_jump":
			_hold("pov/WallRun_Jump_L" if m.walls.wall_side < 0 else "pov/WallRun_Jump_R", S.AIR, .42)
		&"wallclimb_kick_180", &"ledge_kick_back": _hold("travel/KickAway", S.AIR, .34)
		&"landing":
			var drop := float(info.get("drop_height", 0.0))
			if drop > .48:
				# Resume the running gait on the first stride after a light landing.
				var running := m.hspeed() >= m.tuning.speed_run and drop < m.tuning.roll_min_drop_height
				_hold("travel/SoftLand", S.GROUND, .13 if running else .25)

func _face_contact(p: CharacterBody3D, normal: Vector3, dt: float) -> void:
	var yaw := p.global_rotation.y
	if normal.length_squared() > .25:
		# Facing the surface is independent of turning one's eyes away from it.
		var contact_yaw := atan2(normal.x, normal.z)
		if _lock_weight <= 0.001: _lock_angle = contact_yaw
		else: _lock_angle = lerp_angle(_lock_angle, contact_yaw, 1.0-exp(-30.0*dt))
		_lock_weight = move_toward(_lock_weight, 1.0, dt*8.0)
	else: _lock_weight = move_toward(_lock_weight, 0.0, dt*5.5)
	body_offset_yaw = angle_difference(yaw, _lock_angle) * smoothstep(0.0, 1.0, _lock_weight)

func roll_phase(m: ParkourMotor) -> float:
	var since_tick := (Engine.get_physics_interpolation_fraction() - 1.0) * m.body.get_physics_process_delta_time()
	return clampf((m.roll_elapsed + since_tick) / maxf(0.001, m.tuning.roll_duration), 0.0, 1.0)


func choose(p, m: ParkourMotor, dt: float, body_offset_y := 0.0) -> String:
	phase = -1.0; rate = 1.0
	var st := m.state
	var w := m.walls
	if p._recovering or p.spectator_mode or GameManager.is_modal_open():
		reset(); return ""
	var ride = p._downpipe
	var pipe: Node3D = ride.active if ride.engaged and is_instance_valid(ride.active) else null
	if pipe != null and (not pipe.is_inside_tree() or pipe.is_queued_for_deletion()): pipe = null
	var normal := Vector3.ZERO
	if pipe != null:
		var point: Vector3 = pipe.bottom_point()
		var radial: Vector3 = p.global_position - point
		normal = Vector3(radial.x,0.0,radial.z).normalized()
	elif st in [S.LEDGE_HANG, S.LEDGE_PULLUP, S.LEDGE_DESCEND, S.LEDGE_LEAP]: normal = w.ledge_normal
	elif st == S.WALLCLIMB and not (w.has_turned or w.turn_180_active): normal = w.wall_normal
	_face_contact(p, normal, dt)
	pipe_reach = move_toward(pipe_reach, 1.0 if pipe != null else 0.0, dt*(5.5 if pipe != null else 6.5))
	if pipe != null:
		_pipe_age = _pipe_age+dt if _was_pipe else 0.0
		_was_pipe = true; _previous_state = st; _one = ""
		if ride.exiting_top:
			phase = smoothstep(0.0,1.0,ride.top_exit_progress); return "travel/PipeOpen"
		if _pipe_age < .30: return "travel/PipeCatch"
		if ride.ascending:
			# Sample the same height the rendered body uses. With raw physics
			# distance the planted hand slid when the interpolation lag changed.
			var visible_distance := maxf(0.0, ride.climb_distance + body_offset_y)
			phase = fposmod(visible_distance / ride.CLIMB_CYCLE, 1.0)
			return "travel/PipeClimb"
		rate = lerpf(.65,1.25,clampf(float(ride.speed)/10.0,0.0,1.0)); return "travel/PipeSlide"
	if _was_pipe:
		_was_pipe = false
		if st == S.GROUND and not ride.finished_top: _hold("travel/PipeBrake", S.GROUND, .26)
		elif st == S.AIR: _hold("travel/PipePush" if p.velocity.y>1.0 else "travel/PipeOpen", S.AIR, .26)
	elif _previous_state in [S.LEDGE_HANG, S.LEDGE_PULLUP, S.LEDGE_DESCEND, S.LEDGE_LEAP] and st == S.AIR and _one != "travel/KickAway": _hold("travel/LetGo", S.AIR, .22)
	elif _previous_state == S.SLIDE and st == S.GROUND and not Input.is_action_pressed(&"crouch"):
		# The motor may have ended the slide this tick while the courier still has
		# its crouch flag. Stand clearance is known on the following physics tick.
		_slide_exit_grace = .12
	if _slide_exit_grace > 0.0:
		if st != S.GROUND or Input.is_action_pressed(&"crouch"):
			_slide_exit_grace = 0.0
		elif not p.crouching:
			_hold("pov/Slide_Exit", S.GROUND, SLIDE_EXIT_TIME)
			_slide_exit_grace = 0.0
		else:
			_slide_exit_grace = maxf(0.0, _slide_exit_grace - dt)
	_previous_state = st
	if p._grapple_active:
		_one = ""; phase = p._grapple_t; return "travel/Hook"
	if p._mantle_active:
		_one = ""; phase = p._mantle_t; return "travel/Heave"
	if is_instance_valid(p._ladder):
		_one = ""; phase = fposmod(p._ladder.to_local(p.global_position + Vector3.UP * body_offset_y).y / .60, 1.0); return "travel/Ladder"
	if _one != "":
		if _owner == st and _remaining > 0.0:
			if _rebound:
				# Restart even if the previous kick used the same clip.
				phase = 1.0 - _remaining / REBOUND_TIME
			elif _one == "pov/Slide_Exit":
				if p.crouching:
					_one = ""
					return ""
				phase = 1.0 - _remaining / SLIDE_EXIT_TIME
			_remaining -= dt
			return _one
		_one = ""
	if m.turn_180_active and st in [S.GROUND,S.AIR]:
		phase = clampf(m.turn_180_elapsed / m.turn_180_duration,0.0,1.0); return "travel/Pivot"
	match st:
		S.AIR:
			if m.is_coiling: return "travel/Coil"
			if p.velocity.y < -1.6: return "travel/Fall"
			return "" # _view_clip maps Jump_Start / Jump to the authored rise / float
		S.DODGE: return "travel/Dodge_L" if m.dodge_sign<0.0 else "travel/Dodge_R"
		S.WALLRUN: rate = clampf(m.hspeed()/6.3,.72,1.30) # keep original wall-side contact
		S.WALLCLIMB:
			if w.turn_180_active or w.has_turned:
				phase=clampf(w.turn_elapsed/m.tuning.wallclimb_turn_180_duration,0.0,.999); return "travel/ClimbTurn"
			rate=clampf(absf(p.velocity.y)/4.5,.65,1.35); return "travel/Climb"
		S.LEDGE_HANG:
			if w.catch_progress < 1.0:
				phase = w.catch_progress; return "travel/Catch"
			if w.transfer_active:
				phase = 1.0 - w.transfer_progress if w.transfer_down else w.transfer_progress
				return "travel/LedgeReach_L" if w.transfer_lead_left else "travel/LedgeReach_R"
			if w.shimmy_active:
				phase=w.shimmy_progress
				# Actual motion vector, not input label (ledge tangent depends on outward normal).
				var right := Vector3(normal.z,0.0,-normal.x)
				return "travel/Shimmy_R" if w.ledge_normal.cross(Vector3.UP).dot(right)*w.shimmy_dir > 0.0 else "travel/Shimmy_L"
			return "travel/Hang"
		S.LEDGE_PULLUP: phase=w.pullup_progress; return "travel/LedgeMantle"
		S.LEDGE_DESCEND: phase=w.descend_pose(); return "travel/LedgeMantle"
		S.LEDGE_LEAP:
			phase = w.leap_progress
			return "travel/LedgeLeap_L" if w.leap_left else "travel/LedgeLeap_R"
		S.VAULT:
			phase=clampf(w.vault_elapsed/w.vault_duration,0.0,1.0)
			match w.vault_kind:
				V.STEP_UP_FAST, V.STEP_UP_SLOW: return "travel/Step"
				V.VAULT_OVER: return "travel/VaultOver"
				V.VAULT_ONTO: return "travel/VaultOnto"
				_: return "travel/VaultHigh"
		S.ROLL:
			# Match the interpolated physical tick used by the existing camera roll.
			phase = roll_phase(m)
		S.HARD_LANDING:
			phase=clampf(m.hard_landing_elapsed/m.tuning.hard_landing_duration,0.0,1.0); return "travel/Brace"
	return ""
