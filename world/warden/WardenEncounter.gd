extends Node
## Наблюдение и защита поста. Только receive_courier_strike назначает противника.

const T := preload("res://world/warden/WardenTuning.gd")
const Steer := preload("res://world/warden/WardenSteering.gd")
const Footing := preload("res://world/warden/WardenFooting.gd")
const Unit := preload("res://addons/megapost_warden/Warden.gd")

enum Order { COMMIT, MELEE, PULSE, CHASE, SEARCH, AIM, RETURN, PATROL }
const STATES := [&"commit", &"melee", &"pulse", &"chase", &"search", &"aim", &"return", &"patrol"]

var site: Dictionary
var actor: Unit
var target: CharacterBody3D
var tactical_state: StringName = &"patrol"
enum Attention { NONE, LISTEN, INSPECT, RELEASE }
var _attention := Attention.NONE
var _hidden := 0.0
var _eye_time := 0.0
var _watch_left := 0.0
var _alert_left := 0.0
var _witness: CharacterBody3D
var _gm: Node
var _home: Vector3
var _footing := Footing.new()
var _eyes_ignore: Array[RID] = []
var _route_ignore: Array[RID] = []
var _goal := Vector3.INF
var _look := Vector3.INF
var _last_seen := Vector3.INF
var _visible := false
var _seen_age := 0.0
var _sight_left := 0.0
var _think_left := 0.0
var _melee_left := 0.0
var _pulse_left := 0.0
var _reaction_left := 0.0
var _patrol_pause := 0.7
var _patrol_sign := 1.0
var _returning := false
var _fast := false
var _strike_index := 0
var _yaw_home := 0.0
var _detour := Vector3.INF
var _detour_left := 0.0
var _path_step := Vector2.INF
var _path_end := Vector2.INF
var _path_left := 0.0
var _close_to := Vector2.INF


func _ready() -> void:
	process_physics_priority = -10
	actor = get_parent() as Unit
	_home = site.origin
	_footing.setup(site)
	_yaw_home = actor.rotation.y
	_gm = get_node_or_null("/root/GameManager")
	_eyes_ignore = [actor.get_rid()]
	_route_ignore = [actor.get_rid()]
	actor.walk_speed = T.PATROL_SPEED
	actor.run_speed = T.CHASE_SPEED
	actor.walk_acceleration = 4.0
	actor.run_acceleration = T.RUN_ACCEL
	actor.stop_deceleration = T.BRAKE
	actor.target_turn_speed = rad_to_deg(T.TURN_SPEED)
	actor.sprint_clip_rate = T.SPRINT_CLIP_RATE
	actor.melee_clip_rate = T.MELEE_CLIP_RATE
	actor.palm_clip_rate = T.PALM_CLIP_RATE
	actor.hit_clip_rate = T.HIT_CLIP_RATE
	actor.pulse_range = T.PALM_RANGE
	actor.palm_lock_on_release = true
	actor.mobile_palm = true
	actor.constrain_step = _footing.constrain_step
	actor.add_to_group(&"warden_781")
	actor.action_cue.connect(_on_action_cue)
	actor.palm_fired.connect(_on_palm_fired)


func set_awake(on: bool) -> void:
	if is_physics_processing() == on: return
	set_physics_process(on)
	_think_left = 0.0
	if not on:
		_end_watch()
		_clear_target()
		actor.halt_drive()


func _end_watch() -> void:
	if _attention != Attention.NONE:
		_watch_left = T.WATCH_COOLDOWN
		_patrol_pause = 0.75
	_attention = Attention.NONE
	_witness = null
	actor.meet_eyes = false
	_eye_time = 0.0
	_hidden = 0.0
	_look = Vector3.INF
	actor.interrupt_watch()
	actor.clear_look_target()


func _courier_eyes(person: CharacterBody3D) -> Vector3:
	var head := person.get_node_or_null("Head") as Node3D
	return head.global_position if head != null else person.global_position + Vector3.UP * 1.55


