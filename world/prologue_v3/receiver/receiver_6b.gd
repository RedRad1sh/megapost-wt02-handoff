class_name Receiver6B
extends Node3D
# Внутренний ID &"6-B", подпись 6-Б. Коробку НЕ держим, бросок НЕ используем,
# камеру не отбираем. Коробка появляется только если заказ принял действие.

const RECEIVER_ID: StringName = &"6-B"

@export var adapter_path: NodePath = NodePath("OrderAdapter")
@onready var _adapter: PrologueOrderAdapter = get_node_or_null(adapter_path)
@onready var _visual: IntakeVisual = get_node_or_null("Visual")


func _ready() -> void:
	if _adapter != null and _visual != null:
		_visual.bind(_adapter)


# --- Интерфейс взаимодействия (те же имена методов, что ищет PlayerCourier) ---

func get_prompt_text() -> String:
	if _adapter != null and _adapter.can_place(RECEIVER_ID):
		return "[%s] Поставить в приёмник 6-Б" % GameSettings.binding_label("interact")
	return ""


func interact_with_courier() -> void:
	# Никакого is_holding_something, никакого throw_or_drop. Только заказ.
	if _adapter == null:
		return
	_adapter.place_at_receiver(RECEIVER_ID)   # результат не нужен: визуал читает snapshot()
