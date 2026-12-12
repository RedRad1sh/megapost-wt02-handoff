class_name IndustrialElevator
extends Node3D

@export var travel_height: float = -42.0
@export var travel_duration: float = 7.5
@export var elevator_title: String = "ГРУЗОВОЙ ПОДЪЁМНИК ШАХТЫ №12"
@export var requires_act2: bool = false

var is_at_target: bool = false
var is_moving: bool = false
var start_y: float = 0.0

@onready var platform_body: AnimatableBody3D = $PlatformBody
const Sign = preload("res://world/WorldSign.gd")

func _ready() -> void:
	start_y = platform_body.position.y
	Sign.create($PlatformBody/ControlPost, "FREIGHT LIFT\nTRAVEL %d M" % abs(int(travel_height)), Transform3D(Basis.IDENTITY, Vector3(0, 0.35, 0.35)), Vector2(0.52, 0.35), "LiftPlate")

func get_prompt_text() -> String:
	if is_moving:
		return "Лифт в движении... Смотрите в бездну мегаструктуры"
	if requires_act2 and int(GameManager.story_phase) < int(GameManager.StoryPhase.ACT2_TAKE_ELEVATOR_DOWN):
		return "[БЛОКИРОВКА] Сначала выполните 2 локальные доставки в Секторе 12-C"
	var dir_txt: String = "Вернуться на верхний ярус" if is_at_target else ("Спуститься на " + str(abs(int(travel_height))) + "м в Зал Очередей" if travel_height < 0 else "Подняться на +" + str(int(travel_height)) + "м")
	return "[E] Рычаг лифта: " + dir_txt

func interact_with_courier() -> void:
	if is_moving:
		return
	if requires_act2 and int(GameManager.story_phase) < int(GameManager.StoryPhase.ACT2_TAKE_ELEVATOR_DOWN):
		AudioDirector.play_tone_burst(160.0, 0.15)
		GameManager.status_message.emit("Сначала разнесите 2 местные посылки по Ярусу 12-C!")
		return

	is_moving = true
	var target_y: float = start_y if is_at_target else (start_y + travel_height)
	is_at_target = not is_at_target
	AudioDirector.play_tone_burst(280.0, 0.25)
	GameManager.status_message.emit("ГРУЗОВОЙ ЛИФТ ЗАПУЩЕН: Перемещение по вертикальной шахте...")

	if requires_act2 and GameManager.story_phase == GameManager.StoryPhase.ACT2_TAKE_ELEVATOR_DOWN:
		GameManager.story_phase = GameManager.StoryPhase.ACT2_QUEUE_HALL_INSPECTOR
		GameManager.story_phase_changed.emit(
			GameManager.story_phase,
			"СЮЖЕТ: Войдите в Зал Очередей Бюро Маршрутов внизу шахты и получите у Инспектора Посылку Дальнего Следования."
		)

	var tw: Tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_property(platform_body, "position:y", target_y, travel_duration)
	tw.tween_callback(func():
		is_moving = false
		AudioDirector.play_tone_burst(420.0, 0.18)
	)