func _can_observe(person: CharacterBody3D) -> bool:
	if not is_instance_valid(person) or not person.is_inside_tree() or person.is_queued_for_deletion():
		return false
	if not person.is_in_group(&"player_courier") or person.collision_layer == 0: return false
	var from := actor.global_position + Vector3.UP * 2.0
	var to := _courier_eyes(person)
	var offset := to - from
	if offset.length_squared() > T.NOTICE_RADIUS * T.NOTICE_RADIUS: return false
	var view := Steer.flat(actor.global_basis.z).dot(Steer.flat(offset).normalized())
	if view < (0.20 if _attention == Attention.NONE else -0.18): return false
	var q := PhysicsRayQueryParameters3D.create(from, to, actor.pulse_mask, _eyes_ignore)
	q.hit_from_inside = true
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.get("collider") == person


func _meet_eyes() -> void:
	# Only the camera of the visible courier can elicit a stare.
	var cam := _witness.get_node_or_null("Head/Camera3D") as Camera3D
	var direct := false
	if _attention == Attention.INSPECT and cam != null:
		var eye := actor.global_position + Vector3.UP * 2.02 + actor.global_basis.z * 0.18
		direct = -cam.global_basis.z.dot(cam.global_position.direction_to(eye)) >= 0.988
	_eye_time = _eye_time + T.THINK_STEP if direct else 0.0
	actor.meet_eyes = _eye_time >= 0.45


func _gesture(stage: Attention) -> void:
	_eye_time = 0.0
	actor.meet_eyes = false
	_attention = stage
	_goal = Vector3.INF
	_fast = false
	_detour_left = 0.0
	_path_left = 0.0
	tactical_state = [&"patrol", &"listen", &"inspect", &"release"][stage]
	if stage == Attention.RELEASE:
		actor.interrupt_watch()
		actor.clear_look_target()
		_look = Vector3.INF
	actor.perform(Unit.WATCH[stage - 1])


func _observe() -> bool:
	if _has_target() or _returning or _watch_left > 0.0: return false
	if _attention == Attention.NONE:
		if actor.is_action_busy() or not actor.is_on_floor(): return false
		var nearest := INF
		for node in get_tree().get_nodes_in_group(&"player_courier"):
			var candidate := node as CharacterBody3D
			if not _can_observe(candidate): continue
			var sq := actor.global_position.distance_squared_to(candidate.global_position)
			if sq < nearest:
				nearest = sq
				_witness = candidate
		if not is_instance_valid(_witness): return false
		_gesture(Attention.LISTEN)
	if _attention == Attention.RELEASE:
		if actor.is_watching(): return true
		_end_watch()
		return false
	if _can_observe(_witness):
		_hidden = 0.0
		_look = _courier_eyes(_witness)
		_meet_eyes()
		actor.set_look_target(_look, false)
	else:
		# Hold the last visible point during the grace period.
		_hidden += T.THINK_STEP
		_eye_time = 0.0
		actor.meet_eyes = false
	if _hidden >= T.OCCLUSION_GRACE:
		_gesture(Attention.RELEASE)
	elif not actor.is_watching():
		if _attention == Attention.LISTEN and _hidden == 0.0 and actor.global_position.distance_to(_witness.global_position) <= T.INSPECT_RADIUS:
			_gesture(Attention.INSPECT)
		else:
			_gesture(Attention.RELEASE)
	return true


func receive_courier_strike(courier: CharacterBody3D) -> void:
	if not is_instance_valid(courier) or not courier.is_in_group(&"player_courier"):
		return
	if actor.is_defeated or not is_physics_processing():
		return
	var first := not is_instance_valid(target)
	if _attention != Attention.NONE: _end_watch()
	_alert_left = T.ALERT_TIME
	target = courier
	_route_ignore = [actor.get_rid(), target.get_rid()]
	_last_seen = target.global_position
	_seen_age = 0.0
	_sight_left = 0.0
	_think_left = 0.0
	_returning = true
	if first or _reaction_left <= 0.0:
		actor.halt_drive()
		actor.perform(&"Hit_Chest")
		_reaction_left = T.HIT_GUARD
		_melee_left = maxf(_melee_left, 0.28)
	if first:
		_pulse_left = maxf(_pulse_left, 0.9)
		if is_instance_valid(_gm) and _gm.has_signal(&"status_message"):
			_gm.emit_signal(&"status_message", "Надзиратель 781: тревога")


