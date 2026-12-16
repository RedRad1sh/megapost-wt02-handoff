extends CharacterBody3D

const _Grid := preload("res://world/gen/WorldGrid.gd")
const Strike := preload("res://player/CourierStrike.gd")
const Grapple := preload("res://player/parkour/CourierGrapple.gd")
const GrappleEdge := preload("res://player/parkour/GrappleEdge.gd")
const GrappleView := preload("res://player/parkour/GrappleView.gd")
var _grapple := Grapple.new()
var _strike := Strike.new()
var _downpipe := preload("res://player/parkour/DownpipeRide.gd").new()

const WALK_SPEED: float = 3.4
const SPRINT_SPEED: float = 5.8
const CROUCH_SPEED: float = 1.8
const ACCELERATION: float = 16.0
const DECELERATION: float = 21.0
const JUMP_VELOCITY: float = 4.6
const STAND_HEIGHT: float = 1.85
const CROUCH_HEIGHT: float = 1.0
const HEAD_STAND_Y: float = 1.68
const HEAD_CROUCH_Y: float = 0.9
const CLIMB_SPEED: float = 2.6
const LADDER_HALF_WIDTH: float = 0.6
const MANTLE_MIN: float = 0.6
const MANTLE_MAX: float = 1.7
const MANTLE_REACH: float = 0.9
const MANTLE_TIME: float = 0.35
const CITY_FALL_RECOVERY := 60.0
const LIMP_FALL_MIN: float = 9.0
const LIMP_TIME: float = 3.0
const LIMP_SPEED_FACTOR: float = 0.5
const GRAPPLE_INPUT_BUFFER := 0.28
const SPECTATOR_MIN_SPEED: float = 2.0
const SPECTATOR_MAX_SPEED: float = 240.0
const SPECTATOR_DEFAULT_SPEED: float = 15.0
const SPECTATOR_FAST_SPEED: float = 80.0
const FADE_IN_TIME: float = 0.25
const FADE_OUT_TIME: float = 0.45

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var interact_ray: RayCast3D = $Head/Camera3D/InteractRay
@onready var held_parcel_slot: Node3D = $Head/Camera3D/HandSocket/HeldParcelSlot
@onready var parcel_fallback_box: CSGBox3D = $Head/Camera3D/HandSocket/HeldParcelSlot/WhiteboxFallback
@onready var body_shape: CollisionShape3D = $CollisionShape3D
## Видимое тело и камера от первого лица.
@onready var avatar: Node3D = get_node_or_null("Body")

var physical_parcel_scene: PackedScene = preload("res://world/interactables/PhysicalParcel.tscn")
var mouse_sensitivity: float = 0.0020
## Инверсия мыши по вертикали — настройка из меню (GameSettings).
var invert_y: bool = false
var previous_vertical_velocity: float = 0.0
var bob_time: float = 0.0
var landing_bounce: float = 0.0
var last_grounded: bool = false
var head_base_position := Vector3(0.0, HEAD_STAND_Y, 0.0)

var held_parcel_data: ParcelData = null
var held_prop_title: String = ""
var is_holding_something: bool = false

## Присед (Ctrl, удержание). Встать нельзя, пока над головой нет места под стоячую капсулу.
var crouching: bool = false
## Последняя точка, где курьер стоял на структурном полу (не на лифте).
var last_safe_position: Vector3 = Vector3.ZERO
## Остаток хромоты после падения 9+ м, секунды.
var limp_time_left: float = 0.0

var _capsule: CapsuleShape3D
## Ядро паркура из faith-runner (кривая спринта, додж, вольты, волран, уступы, подкат, кувырок).
var parkour: ParkourMotor = null
## Процедурная камера из faith-runner: инерционный крен, пружина, тряска, FOV.
var camera_fx: ParkourCameraFx = null
var _air_peak_y: float = 0.0
var _ground_y: float = 0.0
var _ladder: Node3D = null
var _ladder_blocked: Node3D = null
var _mantle_active: bool = false
var _mantle_t: float = 0.0
var _mantle_from: Vector3 = Vector3.ZERO
var _mantle_to: Vector3 = Vector3.ZERO
var _mantle_target: Vector3 = Vector3.ZERO
var _recovering: bool = false
var _recovery_tween: Tween = null
var spectator_mode := false
var spectator_speed := SPECTATOR_DEFAULT_SPEED
var _saved_collision_layer := 0
var _saved_collision_mask := 0
var _saved_floor_snap_length := 0.0
var _fade_rect: ColorRect
var _grapple_buffer_left := 0.0
var _grapple_armed := false
var _grapple_cut_requested := false
var _grapple_active: bool:
	get: return _grapple.active()
var _grapple_t: float:
	get: return _grapple.pose

