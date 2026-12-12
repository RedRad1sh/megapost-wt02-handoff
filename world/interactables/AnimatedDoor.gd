class_name AnimatedDoor
extends Node3D

@export var room_title: String = "ЖИЛОЙ ОТСЕК #14"
@export var is_locked: bool = false
@export var locked_reason: String = "Дверь заблокирована до получения допуска Бюро Маршрутов"

var is_open: bool = false
var is_animating: bool = false

@onready var hinge: Node3D = $Hinge
@onready var sign_label: Label3D = $DoorSignLabel3D

func _ready() -> void:
	add_to_group("animated_door")
	if sign_label:
		sign_label.text = room_title

func set_room_title(title: String) -> void:
	room_title = title
	if sign_label:
		sign_label.text = room_title

func get_prompt_text() -> String:
	if is_locked:
		return "[ЗАКРЫТО] " + locked_reason
	if is_open:
		return "[E] Закрыть дверь (" + room_title + ")"
	return "[E] Открыть дверь и войти внутрь → " + room_title

func interact_with_courier() -> void:
	if is_locked:
		AudioDirector.play_tone_burst(160.0, 0.15)
		GameManager.status_message.emit(locked_reason)
		return
	if is_animating:
		return
	is_open = not is_open
	is_animating = true
	AudioDirector.play_tone_burst(320.0 if is_open else 240.0, 0.14)
	var target_y_deg: float = -96.0 if is_open else 0.0
	var tw: Tween = create_tween().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(hinge, "rotation_degrees:y", target_y_deg, 0.65)
	tw.tween_callback(func(): is_animating = false)

func reset_open_state() -> void:
	if hinge:
		hinge.rotation_degrees.y = 0.0
	is_open = false
	is_animating = false