func _physics_process(dt: float) -> void:
	if actor.is_queued_for_deletion() or actor.is_defeated:
		return
	if actor.global_position.y < _home.y - 0.45:
		_end_watch()
		_clear_target()
		actor.halt_drive()
		actor.global_position = _home + Vector3.UP * 0.04
		actor.rotation.y = _yaw_home
		actor.velocity = Vector3.ZERO
		actor.reset_physics_interpolation()
		return
	if _modal():
		if actor.is_casting_palm():
			actor.cancel_palm()
		actor.set_move_input(Vector2.ZERO)
		_think_left = 0.0
		return
	_watch_left -= dt
	_alert_left -= dt
	_melee_left -= dt
	_pulse_left -= dt
	_reaction_left -= dt
	_patrol_pause -= dt
	_detour_left -= dt
	_path_left -= dt
	_sight_left -= dt
	if _has_target():
		_seen_age += dt
		if _alert_left <= 0.0: _clear_target()
	elif _last_seen != Vector3.INF:
		_clear_target()
	if actor.is_casting_palm():
		if not _visible or not _valid_target() or actor.global_position.distance_to(_target_point()) > T.PALM_RANGE + 1.0:
			actor.cancel_palm()
		else:
			actor.update_palm_target_offset(_target_offset())
	_think_left -= dt
	if _think_left <= 0.00001:
		_think_left = T.THINK_STEP
		_perceive()
		_choose()
	_drive(dt)


func _perceive() -> void:
	if not _valid_target():
		# Grapple briefly removes the courier's collision layer. Lose sight, not memory.
		_visible = false
		if _seen_age >= T.SEARCH_TIME:
			_clear_target()
		return
	if _sight_left <= 0.00001:
		_sight_left = T.SIGHT_STEP
		var saw := _visible
		_visible = _line_of_sight()
		if _visible:
			_last_seen = target.global_position
			_seen_age = 0.0
		if _visible != saw:
			_detour_left = 0.0
	if _seen_age >= T.SEARCH_TIME:
		_clear_target()


func _choose() -> void:
	if _observe(): return
	var live := _valid_target()
	var visible := live and _visible
	var horizontal := INF
	var distance := INF
	var close_height := false
	_close_to = Vector2.INF
	if visible:
		var feet := target.global_position
		var here := Steer.flat(actor.global_position)
		var there := Steer.flat(feet)
		var offset := there - here
		horizontal = offset.length()
		distance = actor.global_position.distance_to(_target_point())
		close_height = absf(feet.y - actor.global_position.y) <= 1.18
		if horizontal > T.CLOSE_DISTANCE + 0.15:
			var trailing := there - offset.normalized() * (T.CLOSE_DISTANCE if close_height else 0.0)
			var place := _footing.project(trailing)
			if here.distance_squared_to(place) > 0.07:
				_close_to = place
	# Movement and a mobile pulse may run together. Melee always owns the pose.
	if actor.is_drive_locked():
		execute_order(Order.COMMIT)
		return
	if visible and close_height and not actor.is_casting_palm() and _melee_left <= 0.0 and horizontal <= T.LUNGE_DISTANCE:
		if execute_order(Order.MELEE): return
	if _close_to != Vector2.INF:
		execute_order(Order.CHASE)
	elif _has_target() and not visible and _last_seen != Vector3.INF:
		execute_order(Order.SEARCH)
	elif visible:
		execute_order(Order.AIM)
	elif _returning:
		execute_order(Order.RETURN)
	else:
		execute_order(Order.PATROL)
	if visible and _pulse_left <= 0.0 and distance <= T.PALM_RANGE and distance >= T.PALM_MIN:
		if not close_height or distance >= T.PALM_ON_DECK or _close_to == Vector2.INF:
			execute_order(Order.PULSE)