func _ready() -> void:
	# Настройки плавного хода по ступенькам и пандусам без прыжков!
	floor_snap_length = 0.55
	floor_max_angle = deg_to_rad(52.0)
	floor_constant_speed = true
	floor_block_on_wall = false
	# Своя копия формы: ресурс капсулы общий у всех экземпляров сцены, а присед меняет высоту.
	_capsule = (body_shape.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
	body_shape.shape = _capsule
	_apply_body_height(STAND_HEIGHT)
	head_base_position = head.position
	interact_ray.add_exception(self)
	last_grounded = is_on_floor()
	last_safe_position = global_position
	_ground_y = global_position.y
	_air_peak_y = global_position.y
	_build_fade_overlay()

	parkour = ParkourMotor.new(self, FaithTuning.new(), _capsule)
	# Мегаструктура: падения здесь длиннее, чем в городе Faith. Порог жёсткой посадки
	# поднят до прежней границы хромоты (9 м), чтобы обычные прыжки по ярусам не парализовали.
	parkour.tuning.hard_landing_drop_height = LIMP_FALL_MIN
	parkour.tuning.roll_min_drop_height = 2.6
	parkour.tuning.fatal_drop_height = 40.0
	parkour.yaw_rad = global_rotation.y
	parkour.pitch_rad = camera.rotation.x
	parkour.start()
	camera_fx = ParkourCameraFx.new(global_rotation.y)
	if avatar != null:
		avatar.set("courier", self)
		# В FPS рисуется тот же скелет без головы; движение не зависит от анимации.
		avatar.call("set_first_person", true)
	if has_grapple():
		var grapple_view := GrappleView.new()
		grapple_view.name = "GrappleView"
		add_child(grapple_view)
		grapple_view.setup(self, camera, _grapple, avatar)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	GameManager.parcel_assigned.connect(_on_parcel_assigned)
	GameManager.parcel_cleared.connect(_on_parcel_cleared)
	_update_hand_visuals()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and parkour != null:
		# The motor owns its walls, which hold a back-reference. A discarded
		# courier (checkpoint or scene exit) must not leave its capsule alive.
		parkour.walls.m = null


func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		toggle_spectator_mode()
		get_viewport().set_input_as_handled()
		return
	if spectator_mode and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			spectator_speed = clampf(spectator_speed * 1.2, SPECTATOR_MIN_SPEED, SPECTATOR_MAX_SPEED)
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			spectator_speed = clampf(spectator_speed / 1.2, SPECTATOR_MIN_SPEED, SPECTATOR_MAX_SPEED)
			return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return

	if GameManager.is_dialogue_open:
		if event.is_action_pressed("interact") or event.is_action_pressed("jump") or event.is_action_pressed("dialogue_choice_1") or event.is_action_pressed("dialogue_choice_2"):
			GameManager.close_dialogue()
			get_viewport().set_input_as_handled()
		return

	if GameManager.is_notebook_open:
		if event.is_action_pressed("interact") or event.is_action_pressed("jump") or event.is_action_pressed("dialogue_choice_1") or event.is_action_pressed("inspect_or_open") or event.is_action_pressed("ui_cancel"):
			get_tree().call_group("ui_hud", "close_personal_notebook")
			get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton and event.pressed:
		if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			return
		if event.button_index == MOUSE_BUTTON_LEFT and is_holding_something:
			throw_or_drop_held_object(4.4)
			return
		if event.button_index == MOUSE_BUTTON_LEFT and try_courier_strike():
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("ui_cancel"):
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED and parkour != null:
		parkour.add_look(-event.relative.x * mouse_sensitivity,
				-event.relative.y * mouse_sensitivity * (-1.0 if invert_y else 1.0))

	if has_grapple() and event.is_action_pressed("grapple"):
		_try_grapple()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("inspect_or_open"):
		get_tree().call_group("ui_hud", "toggle_personal_notebook")
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("interact"):
		_try_interact()

	if event.is_action_pressed("throw_drop_item") and is_holding_something:
		throw_or_drop_held_object(2.6)

func _physics_process(delta: float) -> void:
	_tick_grapple_input(delta)
	if _downpipe.engaged and (_grapple_active or spectator_mode or GameManager.is_modal_open() or _recovering or _mantle_active):
		_downpipe.cancel(self)
	if parkour.state in [parkour.S.LEDGE_HANG, parkour.S.LEDGE_PULLUP, parkour.S.LEDGE_DESCEND, parkour.S.LEDGE_LEAP] and \
			(_grapple_active or spectator_mode or GameManager.is_modal_open() or _recovering or _mantle_active):
		parkour.walls.release_ledge()
	if _strike.elapsed >= 0.0 and _strike.advance(delta, _can_strike()):
		_strike.contact(self, camera)
	if _grapple_active:
		_step_grapple(delta)
		return
	if spectator_mode:
		_process_spectator(delta)
		return
	if _recovering:
		velocity = Vector3.ZERO
		return
	if GameManager.is_modal_open():
		# После закрытия меню нельзя продолжать вольт по старым координатам.
		if parkour.state not in [ParkourMotor.S.GROUND, ParkourMotor.S.AIR, ParkourMotor.S.HARD_LANDING]:
			parkour.air_peak_y = global_position.y
			parkour.setState(ParkourMotor.S.AIR)
		parkour.turn_180_active = false
		parkour.is_coiling = false
		_mantle_active = false
		_ladder = null
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity += get_gravity() * delta
		parkour.move()
		parkour.apply_only(delta)
		return
	if _mantle_active:
		_step_mantle(delta)
		return

	limp_time_left = maxf(0.0, limp_time_left - delta)
	_update_crouch()

	# Лестницы остаются отдельной механикой и перебивают паркур.
	_update_ladder()
	if _ladder != null:
		if _downpipe.engaged: _downpipe.cancel(self)
		if parkour.state in [parkour.S.LEDGE_HANG, parkour.S.LEDGE_PULLUP, parkour.S.LEDGE_DESCEND, parkour.S.LEDGE_LEAP]:
			parkour.walls.release_ledge()
		parkour.turn_180_active = false
		parkour.is_coiling = false
		parkour.was_jump_grounded = false
		parkour.setState(ParkourMotor.S.AIR)
		var ladder_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		_climb(delta, ladder_dir, (transform.basis * Vector3(ladder_dir.x, 0.0, ladder_dir.y)).normalized())
		# Спуск по лестнице не накапливает метры свободного падения.
		parkour.air_peak_y = global_position.y
		_air_peak_y = global_position.y
		if _ladder == null and is_on_floor():
			parkour.setState(ParkourMotor.S.GROUND)
		parkour.apply_only(delta)
		_update_motion_feel(delta, 0.0, Vector3.ZERO)
		return

	if _downpipe.tick(self,delta):
		_update_motion_feel(delta,0.0,Vector3.ZERO)
		return
	var was_in_air: bool = not is_on_floor()
	if was_in_air:
		previous_vertical_velocity = velocity.y

	parkour.tick(delta)

	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if horizontal_speed > 0.15:
		bob_time += delta * (8.0 + horizontal_speed * 2.0)
	else:
		bob_time = lerpf(bob_time, 0.0, delta * 5.0)

	var grounded_now := is_on_floor()
	if not was_in_air and not grounded_now:
		landing_bounce = 0.0
	if was_in_air and grounded_now:
		landing_bounce = maxf(landing_bounce, minf(absf(previous_vertical_velocity) * 0.004, 0.075))
	# move_and_collide на уступе не обновляет is_on_floor и список столкновений прошлого шага.
	if parkour.state in [ParkourMotor.S.LEDGE_HANG, ParkourMotor.S.LEDGE_PULLUP,
			ParkourMotor.S.LEDGE_DESCEND, ParkourMotor.S.LEDGE_LEAP, ParkourMotor.S.VAULT]:
		_air_peak_y = global_position.y
		last_grounded = false
	else:
		_track_fall(grounded_now)
		last_grounded = grounded_now
	_update_motion_feel(delta, horizontal_speed, parkour.fwd())
	if _can_use_grapple():
		_grapple.inspect(self, camera.get_camera_transform(), _capsule.radius, delta)


func register_downpipe(node:Node3D, entered:bool) -> void:
	_downpipe.contact(node,entered)

func is_riding_downpipe() -> bool:
	return _downpipe.engaged

func try_courier_strike() -> bool:
	return _can_strike() and _strike.start()


func _can_strike() -> bool:
	return is_physics_processing() and not spectator_mode and not is_holding_something \
		and not GameManager.is_modal_open() and not _recovering and not _mantle_active \
		and not _grapple_active and not _downpipe.engaged and _ladder == null and is_on_floor() \
		and parkour != null and parkour.state == ParkourMotor.S.GROUND


func is_courier_striking() -> bool:
	return _strike.elapsed >= 0.0 and _can_strike()


## Follow the capsule through crouch, slide and tuck, rather than aiming at standing height.
func warden_aim_offset() -> Vector3:
	return body_shape.position


func on_warden_hit(kind: StringName = &"melee") -> void:
	if spectator_mode or _recovering or GameManager.is_modal_open() or collision_layer == 0:
		return
	var pulse := kind == &"palm"
	limp_time_left = maxf(limp_time_left, 1.15 if pulse else 0.9)
	GameManager.status_message.emit("Импульс Надзирателя · движение замедлено" if pulse else "Удар Надзирателя · движение замедлено")


## Нелетальный разряд сканера: ограничивает шаг, но не дёргает камеру и не отбирает управление.
func on_scanner_shock() -> void:
	if spectator_mode or _recovering or GameManager.is_modal_open() or collision_layer == 0:
		return
	limp_time_left = maxf(limp_time_left, 1.0)
	GameManager.status_message.emit("Разряд сканера · движение замедлено")


func toggle_spectator_mode() -> bool:
	set_spectator_mode(not spectator_mode)
	return spectator_mode

func set_spectator_mode(enabled: bool) -> void:
	if spectator_mode == enabled:
		return
	cancel_grapple()
	if _downpipe.engaged: _downpipe.cancel(self)
	if enabled:
		_cancel_recovery()
		_saved_collision_layer = collision_layer
		_saved_collision_mask = collision_mask
		_saved_floor_snap_length = floor_snap_length
		collision_layer = 0
		collision_mask = 0
		floor_snap_length = 0.0
		velocity = Vector3.ZERO
		spectator_mode = true
		_reset_after_warp()
		# В спектаторе камера свободна — тело можно показать.
		if avatar != null:
			avatar.call("set_first_person", false)
		GameManager.status_message.emit("SPECTATOR ON · F9 выключить")
	else:
		spectator_mode = false
		if avatar != null:
			avatar.call("set_first_person", true)
		_cancel_recovery()
		collision_layer = _saved_collision_layer
		collision_mask = _saved_collision_mask
		floor_snap_length = _saved_floor_snap_length
		velocity = Vector3.ZERO
		var streamer: Node = get_tree().get_first_node_in_group("world_streamer")
		if streamer and _spectator_position_is_invalid() and streamer.has_method("nearest_safe_node"):
			global_position = streamer.nearest_safe_node(global_position)
		_reset_after_warp()
		GameManager.status_message.emit("SPECTATOR OFF")

func _spectator_position_is_invalid() -> bool:
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _capsule
	query.transform = body_shape.global_transform
	query.collision_mask = _saved_collision_mask
	query.exclude = [get_rid()]
	return not space.intersect_shape(query, 1).is_empty()

func _process_spectator(delta: float) -> void:
	# В полёте tick не вызывается. Применяем накопленный поворот мыши и здесь.
	parkour.apply_only(delta)
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (camera.global_transform.basis.z * input_dir.y + camera.global_transform.basis.x * input_dir.x)
	direction.y = 0.0
	if direction.length_squared() > 0.0:
		direction = direction.normalized()
	var vertical := Input.get_axis("crouch", "jump")
	var wish := direction * (SPECTATOR_FAST_SPEED if Input.is_action_pressed("sprint") else spectator_speed)
	wish.y = vertical * (SPECTATOR_FAST_SPEED if Input.is_action_pressed("sprint") else spectator_speed)
	global_position += wish * delta
	velocity = wish


func has_grapple() -> bool:
	return true


func _can_use_grapple() -> bool:
	return has_grapple() and not spectator_mode and not _recovering and not _mantle_active \
		and _ladder == null and not _downpipe.engaged and not GameManager.is_modal_open() \
		and camera.is_current() and parkour != null and not parkour.turn_180_active \
		and parkour.state in [parkour.S.GROUND, parkour.S.AIR, parkour.S.DODGE, parkour.S.WALLRUN, parkour.S.WALLCLIMB]


func _try_grapple() -> void:
	if not has_grapple():
		return
	if _grapple_active:
		_grapple_cut_requested = true
	else:
		_grapple_buffer_left = GRAPPLE_INPUT_BUFFER
		_grapple_armed = true


func _tick_grapple_input(delta: float) -> void:
	if not _can_use_grapple():
		cancel_grapple()
		return
	if _grapple_cut_requested:
		_grapple_cut_requested = false
		if _grapple_active:
			_grapple.finish(&"released")
			_end_grapple()
		return
	# Holding arms one shot. A short tap also survives several physics ticks.
	_grapple_armed = _grapple_armed and Input.is_action_pressed(&"grapple")
	if not _grapple_armed and _grapple_buffer_left <= 0.0:
		return
	if _grapple.phase == Grapple.Phase.IDLE:
		var eye := camera.get_camera_transform()
		var target := _grapple.preview
		if not GrappleEdge.revalidate(self, eye, target, _capsule.radius):
			target = GrappleEdge.aimed(self, eye, _capsule.radius)
		if _start_grapple(target, eye.origin):
			_grapple_buffer_left = 0.0
			_grapple_armed = false
			return
	_grapple_buffer_left = maxf(0.0, _grapple_buffer_left - delta)


func grapple_to_anchor(anchor: Node3D) -> bool:
	# Retain authored route hooks, but their destination must resolve to a real lip too.
	if not _can_use_grapple() or _grapple_active or not is_instance_valid(anchor) \
			or not anchor.has_method("available") or not anchor.has_method("get_landing_position") or not anchor.available():
		return false
	var eye := camera.get_camera_transform().origin
	var floor: Vector3 = anchor.get_landing_position()
	var limit := minf(Grapple.RANGE, float(anchor.get("range")))
	return _start_grapple(GrappleEdge.authored(self, eye, floor, _capsule.radius, limit), eye)


func _start_grapple(edge: Dictionary, eye: Vector3) -> bool:
	if not has_grapple() or not _grapple.begin(eye, edge):
		return false
	parkour.is_coiling = false
	parkour.was_jump_grounded = false
	parkour.landing_brake_left = 0.0
	parkour.setState(parkour.S.AIR)
	return true


func _step_grapple(delta: float) -> void:
	parkour.apply_only(delta)
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var air_accel := (parkour.right() * input.x - parkour.fwd() * input.y) * parkour.tuning.air_control_accel
	_grapple.advance(self, _capsule.radius, parkour.tuning.gravity, air_accel, delta)
	if not _grapple_active:
		_end_grapple()
	_update_motion_feel(delta, parkour.hspeed(), parkour.fwd())


func _end_grapple() -> void:
	if is_on_floor():
		if _grapple.touchdown_speed > 0.0:
			# Normal landing friction handles the remaining horizontal speed.
			var gravity := maxf(0.01, parkour.tuning.gravity)
			var drop := _grapple.touchdown_speed ** 2 / (2.0 * gravity)
			parkour.air_peak_y = global_position.y + drop
			parkour._handle_touchdown(false)
			landing_bounce = maxf(landing_bounce, minf(_grapple.touchdown_speed * 0.007, 0.10))
		else:
			parkour.setState(parkour.S.GROUND)
			parkour.air_peak_y = global_position.y
		if _on_structural_floor():
			last_safe_position = global_position
		_air_peak_y = global_position.y
		_ground_y = global_position.y
		last_grounded = true
	else:
		parkour.setState(parkour.S.AIR)
		# Keep momentum, and rate the next touchdown from the remaining fall speed,
		# not the altitude the hook has already caught the courier from.
		var descent := maxf(0.0, -velocity.y)
		var peak := global_position.y + descent * descent / (2.0 * parkour.tuning.gravity)
		parkour.air_peak_y = peak
		_air_peak_y = peak
		last_grounded = false


func cancel_grapple() -> void:
	_grapple_buffer_left = 0.0
	_grapple_armed = false
	_grapple_cut_requested = false
	if _grapple_active:
		_grapple.finish(&"released")
		_end_grapple()
	if _grapple.phase != Grapple.Phase.IDLE or not _grapple.preview.is_empty():
		_grapple.reset()


# ---------------------------------------------------------------- crouch

func _apply_body_height(h: float) -> void:
	_capsule.height = h
	body_shape.position = Vector3(0.0, h * 0.5, 0.0)


# --- интерфейс ParkourMotor ---------------------------------------------------

## Позиция коллайдера пересчитана мотором (присед/подкат/поджатие ног).
func apply_capsule(center_y: float) -> void:
	body_shape.position = Vector3(0.0, center_y, 0.0)


## Мотор применяет yaw/pitch и держит глаза на заданной высоте.
func apply_parkour_orientation(parkour_yaw: float, parkour_pitch: float, eye_height: float) -> void:
	global_rotation.y = parkour_yaw
	camera.rotation.x = parkour_pitch
	head_base_position.y = eye_height


## База шага: медленнее при хромоте после падения; присед режет отдельно.
func normal_walk_speed() -> float:
	return WALK_SPEED * LIMP_SPEED_FACTOR if limp_time_left > 0.0 else WALK_SPEED


func walk_speed() -> float:
	if limp_time_left <= 0.0 and parkour != null and Input.is_action_pressed("sprint"):
		return parkour.tuning.speed_sprint
	return normal_walk_speed()


func on_parkour_state_changed(old: int, next: int) -> void:
	if old not in [ParkourMotor.S.SLIDE, ParkourMotor.S.ROLL] or _recovering or spectator_mode:
		return
	if next in [ParkourMotor.S.SLIDE, ParkourMotor.S.ROLL]:
		return
	# A deliberate slide jump has already checked full clearance. Holding
	# Ctrl must not shrink the airborne courier or retrigger the slide.
	if old == ParkourMotor.S.SLIDE and next == ParkourMotor.S.AIR and parkour.was_jump_grounded:
		return
	# Мотор пересчитывает высоту в этом же тике. Не дать капсуле начать расти под балкой.
	if Input.is_action_pressed("crouch") or not _can_stand():
		_set_crouching(true)
	elif crouching:
		_set_crouching(false)


func on_parkour_event(event_name: StringName, _payload: Dictionary) -> void:
	if avatar != null: avatar.call(&"parkour_cue", event_name, _payload, parkour)
	if camera_fx != null:
		camera_fx.on_event(event_name, _payload)
	match event_name:
		&"slide_start":
			landing_bounce = 0.02
		&"wallrun_start", &"wallclimb_start":
			landing_bounce = 0.03
		&"ledge_grab":
			landing_bounce = 0.02
		&"hard_landing":
			AudioDirector.play_tone_burst(90.0, 0.3)
			# Только мотор оценивает падение. Кувырок, лестница и хват уже гасят его.
			var drop := float(_payload.get("drop_height", 0.0))
			if drop >= LIMP_FALL_MIN:
				limp_time_left = LIMP_TIME
				landing_bounce = 0.32
				GameManager.status_message.emit("Тяжёлое приземление: %d м. Нога ноет." % roundi(drop))
		&"skill_roll":
			AudioDirector.play_paper_rustle(true)


func on_landed(drop_height: float) -> void:
	if drop_height >= 2.0:
		landing_bounce = minf(0.10 + drop_height * 0.02, 0.28)


## Есть ли над курьером место под стоячую капсулу.
func _can_stand() -> bool:
	var probe := CapsuleShape3D.new()
	probe.radius = _capsule.radius
	probe.height = STAND_HEIGHT
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = probe
	q.collision_mask = collision_mask
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0.0, STAND_HEIGHT * 0.5 + 0.05, 0.0))
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# Тонкая публичная обёртка над существующим _can_stand() для внешних запросов (ParkourMotor).
func can_stand() -> bool:
	return _can_stand()


