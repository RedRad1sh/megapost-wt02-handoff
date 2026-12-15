extends RefCounted
## A supported passenger and the cabin share a moving frame, including short
## jumps inside it. Keep the courier upright and the motor velocity relative.
## The train's swept envelope is cleared by ExpressPlan. Never attach by proximity.
var coach: AnimatableBody3D
var _pose: Transform3D
var _bounds: AABB
var _tick := -1

func reset() -> void:
	coach = null
	_tick = -1

func _contact(body: CharacterBody3D) -> void:
	for i in body.get_slide_collision_count():
		var hit := body.get_slide_collision(i)
		if hit.get_normal().dot(body.up_direction) < 0.7:
			continue
		var floor_body := hit.get_collider()
		if floor_body is AnimatableBody3D and floor_body.has_meta(&"coach_bounds"):
			coach = floor_body
			_bounds = coach.get_meta(&"coach_bounds")
			_pose = coach.global_transform
			_tick = Engine.get_physics_frames()
		else:
			reset()
		return

# Returns the vertical displacement of the reference frame for fall tracking.
func move(body: CharacterBody3D) -> float:
	var tick := Engine.get_physics_frames()
	if is_instance_valid(coach) and tick == _tick + 1:
		var local := _pose.basis.transposed() * (body.global_position - _pose.origin)
		var now := coach.global_transform
		var shift := now * local - body.global_position
		var dt := body.get_physics_process_delta_time()
		# A warp, skipped step or despawn must never pull a player back aboard.
		if _bounds.has_point(local) and shift.length() <= 50.0 * dt:
			_pose = now
			_tick = tick
			body.global_position += shift
			# Godot otherwise moves us a second time, and on takeoff adds up
			# to 38 m/s to the motor, which survives touchdown as sprint speed.
			var layers := body.platform_floor_layers
			var leave := body.platform_on_leave
			body.platform_floor_layers = 0
			body.platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
			body.move_and_slide()
			body.platform_floor_layers = layers
			body.platform_on_leave = leave
			if not _bounds.has_point(now.basis.transposed() * (body.global_position - now.origin)):
				# Convert to world velocity once, only when actually leaving.
				if not body.is_on_floor():
					body.velocity += shift / dt
				reset()
			elif body.is_on_floor():
				_contact(body)
			return shift.y
	reset()
	body.move_and_slide()
	if body.is_on_floor():
		_contact(body)
	return 0.0
