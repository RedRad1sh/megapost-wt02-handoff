extends CharacterBody3D
## Standalone keyboard/mouse controller. All distances are in metres.
signal movement_changed(state: StringName)

@export var mouse_sensitivity := 0.0022
## Инверсия мыши по вертикали — настройка из меню (GameSettings).
@export var invert_y := false
@export var capture_mouse_on_start := true
@export var allow_inspection_view := true
@export_range(0.0, 1.0, 0.05) var camera_motion := 0.65
@export var walk_speed := 3.5
@export var run_speed := 7.8
@export var jump_speed := 6.2
@export var gravity := 18.0
## Optional in-place clips targeting the same skeleton and bone paths as Courier.glb.
@export var wall_animations: AnimationLibrary

const STAND_HEIGHT := 1.80
const LOW_HEIGHT := 1.05
const ROLL_TIME := 0.70
const SLIDE_TIME := 1.12
const WALL_TIME := 1.25
const WALL_KICK_TIME := 0.46
const LOOP_CLIPS := ["Idle", "Walk", "Run", "CrouchIdle", "CrouchWalk", "WallRun_L", "WallRun_R", "Slide", "NinjaJump_Idle"]

var state: StringName = &"Idle"
var inspection := false
var state_age := 0.0
var wall_side := 0
var _pitch := 0.0
var _phase := 0.0
var _direction := Vector3.FORWARD
var _wall_normal := Vector3.ZERO
var _spent_wall := Vector3.ZERO
var _queued_jump := false
var _queued_roll := false
var _queued_slide := false
var _grounded_previous := false
var _standing_shape := CapsuleShape3D.new()
var _left_shoulder := -1
var _right_shoulder := -1
var _clip := ""
@onready var collision: CollisionShape3D = $Collision
@onready var eye: Node3D = $Eye
@onready var camera: Camera3D = $Eye/Camera3D
@onready var rig: Node3D = $Rig
@onready var skeleton: Skeleton3D = $Rig/Armature/Skeleton3D
@onready var player: AnimationPlayer = $Rig/AnimationPlayer


func _ready() -> void:
	_standing_shape.radius = (collision.shape as CapsuleShape3D).radius
	_standing_shape.height = STAND_HEIGHT
	_left_shoulder = skeleton.find_bone("upperarm_l")
	_right_shoulder = skeleton.find_bone("upperarm_r")
	for clip_name in LOOP_CLIPS:
		player.get_animation(clip_name).loop_mode = Animation.LOOP_LINEAR
	if wall_animations != null:
		var overrides := AnimationLibrary.new()
		for clip_name in ["WallRun_L", "WallRun_R", "WallRun_Jump_L", "WallRun_Jump_R"]:
			if wall_animations.has_animation(clip_name):
				var clip := wall_animations.get_animation(clip_name).duplicate() as Animation
				clip.loop_mode = Animation.LOOP_NONE if "Jump" in clip_name else Animation.LOOP_LINEAR
				overrides.add_animation(clip_name, clip)
		player.add_animation_library(&"wall_override", overrides)
	if capture_mouse_on_start:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	set_inspection(false)
	_play("Idle")


func set_inspection(enabled: bool) -> void:
	inspection = enabled
	$Rig/Armature/Skeleton3D/Mannequin.visible = enabled
	$Rig/Armature/Skeleton3D/POV_Arms.visible = not enabled
	camera.position = Vector3(0.60, 0.22, 2.85) if enabled else Vector3.ZERO
	camera.rotation.x = -0.16 if enabled else 0.0


func _down(action: StringName, key: Key) -> bool:
	return Input.is_action_pressed(action) if InputMap.has_action(action) else Input.is_physical_key_pressed(key)


func _pressed(event: InputEvent, action: StringName, key: Key) -> bool:
	if InputMap.has_action(action):
		return event.is_action_pressed(action)
	return event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == key


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _pressed(event, &"pov_release_mouse", KEY_ESCAPE):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * mouse_sensitivity)
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity * (-1.0 if invert_y else 1.0), -1.30, 1.30)
	if allow_inspection_view and _pressed(event, &"pov_inspect", KEY_F3):
		set_inspection(not inspection)
	_queued_jump = _queued_jump or _pressed(event, &"pov_jump", KEY_SPACE)
	_queued_roll = _queued_roll or _pressed(event, &"pov_roll", KEY_Q)
	_queued_slide = _queued_slide or _pressed(event, &"pov_crouch", KEY_CTRL)