func _set_crouching(low: bool) -> void:
	crouching = low
	if parkour != null:
		parkour.crouch_walk = low
		parkour.snap_capsule(parkour.tuning.crouch_height if low else parkour.tuning.standing_height, 0.0)
	else:
		_apply_body_height(CROUCH_HEIGHT if low else STAND_HEIGHT)


func _update_crouch() -> void:
	if not is_on_floor() or (parkour != null and parkour.state != ParkourMotor.S.GROUND):
		return
	var want := Input.is_action_pressed("crouch")
	if want == crouching:
		return
	# Решение о подкате зависит от скорости вперёд, а не от полного модуля скорости.
	if want and parkour != null and parkour.crouch_pressed_now() \
			and parkour.can_slide():
		return
	if want or _can_stand():
		_set_crouching(want)


# ---------------------------------------------------------------- ladder

## Лестница, в триггере которой стоит курьер (по геометрии бокса, без сигналов Area3D).
func _ladder_under_player() -> Node3D:
	var margin := LADDER_HALF_WIDTH + _capsule.radius
	for l in get_tree().get_nodes_in_group("ladder_shaft"):
		var lad := l as Node3D
		if lad == null or not lad.is_inside_tree():
			continue
		var local := lad.global_transform.affine_inverse() * global_position
		var h := float(lad.get("height"))
		if absf(local.x) <= margin and absf(local.z) <= margin and local.y >= -0.3 and local.y <= h:
			return lad
	return null


