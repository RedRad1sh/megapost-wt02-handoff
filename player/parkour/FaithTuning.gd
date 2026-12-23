class_name FaithTuning
extends Resource
## Courier movement in metres and seconds. The wall and vault parameters retain
## their faith-runner origins (https://github.com/tnrjns/faith-runner).

@export_group("Gravity & Base Jump (TdMove_Jump)")
## Эффективная гравитация Фейт (1641 uu/s² ≈ 16.4 м/с², удвоенная базовая гравитация UE3 800 uu/s²).
@export var gravity: float = 16.4
## Вертикальная скорость прыжка (630 uu/s = 6.3 м/с -> высота 1.21 м, время в воздухе 0.77 с).
@export var jump_velocity: float = 6.3
## Горизонтальный импульс вперёд при обычном прыжке (+1.0 м/с).
@export var jump_forward_boost: float = 1.0
## A running landing sheds excess speed. Releasing movement adds braking.
@export var jump_landing_speed_loss := 0.50
@export var landing_speed_loss_per_meter := 0.18
@export var landing_brake_time := 0.22
@export var landing_brake_decel := 14.0
## Forward acceleration is deliberately weaker than lateral correction.
@export var air_control_accel := 1.5
@export var air_steer_accel := 7.5
@export_range(0.0, 0.2, 0.01) var edge_grace := 0.09
@export_range(0.0, 0.2, 0.01) var landing_jump_buffer := 0.13
## Коэффициент нормали для ходьбы по склонам (WALKABLE: normal.y >= 0.7).
@export var walkable_normal_y: float = 0.7

@export_group("Courier sprint")
@export var speed_jog := 4.0
@export var speed_run := 5.5
@export var speed_fast_run := 6.6
@export var speed_sprint := 7.2
const RUN_TIME := 0.38
const FAST_TIME := 0.96
const SPRINT_TIME := 1.95
@export var ground_accel := 32.0
@export var turn_accel := 43.0
@export var braking_deceleration := 26.0
@export var ground_friction := 8.0

@export_group("Sideways Dodge (TdMove_DodgeJump)")
## Порог бокового инпута для активации доджа (bMoveActionMax > 0.96).
@export var dodge_input_threshold: float = 0.96
## Доля сохранения старой горизонтальной скорости при старте доджа (30%).
@export var dodge_keep_speed_ratio: float = 0.30
## Боковой импульс доджа (6.0 м/с в сторону).
@export var dodge_side_speed: float = 6.0
## Вертикальный импульс доджа (3.0 м/с вверх).
@export var dodge_up_speed: float = 3.0
## Вертикальная скорость падения, при которой додж возвращает управление обычному падению (-1.9 м/с).
@export var dodge_end_fall_speed: float = -1.9
## Кулдаун перед следующим доджем после завершения предыдущего (RedoMoveTime = 0.3 с).
@export var dodge_cooldown: float = 0.3

@export_group("Vault & Auto Step-Up (TdMove_SpeedVault)")
## Максимальная высота быстрого авто-шага (autostepuprightleg: до 0.48 м).
@export var step_up_max_height: float = 0.48
## Максимальная высота низкого/среднего вольта и мантия (0.64–1.48 м).
@export var vault_low_min_height: float = 0.64
@export var vault_low_max_height: float = 1.48
## Максимальная высота высокого вольта на подъёме прыжка (VaultOverHigh / VaultOntoHigh: 1.45–1.92 м).
@export var vault_high_max_height: float = 1.92
## Минимальная скорость для скоростного VaultOver вместо медленного шага (2.0 м/с).
@export var vault_min_speed: float = 2.0
## Множитель скорости для определения максимальной толщины препятствия для перепрыгивания (speed * 0.2).
@export var vault_clear_depth_time: float = 0.20
## Длительность трёх фаз вольта (до постановки руки, пролёт над препятствием, сход).
@export var vault_over_duration: float = 0.42
@export var vault_onto_duration: float = 0.48
@export var vault_high_duration: float = 0.58

