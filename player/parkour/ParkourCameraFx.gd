class_name ParkourCameraFx
extends RefCounted
## ParkourCameraFx — процедурная камера из faith-runner (crates/faith_move/src/camera.rs),
## применённая к курьеру MegaPost. Повторяет поведение faith_camera_fx.gd из пака:
##  - инерционный крен на поворотах (TdSkelControlLazySpring: 0.15 * отставание yaw, догон за dt / 0.2);
##  - наклон от стены на волране;
##  - пружинное проседание на приземлениях (LandNode) и импульсная тряска (trauma shake);
##  - микро-тряска на полном спринте и в подкате;
##  - динамическое расширение FOV от спринт-энергии.
##
## Курьер отдаёт готовую позу и получает смещения через pose(); кувырок на 360° во время
## Skill Roll остаётся на Head, чтобы внешняя запись camera.rotation.x (капчеры) продолжала работать.

@export var wallrun_tilt_deg: float = 13.5
@export var lazy_spring_roll_factor: float = 0.15
@export var lazy_spring_catchup_tau: float = 0.20
@export var sprint_fov_boost: float = 6.0
@export var sprint_fov_reference: float = 72.0
@export var base_fov_boost_at_energy: float = 6.0

var lagging_yaw: float = 0.0
var dip_offset: float = 0.0
var dip_velocity: float = 0.0
var trauma: float = 0.0
var current_roll: float = 0.0
var shake_x: float = 0.0
var shake_y: float = 0.0
var clock: float = 0.0

const SPRING_STIFFNESS := 140.0
const SPRING_DAMPING := 18.0


func _init(start_yaw: float) -> void:
	lagging_yaw = start_yaw


## Импульс от события паркура ("landing", "hard_landing", "vault", "dodge", ...).
func on_event(event_name: StringName, payload: Dictionary) -> void:
	match event_name:
		&"landing":
			var amount: float = payload.get("amount", 0.2)
			dip_velocity -= lerpf(1.4, 4.8, amount)
			trauma = maxf(trauma, amount * 0.45)
		&"hard_landing":
			dip_velocity -= 6.5
			trauma = 0.9
		&"skill_roll", &"vault", &"wallrun_start", &"ledge_grab", &"dodge", &"wallrun_jump", &"wallclimb_start":
			dip_velocity -= 1.8
			trauma = maxf(trauma, 0.35)


## Дополнительное проседание из старой логики курьера (bob/limp), в метрах.
func add_dip(amount: float) -> void:
	dip_velocity -= amount * 12.0


## Возвращает (roll_z_рад, extra_dip_y, shake_push, fov_boost).
## wall_side != 0 — курьер на волране, стена с этой стороны.
func pose(delta: float, yaw_now: float, speed_norm: float, sprint_energy: float,
		on_ground: bool, moving: bool, wall_side: int, in_slide: bool, sprint_fov_on: bool) -> Dictionary:
	clock += delta

	# 1. Инерционный крен на поворотах: отставание yaw и пружина догона.
	var yaw_diff: float = wrapf(yaw_now - lagging_yaw, -PI, PI)
	lagging_yaw += yaw_diff * minf(1.0, delta / lazy_spring_catchup_tau)
	var bank: float = clampf(-yaw_diff * lazy_spring_roll_factor * speed_norm,
		deg_to_rad(-6.5), deg_to_rad(6.5))

	# 2. Наклон от стены на волране.
	var wall_tilt := 0.0
	if wall_side != 0:
		wall_tilt = deg_to_rad(wallrun_tilt_deg) * float(wall_side)

	# 3. Пружина проседания (LandNode offset).
	dip_velocity += (-SPRING_STIFFNESS * dip_offset - SPRING_DAMPING * dip_velocity) * delta
	dip_offset += dip_velocity * delta
	dip_offset = clampf(dip_offset, -0.45, 0.12)

	# 4. Тряска: импульсная trauma + постоянная на спринте/подкате.
	trauma = maxf(0.0, trauma - delta * 2.8)
	var ambient := 0.0
	if in_slide or sprint_energy > 0.85:
		ambient = 0.008
	var amount: float = trauma * trauma * 0.04 + ambient
	shake_x = sin(clock * 43.0) * amount
	shake_y = cos(clock * 57.0) * amount

	# 5. FOV: спринт-энергия (FOV растёт вместе с разгоном по кривой faith-runner).
	var fov_boost := sprint_energy * sprint_fov_boost if sprint_fov_on else 0.0

	var target_roll: float = bank + wall_tilt
	current_roll = lerpf(current_roll, target_roll, minf(1.0, delta * 12.0))

	return {
		"roll": current_roll,
		"dip": dip_offset,
		"shake": Vector3(shake_x, shake_y, 0.0),
		"fov": fov_boost,
	}