func _update_ladder() -> void:
	var lad := _ladder_under_player()
	if _ladder_blocked != null and (lad != _ladder_blocked or is_on_floor()):
		_ladder_blocked = null
	if lad != null and lad == _ladder_blocked:
		lad = null
	if lad == null:
		_ladder = null
		return
	# Стоя у подножия, лестницу берём только движением вперёд/назад.
	var vertical := Input.get_axis("move_forward", "move_back")
	if _ladder == null and is_on_floor() and absf(vertical) < 0.1:
		return
	_ladder = lad


## Вперёд/назад — вертикаль; у верхнего края можно сойти вперёд; прыжок — отцепиться назад.
func _climb(delta: float, input_dir: Vector2, direction: Vector3) -> void:
	if Input.is_action_just_pressed("jump"):
		var back := global_transform.basis.z
		velocity = Vector3(back.x, 0.0, back.z) * 2.5 + Vector3.UP * 1.5
		_ladder_blocked = _ladder
		_ladder = null
		move_and_slide()
		return
	velocity.y = -input_dir.y * CLIMB_SPEED
	var local := _ladder.global_transform.affine_inverse() * global_position
	var near_top := local.y >= float(_ladder.get("height")) - 0.6
	var horizontal := direction * WALK_SPEED if near_top else Vector3.ZERO
	velocity.x = move_toward(velocity.x, horizontal.x, ACCELERATION * delta)
	velocity.z = move_toward(velocity.z, horizontal.z, ACCELERATION * delta)
	if is_on_floor() and input_dir.y > 0.1:
		_ladder = null  # у подножия «назад» = сойти
	move_and_slide()
	_track_fall(is_on_floor())