@export_group("Wallrun (TdMove_WallRun & TdMove_WallrunJump)")
## Минимальная скорость вдоль стены для входа в волран.
@export var wallrun_min_speed: float = 2.0
## Предел скорости вдоль стены: волран сохраняет разбег, но не разгоняет быстрее спринта.
@export var wallrun_max_speed: float = 6.8
## Минимальная высота стены для волрана (1.9 м).
@export var wallrun_min_wall_height: float = 1.9
## Максимальный угол входа в стену относительно плоскости стены (57°; прямее — это Wallclimb).
@export var wallrun_max_angle_deg: float = 57.0
## Целевой подъём по вертикали в начале первого волрана (WallRunningHorisontalInitialZHeight = 1.7 м).
@export var wallrun_initial_lift: float = 1.7
## Гравитация во время волрана (половина обычной: 8.2 м/с², длительность ~1.2 с).
@export var wallrun_gravity: float = 8.2
## Дополнительное притяжение вниз за каждый следующий волран в цепочке (chained wallrun).
@export var wallrun_chain_extra_gravity: float = 5.5
## Скорость падения, при которой волран автоматически срывается (-5.0 м/с).
@export var wallrun_end_fall_speed: float = -5.0
## Параметры прыжка со стены (TdMove_WallrunJump).
@export var wallrun_jump_up_speed: float = 5.6
@export var wallrun_jump_out_speed_min: float = 2.4
@export var wallrun_jump_out_speed_max: float = 6.5
## Минимальная доля сохранения продольной скорости при взгляде перпендикулярно от стены (10%).
@export var wallrun_jump_along_min_ratio: float = 0.10
## Время сглаживания поворота камеры на 90° от стены по клавише Q (dt / 0.15).
@export var wallrun_look_out_tau: float = 0.15

@export_group("Wallclimb (TdMove_WallClimb)")
## Максимальное отклонение взгляда от нормали стены для вертикального забега (33°).
@export var wallclimb_max_angle_deg: float = 33.0
## Минимальный инпут вперёд для начала вертикального забега (0.8).
@export var wallclimb_min_forward_input: float = 0.8
## Минимальная высота стены для вертикального забега (1.8 м).
@export var wallclimb_min_wall_height: float = 1.8
## Базовый подъём вверх при старте волклаймба (1.3 м) + бонус от спринта (до 0.6 м).
@export var wallclimb_base_boost_height: float = 1.3
@export var wallclimb_sprint_boost_height: float = 0.6
## Гравитация торможения при беге вверх по стене.
@export var wallclimb_gravity: float = 16.4
## Разворот с готовым отскоком завершается вдвое быстрее.
@export var wallclimb_turn_180_duration := 0.30
## Запас при раннем нажатии Q или прыжка и время опоры после вершины забега.
@export_range(0.0, 0.25, 0.01) var wallclimb_input_buffer := 0.14
@export_range(0.0, 0.3, 0.01) var wallclimb_kick_grace := 0.20
## Высота подброса при отскоке от стены после разворота на 180° (2.5 м -> v = sqrt(2*g*h)).
@export var wallclimb_kick_up_height: float = 2.5
@export var wallclimb_kick_back_speed: float = 5.4

@export_group("Wall jump chain")
## Повторный толчок требует отдельного ввода и касания другой стены.
@export var wall_jump_up_speed := 6.8
@export_range(0.0, 0.3, 0.01) var wall_jump_buffer := 0.16
@export_range(0.0, 0.3, 0.01) var wall_jump_grace := 0.18

@export_group("Ledge Hang & Shimmy (TdMove_Grab)")
## Задержка после хвата перед тем, как можно двигаться вбок по уступу (0.6 с).
@export var ledge_shimmy_delay: float = 0.6
## Длина одного шага перехвата руками (0.60 м) и его длительность (1.07 с).
@export var ledge_shimmy_step_distance: float = 0.60
@export var ledge_shimmy_step_duration: float = 1.07
## Погасить прыжок на кромке, поднять корпус, перенести вес и встать — разные фазы.
@export var ledge_catch_duration: float = 0.22
@export var ledge_pullup_duration: float = 1.16
@export var ledge_transfer_duration: float = 0.68

