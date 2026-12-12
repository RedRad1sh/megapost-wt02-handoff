extends CharacterBody3D
## Контроллер стенда с локальными клавишами. Настройки InputMap проекта не требуются.

var _camera: Camera3D
var _origin := Transform3D.IDENTITY
var _started := false


func _ready() -> void:
	floor_snap_length = 0.45
	floor_constant_speed = true
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.37
	capsule.height = 1.78
	collider.shape = capsule
	collider.position.y = 0.89
	add_child(collider)
	_camera = Camera3D.new()
	_camera.position.y = 1.65
	_camera.near = 0.09
	_camera.far = 420.0
	_camera.fov = 70.0
	add_child(_camera)
	_camera.current = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func start_at(pose: Transform3D) -> void:
	_origin = pose
	_started = true
	_reset()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * .0022)
		_camera.rotation.x = clampf(_camera.rotation.x - event.relative.y * .0022, -1.50, 1.50)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.physical_keycode == KEY_R and _started:
			_reset()


func _physics_process(delta: float) -> void:
	if not _started:
		return
	var move := Vector2.ZERO
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		move.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		move.y = float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	var direction := global_basis * Vector3(move.x, 0, move.y).limit_length(1.0)
	velocity.x = direction.x * 5.4
	velocity.z = direction.z * 5.4
	velocity.y -= delta * 20.0
	move_and_slide()
	if global_position.y < _origin.origin.y - 220.0:
		_reset()


func _reset() -> void:
	global_transform = _origin
	_camera.rotation.x = 0.0
	velocity = Vector3.ZERO