# ---------------------------------------------------------------- mantle

## Впереди препятствие, верх которого на 0.6–1.7 м выше пола, откуда курьер оторвался,
## и над верхом хватает места для капсулы. Запоминает точку подъёма.
func mantle_available() -> bool:
	var space := get_world_3d().direct_space_state
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return false
	fwd = fwd.normalized()
	var base_y := global_position.y if is_on_floor() else _ground_y
	var hit := {}
	for hgt: float in [0.35, 0.8, 1.3]:
		var from := global_position + Vector3.UP * hgt
		var q := PhysicsRayQueryParameters3D.create(from, from + fwd * (_capsule.radius + MANTLE_REACH))
		q.exclude = [get_rid()]
		hit = space.intersect_ray(q)
		if not hit.is_empty():
			break
	if hit.is_empty():
		return false
	var normal: Vector3 = hit["normal"]
	if absf(normal.y) > 0.5:
		return false
	var edge: Vector3 = hit["position"] + fwd * 0.45
	var down := PhysicsRayQueryParameters3D.create(Vector3(edge.x, base_y + MANTLE_MAX + 0.4, edge.z), Vector3(edge.x, base_y + MANTLE_MIN - 0.05, edge.z))
	down.exclude = [get_rid()]
	var top := space.intersect_ray(down)
	if top.is_empty():
		return false
	var top_pos: Vector3 = top["position"]
	var rise := top_pos.y - base_y
	if rise < MANTLE_MIN or rise > MANTLE_MAX:
		return false
	var probe := CapsuleShape3D.new()
	probe.radius = _capsule.radius
	probe.height = _capsule.height
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = probe
	sq.transform = Transform3D(Basis.IDENTITY, top_pos + Vector3.UP * (_capsule.height * 0.5 + 0.06))
	sq.exclude = [get_rid()]
	if not space.intersect_shape(sq, 1).is_empty():
		return false
	_mantle_target = top_pos + Vector3.UP * 0.03
	return true


