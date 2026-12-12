extends Node3D

@export var door_sector: String = "SECTOR C-7"
@export var door_number: int = 14

@onready var address_label: Label3D = $AddressLabel3D

func _ready() -> void:
	_update_sign()

func configure_door(sector: String, num: int) -> void:
	door_sector = sector
	door_number = num
	if is_inside_tree():
		_update_sign()

func _update_sign() -> void:
	if address_label:
		address_label.text = door_sector + "\nДВЕРЬ #" + str(door_number)

func get_prompt_text() -> String:
	return "[E] Сдать отправление → " + door_sector + " / ДВЕРЬ #" + str(door_number)

func interact_with_courier() -> void:
	GameManager.verify_delivery(door_sector, door_number)