func execute_order(order: int) -> bool:
	# A palm pulse never changes the primary order.
	if order == Order.PULSE:
		return _pulse()
	var next: StringName = STATES[order]
	if next != tactical_state:
		_detour_left = 0.0
		_path_left = 0.0
	tactical_state = next
	_goal = Vector3.INF
	_look = Vector3.INF
	_fast = false
	match order:
		Order.COMMIT:
			pass
		Order.MELEE:
			return _melee()
		Order.CHASE:
			_goal = _waypoint(Vector3(_close_to.x, _home.y, _close_to.y))
			_look = _target_point()
			_fast = true
		Order.SEARCH:
			_goal = _waypoint(_last_seen)
			_look = _last_seen + Vector3(sin(_seen_age * 3.5) * 3.0, 1.15, cos(_seen_age * 3.5) * 3.0)
			_fast = actor.global_position.distance_to(_goal) > 5.0
		Order.AIM:
			_look = _target_point()
		Order.RETURN:
			if Steer.flat(_home - actor.global_position).length() < 0.50:
				_returning = false
				_patrol_pause = 0.7
			else:
				_goal = _waypoint(_home)
		Order.PATROL:
			var end := _home + (site.axis as Vector3) * float(site.half_patrol) * _patrol_sign
			if _patrol_pause <= 0.0:
				if Steer.flat(end - actor.global_position).length() < 0.32:
					_patrol_pause = T.PATROL_PAUSE
					_patrol_sign *= -1.0
				else:
					_goal = _waypoint(end)
			else:
				_look = actor.global_position + actor.global_basis.z * 4.0 + Vector3.UP * 1.6
	return true


func _melee() -> bool:
	_look = _target_point()
	if Steer.flat(actor.global_basis.z).dot(Steer.flat(target.global_position - actor.global_position).normalized()) < 0.91:
		return true
	if not actor.is_on_floor():
		return false
	var dist := Steer.flat(actor.global_position - target.global_position).length()
	var clip: StringName = T.LUNGE if dist > T.SWING_DISTANCE else (T.HEAVY if _strike_index % 3 == 2 else T.SWEEP)
	actor.halt_drive()
	if actor.perform(clip):
		_strike_index += 1
		_melee_left = actor.anim_length(clip) / T.MELEE_CLIP_RATE + (0.56 if clip == T.HEAVY else 0.33)
		return true
	return false


func _pulse() -> bool:
	if actor.is_action_busy():
		return false
	var direction := Steer.flat(_target_point() - actor.global_position)
	if direction.length_squared() > 0.08 and Steer.flat(actor.global_basis.z).dot(direction.normalized()) < 0.93:
		return false
	if actor.fire_at_node(target, _target_offset()):
		_pulse_left = T.PALM_COOLDOWN
		return true
	return false


func _waypoint(wanted: Vector3) -> Vector3:
	var here := Steer.flat(actor.global_position)
	var there := _footing.project(Steer.flat(wanted))
	if _path_left <= 0.0 or _path_step.distance_squared_to(here) < 0.30 or _path_end.distance_squared_to(there) > 3.0:
		_path_step = _footing.next_point(here, there)
		_path_end = there
		_path_left = 0.13
	var goal := Vector3(_path_step.x, actor.global_position.y, _path_step.y)
	if _detour_left <= 0.0 or (_detour != Vector3.INF and Steer.flat(_detour - actor.global_position).length_squared() < 0.12):
		var route := Steer.detour(actor, goal, _footing, _route_ignore)
		_detour = route if not route.is_equal_approx(goal) else Vector3.INF
		_detour_left = 0.10 if _detour == Vector3.INF else 0.30
	return _detour if _detour != Vector3.INF else goal