func _start_mantle() -> void:
	_mantle_active = true
	_mantle_t = 0.0
	_mantle_from = global_position
	_mantle_to = _mantle_target
	velocity = Vector3.ZERO
	landing_bounce = 0.05


## Сначала вверх до уровня верха, затем вперёд — без прохода сквозь кромку.
func _step_mantle(delta: float) -> void:
	_mantle_t = minf(1.0, _mantle_t + delta / MANTLE_TIME)
	var k := smoothstep(0.0, 1.0, _mantle_t)
	var up_k := clampf(k / 0.6, 0.0, 1.0)
	var fwd_k := clampf((k - 0.4) / 0.6, 0.0, 1.0)
	var y := lerpf(_mantle_from.y, _mantle_to.y, up_k)
	var xz := Vector2(_mantle_from.x, _mantle_from.z).lerp(Vector2(_mantle_to.x, _mantle_to.z), fwd_k)
	global_position = Vector3(xz.x, y, xz.y)
	if _mantle_t >= 1.0:
		_mantle_active = false
		velocity = Vector3.ZERO
		parkour.air_peak_y = global_position.y
		parkour.setState(ParkourMotor.S.AIR)
		_ground_y = global_position.y
		_air_peak_y = global_position.y


# ---------------------------------------------------------------- falls

func _track_fall(grounded: bool) -> void:
	if grounded:
		_air_peak_y = global_position.y
		_ground_y = global_position.y
		if _on_structural_floor():
			last_safe_position = global_position
	else:
		_air_peak_y = maxf(_air_peak_y, global_position.y)
		# Scenario checkpoints handle their own void limit. In the open city
		# restore the courier on the nearest streamed gallery after a long fall.
		if _air_peak_y - global_position.y > CITY_FALL_RECOVERY and velocity.y < 0.0 \
				and not is_instance_valid(_recovery_provider) and get_tree().has_group(&"world_streamer"):
			recover_from_fall()


## Пол под ногами — статичная структура (не лифт, не ящик): только такая точка годится для возврата.
func _on_structural_floor() -> bool:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y > 0.7:
			var body := c.get_collider()
			return body is StaticBody3D and not (body is AnimatableBody3D)
	return false


var _recovery_provider: Object = null


func set_recovery_provider(p: Object) -> void:
	_recovery_provider = p


## Затемнение, перенос на ближайший узел магистрали (WorldStreamer.nearest_safe_node), посылка
## остаётся в руках, сообщение с адресом узла.
func recover_from_fall() -> void:
	if spectator_mode:
		return
	if _recovering:
		return
	cancel_grapple()
	if _downpipe.engaged:
		_downpipe.cancel(self)
	_recovering = true
	_mantle_active = false
	_ladder = null
	velocity = Vector3.ZERO
	_recovery_tween = create_tween()
	_recovery_tween.tween_property(_fade_rect, "color:a", 1.0, FADE_IN_TIME)
	_recovery_tween.tween_callback(_finish_recovery)
	_recovery_tween.tween_property(_fade_rect, "color:a", 0.0, FADE_OUT_TIME)


func _cancel_recovery() -> void:
	if _recovery_tween != null:
		_recovery_tween.kill()
		_recovery_tween = null
	_recovering = false
	if _fade_rect != null:
		_fade_rect.color.a = 0.0