@export_group("Slide & Air Coil (TdMove_Slide)")
## Минимальная скорость вдоль взгляда для старта подката (3.5 м/s).
@export var slide_min_speed: float = 3.5
## Скорость, ниже которой подкат автоматически завершается (2.5 м/с).
@export var slide_end_speed: float = 2.5
## Release Ctrl to stand. A clear jump can interrupt even the entry pose.
@export var slide_min_duration := 0.18
@export_range(0.0, 0.3, 0.01) var landing_slide_buffer := 0.16
@export_range(0.0, 0.3, 0.01) var slide_jump_buffer_time := 0.15
@export var slide_friction_multiplier := 0.08
@export var slide_view_steer_rate := 0.90
@export var slide_key_steer_deg_per_sec := 46.0
@export var slide_max_look_angle_deg := 55.0
@export var slide_exit_speed_multiplier := 0.93
## Высота коллизии стоя (1.80 м) и в приседе/подкате (TdMove.ShrinkCollision = 1.22 м для проёмов 1.3 м).
@export var standing_height: float = 1.80
@export var crouch_slide_height: float = 1.22
## Высота капсулы в обычном приседе (Ctrl) и скорость шага в приседе.
@export var crouch_height: float = 1.00
@export var crouch_move_speed: float = 1.80
## Поджатие ног в прыжке (Coil: поднимает нижнюю границу капсулы на 0.60 м).
@export var air_coil_leg_tuck: float = 0.60

@export_group("Landings & Timed Skill Roll (TdMove_Landing)")
## Минимальная высота падения, которую можно погасить кувырком (2.0 м).
@export var roll_min_drop_height: float = 2.0
## Высота падения, вызывающая жёсткое приземление с полной остановкой без кувырка (5.3 м).
@export var hard_landing_drop_height: float = 5.3
## Смертельная высота падения (10.0 м).
@export var fatal_drop_height: float = 10.0
## Окно тайминга нажатия приседа перед касанием земли для кувырка (0.20 с).
@export var roll_input_window: float = 0.20
## Защита от спама клавиши приседа в полёте (CanSkillRoll: нажатие засчитывается лишь через 0.60 с после прошлого).
@export var roll_anti_mash_cooldown: float = 0.60
## Длительность кувырка (1.0 с) и скорость продвижения вперёд во время кувырка.
@export var roll_duration: float = 0.90
@export var roll_forward_speed: float = 5.8
## Длительность паралича управления при жёстком приземлении (FallingLandHard = 1.8 с).
@export var hard_landing_duration: float = 1.80

@export_group("180 Turn Timing (UseRootRotation)")
@export var turn_180_run_duration: float = 0.17
@export var turn_180_stand_duration: float = 0.27
@export var turn_180_air_duration: float = 0.30


## Matching forward and inverse curves keep speed through parkour transitions.
func sample_sprint_speed_curve(t: float) -> float:
	if t < RUN_TIME:
		return remap(maxf(t, 0.0), 0.0, RUN_TIME, speed_jog, speed_run)
	if t < FAST_TIME:
		return remap(t, RUN_TIME, FAST_TIME, speed_run, speed_fast_run)
	return remap(minf(t, SPRINT_TIME), FAST_TIME, SPRINT_TIME, speed_fast_run, speed_sprint)


func time_from_sprint_speed(spd: float) -> float:
	if spd < speed_run:
		return remap(maxf(spd, speed_jog), speed_jog, speed_run, 0.0, RUN_TIME)
	if spd < speed_fast_run:
		return remap(spd, speed_run, speed_fast_run, RUN_TIME, FAST_TIME)
	return remap(minf(spd, speed_sprint), speed_fast_run, speed_sprint, FAST_TIME, SPRINT_TIME)