func _drive(dt: float) -> void:
	if actor.is_watching() and _look != Vector3.INF:
		# The head leads. Turn the torso only when the observer leaves the centre.
		var toward := Steer.flat(_look - actor.global_position).normalized()
		if actor.elapsed > 0.46 and Steer.flat(actor.global_basis.z).dot(toward) < 0.93:
			Steer.turn(actor, _look, dt, 0.82)
		return
	if actor.is_drive_locked():
		return
	var d := Steer.flat(_goal - actor.global_position) if _goal != Vector3.INF else Vector2.ZERO
	if d.length_squared() < 0.04:
		actor.set_move_input(Vector2.ZERO)
		if _look != Vector3.INF:
			Steer.turn(actor, _look, dt, T.TURN_SPEED if _valid_target() else 1.9)
			actor.set_look_target(_look, false)
		else:
			actor.clear_look_target()
		return
	var dist := d.length()
	var heading := Steer.turn(actor, _goal, dt, T.TURN_SPEED if _fast else 2.4)
	var rate := clampf((dist - 0.06) * 1.6, 0.0, 1.0)
	if _fast:
		rate = clampf(sqrt(2.0 * T.BRAKE * maxf(0.0, dist - 0.06)) / T.CHASE_SPEED, 0.0, 1.0)
	actor.set_move_world(Vector3(d.x, 0.0, d.y).normalized() * rate * smoothstep(0.66, 0.94, heading), _fast and heading > 0.95)
	if _look != Vector3.INF:
		actor.set_look_target(_look, false)
	else:
		actor.clear_look_target()


func _on_action_cue(clip: StringName) -> void:
	if not T.STRIKE_RANGE.has(clip) or not _valid_target() or _modal():
		return
	var offset := target.global_position - actor.global_position
	var flat := Steer.flat(offset)
	var limit: float = T.STRIKE_RANGE[clip]
	if absf(offset.y) > 1.2 or flat.length() > limit or Steer.flat(actor.global_basis.z).dot(flat.normalized()) < T.MELEE_ARC_DOT:
		return
	if _line_of_sight() and target.has_method("on_warden_hit"):
		target.call("on_warden_hit", &"melee")


func _on_palm_fired(_from: Vector3, _to: Vector3, collider: Object) -> void:
	if _valid_target() and not _modal() and collider == target and target.has_method("on_warden_hit"):
		target.call("on_warden_hit", &"palm")


func _has_target() -> bool:
	return is_instance_valid(target) and target.is_inside_tree() and not target.is_queued_for_deletion()


func _valid_target() -> bool:
	return _has_target() and target.collision_layer != 0


func _target_offset() -> Vector3:
	if target.has_method(&"warden_aim_offset"):
		return target.call(&"warden_aim_offset")
	return Vector3.UP * 1.02


func _target_point() -> Vector3:
	return target.to_global(_target_offset())


func _line_of_sight() -> bool:
	var from := actor.global_position + Vector3.UP * 1.58
	var to := _target_point()
	if from.distance_squared_to(to) > (T.PALM_RANGE + 2.0) ** 2:
		return false
	var ray := PhysicsRayQueryParameters3D.create(from, to, actor.pulse_mask, _eyes_ignore)
	ray.hit_from_inside = true
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.get("collider") == target


func _clear_target() -> void:
	if actor.is_casting_palm():
		actor.cancel_palm()
	target = null
	_route_ignore = [actor.get_rid()]
	_last_seen = Vector3.INF
	_seen_age = 0.0
	_sight_left = 0.0
	_visible = false
	_detour = Vector3.INF
	_detour_left = 0.0
	_path_left = 0.0
	_goal = Vector3.INF
	_look = Vector3.INF
	actor.clear_look_target()


func _modal() -> bool:
	return is_instance_valid(_gm) and _gm.has_method(&"is_modal_open") and bool(_gm.call("is_modal_open"))