func _finish_recovery() -> void:
	if spectator_mode or not _recovering:
		return
	_recovery_tween = null
	var target := last_safe_position
	var from_anchor := false
	var anchor_yaw := 0.0
	var provider := _recovery_provider
	if provider != null and is_instance_valid(provider) and provider.has_method("recovery_target"):
		var xform = provider.recovery_target()
		if xform is Transform3D:
			target = xform.origin
			anchor_yaw = xform.basis.get_euler().y
			from_anchor = true
	var streamer := get_tree().get_first_node_in_group("world_streamer")
	if not from_anchor and streamer and streamer.has_method("nearest_safe_node"):
		target = streamer.nearest_safe_node(global_position)
	global_position = target
	if from_anchor:
		global_rotation = Vector3(0.0, anchor_yaw, 0.0)
	_reset_after_warp()
	last_safe_position = target
	limp_time_left = 0.0
	_recovering = false
	if from_anchor:
		GameManager.status_message.emit("Возврат к контрольной точке.")
	else:
		var addr := ""
		if streamer and streamer.has_method("cell_for_position"):
			addr = _Grid.address(streamer.cell_for_position(target))
		GameManager.status_message.emit("Сорвались в пустоту. Подобраны на узле магистрали %s." % addr)


func _reset_after_warp() -> void:
	# Старые траектории вольта, поворота и подтягивания относятся к прежней точке.
	_mantle_active = false
	_ladder = null
	_ladder_blocked = null
	_strike.elapsed = -1.0
	velocity = Vector3.ZERO
	previous_vertical_velocity = 0.0
	_air_peak_y = global_position.y
	_ground_y = global_position.y
	last_grounded = false
	bob_time = 0.0
	landing_bounce = 0.0
	_set_crouching(not spectator_mode and not _can_stand())
	parkour.reset_after_warp()
	camera_fx = ParkourCameraFx.new(global_rotation.y)
	head.rotation = Vector3.ZERO
	head.position = head_base_position
	camera.rotation.z = 0.0
	if avatar != null and avatar.has_method(&"reset_motion"):
		avatar.call(&"reset_motion")
	reset_physics_interpolation()


func _build_fade_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "FadeLayer"
	layer.layer = 50
	add_child(layer)
	_fade_rect = ColorRect.new()
	_fade_rect.name = "FadeRect"
	_fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fade_rect)

func pov_motion_fraction() -> float:
	if avatar != null and avatar.call("is_ready") and avatar.get("show_in_first_person") and is_physics_processing():
		return clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	return 1.0


func _update_motion_feel(delta: float, horizontal_speed: float, direction: Vector3) -> void:
	var moving_weight := clampf(horizontal_speed / SPRINT_SPEED, 0.0, 1.0)
	var gait := sin(bob_time)
	var double_gait := sin(bob_time * 2.0 + 0.6)
	var stride := moving_weight if is_on_floor() and parkour != null and parkour.state == ParkourMotor.S.GROUND else 0.0
	var bob_y := gait * 0.025 * stride
	var sway_x := double_gait * 0.012 * stride
	landing_bounce = move_toward(landing_bounce, 0.0, delta * 0.42)
	var pstate := parkour.state if parkour != null else ParkourMotor.S.GROUND
	if parkour == null or camera_fx == null:
		return
	var wall_side := parkour.walls.wall_side if pstate == ParkourMotor.S.WALLRUN else 0
	var fx: Dictionary = camera_fx.pose(
		delta,
		parkour.yaw_rad,
		clampf(horizontal_speed / parkour.tuning.speed_sprint, 0.0, 1.0),
		parkour.sprint_energy,
		is_on_floor(),
		moving_weight > 0.05,
		wall_side,
		pstate == ParkourMotor.S.SLIDE,
		Input.is_action_pressed("sprint")
	)
	# CourierAvatar композитит итоговую камеру на кадре рендера, включая кувырок.
	# Не менять Head/Camera3D ещё и здесь: иначе вид скачет на каждом тике физики.
	if avatar != null and avatar.call("is_ready") and avatar.get("show_in_first_person"):
		$Head/Camera3D/HandSocket.position.y = -0.28 + gait * 0.026 * moving_weight
		return
	var extra_dip: float = float(fx["dip"])
	var shake: Vector3 = fx["shake"]
	head.position = head.position.lerp(
		head_base_position + Vector3(sway_x, bob_y - landing_bounce + extra_dip, 0.0) + shake,
		1.0 - exp(-delta * (24.0 if pstate == ParkourMotor.S.SLIDE else 11.0))
	)
	# Кувырок камеры на 360° во время Skill Roll (roll_flip).
	if pstate == ParkourMotor.S.ROLL:
		var rt := clampf(parkour.roll_elapsed / parkour.tuning.roll_duration, 0.0, 1.0)
		# На последнем кадре кувырка -TAU численно равен нулю, но не равен ему: без явного
		# сброса lerp дальше ведёт камеру обратным путём и в конце кувырка дёргает её.
		head.rotation.x = 0.0 if rt >= 1.0 else -TAU * smoothstep(0.0, 1.0, rt)
	else:
		# Угол всегда приводим к [-PI, PI]: иначе остаток -TAU раскручивает камеру на круг.
		head.rotation.x = lerpf(wrapf(head.rotation.x, -PI, PI), 0.0, delta * 14.0)
	camera.rotation.z = lerpf(camera.rotation.z, float(fx["roll"]), delta * 9.0)
	# Перспективное усиление мегалофобии: при взгляде снизу вверх на гигантские структуры плавно расширяем FOV (72° -> 85°).
	var pitch_now := camera.rotation.x
	var look_up_factor := clampf((pitch_now - 0.12) / 1.15, 0.0, 1.0)
	var sprint_fov := 3.5 * moving_weight if Input.is_action_pressed("sprint") else 0.0
	var parkour_fov: float = float(fx["fov"])
	var target_fov := 72.0 + look_up_factor * 13.0 + sprint_fov + parkour_fov
	camera.fov = lerpf(camera.fov, target_fov, delta * 6.5)
	$Head/Camera3D/HandSocket.position.y = -0.28 + gait * 0.026 * moving_weight