func _physics_process(dt: float) -> void:
	var axis := Vector2.ZERO
	var sprint := false
	var low := false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		axis = Vector2(float(_down(&"pov_right", KEY_D)) - float(_down(&"pov_left", KEY_A)),
				float(_down(&"pov_back", KEY_S)) - float(_down(&"pov_forward", KEY_W))).limit_length()
		sprint = _down(&"pov_sprint", KEY_SHIFT)
		low = _down(&"pov_crouch", KEY_CTRL)
	_step(dt, axis, sprint, low, _queued_jump, _queued_roll, _queued_slide)
	_queued_jump = false
	_queued_roll = false
	_queued_slide = false


func _step(dt: float, axis: Vector2, sprint: bool, crouch: bool, jump: bool, roll: bool, slide: bool) -> void:
	var wish := global_basis * Vector3(axis.x, 0, axis.y)
	var on_floor_now := is_on_floor()
	var low := crouch
	if collision.position.y < STAND_HEIGHT * 0.48 and not crouch:
		low = not _can_stand()
	state_age += dt
	if on_floor_now:
		_spent_wall = Vector3.ZERO
	if state == &"Roll" or state == &"Slide":
		var duration := ROLL_TIME if state == &"Roll" else SLIDE_TIME
		if state_age >= duration or not on_floor_now:
			_change(&"CrouchIdle" if low else &"Idle")
	elif on_floor_now:
		if jump and not low:
			velocity.y = jump_speed
			_change(&"Jump")
		elif roll or (slide and sprint and Vector2(velocity.x, velocity.z).length() > 4.2):
			_direction = wish.normalized() if wish.length_squared() > 0.01 else -global_basis.z
			_change(&"Roll" if roll else &"Slide")
		elif not _grounded_previous and state in [&"Jump", &"WallKick", &"Wall", &"Fall"]:
			_change(&"Land")
		elif state != &"Land" or state_age > 0.17 or low:
			if low:
				_change(&"CrouchWalk" if axis.length() > 0.05 else &"CrouchIdle")
			elif axis.length() > 0.05:
				_change(&"Run" if sprint else &"Walk")
			else:
				_change(&"Idle")
	else:
		var normal := _find_wall() if axis.y < -0.3 and sprint else Vector3.ZERO
		if state == &"Wall" and (normal.is_zero_approx() or state_age >= WALL_TIME or jump):
			_spent_wall = _wall_normal
			if jump:
				velocity = _direction * run_speed + _wall_normal * 4.6 + Vector3.UP * jump_speed
				_change(&"WallKick")
			else:
				_change(&"Jump")
		elif not normal.is_zero_approx() and normal.dot(_spent_wall) < 0.9 and velocity.y > -5.5:
			_wall_normal = normal
			_direction = (-global_basis.z).slide(normal).normalized()
			wall_side = -1 if normal.dot(global_basis.x) > 0 else 1
			_change(&"Wall")
		elif state == &"WallKick":
			if state_age >= WALL_KICK_TIME:
				_change(&"Fall")
		elif state not in [&"Wall", &"Fall"]:
			_change(&"Jump")

	var forced_low := state == &"Roll" or state == &"Slide"
	_set_height(LOW_HEIGHT if low or forced_low else STAND_HEIGHT)
	if state == &"Wall":
		velocity = _direction * run_speed - _wall_normal * 1.2
		velocity.y = lerpf(1.0, -1.5, clampf(state_age / WALL_TIME, 0, 1))
	elif forced_low:
		var speed := 5.1 if state == &"Roll" else lerpf(run_speed + 1.8, 2.0, clampf(state_age / SLIDE_TIME, 0, 1))
		velocity.x = _direction.x * speed
		velocity.z = _direction.z * speed
		velocity.y -= gravity * dt
	else:
		var speed := 2.0 if low else (run_speed if sprint else walk_speed)
		var horizontal := Vector2(velocity.x, velocity.z).move_toward(Vector2(wish.x, wish.z) * speed,
				(30.0 if on_floor_now else 6.5) * dt)
		velocity.x = horizontal.x
		velocity.z = horizontal.y
		velocity.y -= gravity * dt
	_grounded_previous = on_floor_now
	move_and_slide()
	_update_clip()


func _can_stand() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _standing_shape
	query.transform = Transform3D(global_basis, global_position + Vector3.UP * (STAND_HEIGHT * 0.5 + 0.025))
	query.exclude = [get_rid()]
	query.collision_mask = collision_mask
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _find_wall() -> Vector3:
	var origin := global_position + Vector3.UP * 1.0
	for side: float in [-1.0, 1.0]:
		var query := PhysicsRayQueryParameters3D.create(origin, origin + global_basis.x * side * 0.83,
				collision_mask, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			var n: Vector3 = hit.normal
			if absf(n.y) < 0.18 and absf(n.dot(global_basis.z)) < 0.55:
				return n
	return Vector3.ZERO


func _set_height(height: float) -> void:
	var shape := collision.shape as CapsuleShape3D
	if not is_equal_approx(shape.height, height):
		shape.height = height
		collision.position.y = height * 0.5


func _change(next: StringName) -> void:
	if state != next:
		state = next
		state_age = 0.0
		movement_changed.emit(state)


func _update_clip() -> void:
	match state:
		&"Jump":
			_play("NinjaJump_Start" if state_age < 0.19 and velocity.y > 1.5 else "NinjaJump_Idle")
		&"Land":
			_play("NinjaJump_Land")
		&"Slide":
			if state_age < 0.22:
				_play("Slide_Start")
			elif state_age < SLIDE_TIME - 0.22:
				_play("Slide")
			else:
				_play("Slide_Exit")
		&"Wall":
			_play("WallRun_L" if wall_side < 0 else "WallRun_R")
		&"WallKick":
			_play("WallRun_Jump_L" if wall_side < 0 else "WallRun_Jump_R")
		&"Fall":
			_play("NinjaJump_Idle")
		_:
			_play(String(state))


func _play(clip_name: String) -> void:
	if clip_name == _clip:
		return
	_clip = clip_name
	var rate := 1.0
	match clip_name:
		"Slide_Start": rate = 3.7
		"Slide_Exit": rate = 2.25
		"NinjaJump_Start": rate = 3.6
		"NinjaJump_Land": rate = 4.3
	var source := clip_name
	if wall_animations != null and player.has_animation("wall_override/" + clip_name):
		source = "wall_override/" + clip_name
		if state == &"WallKick":
			rate = player.get_animation(source).length / WALL_KICK_TIME
	player.play(source, 0.085, rate)


func _process(dt: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	_phase += dt * speed * 1.28
	var moving_on_floor := is_on_floor() and (state == &"Walk" or state == &"Run" or state == &"CrouchWalk")
	var bob := sin(2.0 * _phase) * 0.028 * camera_motion if moving_on_floor else 0.0
	var h := 0.87 if collision.position.y < 0.7 else 1.62
	var tilt := 0.0
	var nod := 0.0
	if state == &"Wall":
		tilt = -wall_side * 0.19
	elif state == &"Roll":
		nod = -0.42 * sin(PI * clampf(state_age / ROLL_TIME, 0, 1))
	elif state == &"Slide":
		tilt = 0.065
	var weight := 1.0 - exp(-15.0 * dt)
	eye.position.y = lerpf(eye.position.y, h + bob, weight)
	eye.rotation.x = lerp_angle(eye.rotation.x, _pitch + nod * camera_motion, weight)
	eye.rotation.z = lerp_angle(eye.rotation.z, tilt * camera_motion, weight)
	if inspection:
		rig.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	else:
		# Keep the animated shoulders below the lens even when the clip moves the pelvis.
		var a := skeleton.get_bone_global_pose(_left_shoulder).origin
		var b := skeleton.get_bone_global_pose(_right_shoulder).origin
		var rot := eye.transform.basis * Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.25)
		var anchor := eye.transform * Vector3(0.0, -0.15, 0.09)
		rig.transform = Transform3D(rot, anchor - rot * ((a + b) * 0.5))
