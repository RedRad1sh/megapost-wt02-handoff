extends CharacterBody3D

var _camera: Camera3D
var _reset_pose := Transform3D.IDENTITY


func _ready() -> void:
	floor_snap_length = .42
	floor_constant_speed = true
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .34
	capsule.height = 1.76
	shape.shape = capsule
	shape.position.y = .88
	add_child(shape)
	_camera = Camera3D.new()
	_camera.position.y = 1.68
	_camera.near = .08
	_camera.far = 440.0
	_camera.fov = 65.0
	add_child(_camera)
	_camera.make_current()


func enter(entry: Marker3D, view: Marker3D) -> void:
	_reset_pose = entry.global_transform
	var eye := view.global_transform
	_relocate(eye.origin - Vector3.UP * 1.66, eye.basis)


func _relocate(at: Vector3, aim: Basis) -> void:
	var direction := -aim.z
	global_position = at
	rotation.y = atan2(-direction.x,-direction.z)
	_camera.rotation.x = asin(clampf(direction.y,-1.0,1.0))
	velocity = Vector3.ZERO
	reset_physics_interpolation()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x*.0022)
		_camera.rotation.x = clampf(_camera.rotation.x-event.relative.y*.0022,-1.49,1.49)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.physical_keycode == KEY_R:
			_relocate(_reset_pose.origin+Vector3.UP*.03,_reset_pose.basis)


func _physics_process(delta: float) -> void:
	var move := Vector2.ZERO
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		move.x = float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A))
		move.y = float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W))
	var speed := 7.4 if Input.is_physical_key_pressed(KEY_SHIFT) else 4.9
	var direction := basis * Vector3(move.x,0,move.y).limit_length(1)
	velocity.x = direction.x*speed
	velocity.z = direction.z*speed
	velocity.y -= delta*22.0
	move_and_slide()
	if global_position.y < _reset_pose.origin.y - 34.0:
		_relocate(_reset_pose.origin+Vector3.UP*.03,_reset_pose.basis)