func give_new_parcel_to_hands(parcel: ParcelData) -> void:
	held_parcel_data = parcel
	held_prop_title = parcel.id
	is_holding_something = true
	_update_hand_visuals()

func pick_up_physical_object(phys_obj: PhysicalParcel) -> void:
	if is_holding_something:
		throw_or_drop_held_object(1.8)
	held_parcel_data = phys_obj.parcel_data
	held_prop_title = phys_obj.prop_display_name
	is_holding_something = true
	if held_parcel_data != null:
		GameManager.active_parcel = held_parcel_data
		GameManager.parcel_assigned.emit(held_parcel_data)
	else:
		GameManager.status_message.emit("Вы взяли в руки: " + held_prop_title + " ([ЛКМ / G] — бросить)")
	AudioDirector.play_tone_burst(460.0, 0.08)
	phys_obj.queue_free()
	_update_hand_visuals()

func throw_or_drop_held_object(throw_Force: float = 3.5) -> void:
	if not is_holding_something:
		return
	var inst: PhysicalParcel = physical_parcel_scene.instantiate() as PhysicalParcel
	inst.parcel_data = held_parcel_data
	inst.prop_display_name = held_prop_title
	get_tree().current_scene.add_child(inst)

	var forward_dir: Vector3 = -camera.global_transform.basis.z.normalized()
	inst.global_position = camera.global_position + forward_dir * 1.15 + Vector3(0.0, -0.2, 0.0)
	inst.rotation = rotation
	inst.linear_velocity = velocity * 0.5 + forward_dir * throw_Force + Vector3(0.0, 1.1, 0.0)
	inst.angular_velocity = Vector3(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5), randf_range(-1.5, 1.5))

	is_holding_something = false
	held_parcel_data = null
	held_prop_title = ""
	AudioDirector.play_tone_burst(290.0, 0.09)
	_update_hand_visuals()

func _find_nearby_door() -> Node:
	var best_door: Node = null
	var best_dist: float = 3.8
	var cam_pos: Vector3 = camera.global_position
	var cam_fwd: Vector3 = -camera.global_transform.basis.z.normalized()
	for d in get_tree().get_nodes_in_group("animated_door"):
		if d is Node3D:
			var door_pos: Vector3 = (d as Node3D).global_position + Vector3(0.0, 1.5, 0.0)
			var dist: float = cam_pos.distance_to(door_pos)
			if dist < best_dist:
				var dir_to: Vector3 = (door_pos - cam_pos).normalized()
				if cam_fwd.dot(dir_to) > 0.35:
					best_dist = dist
					best_door = d
	return best_door

## Walks up from the ray hit to the first node offering `method`. Stops at an interaction
## boundary so furniture inside a room does not resolve to the room's entrance door.
func _ray_target(method: String) -> Node:
	if not interact_ray.is_colliding():
		return null
	var cur: Node = interact_ray.get_collider() as Node
	while cur != null:
		if cur.has_method(method):
			return cur
		if cur.has_meta("interaction_boundary"):
			return null
		cur = cur.get_parent()
	return null

func get_interaction_prompt() -> String:
	if _downpipe.engaged: return "Труба · W — вверх, S — спуск, отпустить E — сойти, Пробел — отскок"
	var target := _ray_target("get_prompt_text")
	if target != null:
		return target.get_prompt_text()
	var near_door: Node = _find_nearby_door()
	if near_door != null and near_door.has_method("get_prompt_text"):
		return near_door.get_prompt_text()
	if not _downpipe.nearby.is_empty() and _downpipe.candidate(self) != null:
		return "[%s] Держаться за трубу · %s — подняться, %s — спуститься" % [
			GameSettings.binding_label("interact"),
			GameSettings.binding_label("move_forward"), GameSettings.binding_label("move_back")]
	if is_holding_something:
		return "[ЛКМ] Бросить вперёд   |   [%s] Аккуратно опустить вниз перед собой" % \
			GameSettings.binding_label("throw_drop_item")
	return ""

func _try_interact() -> void:
	var target := _ray_target("interact_with_courier")
	if target != null:
		_downpipe.held_lock = true
		target.interact_with_courier()
		return
	var near_door: Node = _find_nearby_door()
	if near_door != null and near_door.has_method("interact_with_courier"):
		_downpipe.held_lock = true
		near_door.interact_with_courier()

func _on_parcel_assigned(parcel: ParcelData) -> void:
	held_parcel_data = parcel
	held_prop_title = parcel.id
	is_holding_something = true
	_update_hand_visuals()

func _on_parcel_cleared() -> void:
	if held_parcel_data != null:
		is_holding_something = false
		held_parcel_data = null
		held_prop_title = ""
		_update_hand_visuals()

func _update_hand_visuals() -> void:
	if not is_holding_something:
		held_parcel_slot.visible = false
		return
	held_parcel_slot.visible = true
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ParcelData.CARDBOARD
	mat.roughness = 0.78
	parcel_fallback_box.material = mat
	for mi in held_parcel_slot.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat
