class_name PrologueOrderStub
extends Node
# Явная тестовая заглушка для методов, предложенных заданием:
# place_at_receiver(id) и snapshot(). Реальный PrologueOrder заменит её 1:1.

const T_TOTAL := 10.0

@export var expected_receiver: StringName = &"6-B"
@export var order_valid: bool = true          # false => "неверный заказ"
@export var start_state: String = "ready"      # ready | intake | done

var _state: String = "ready"
var _elapsed: float = 0.0
var _receiver: StringName = &""


func _ready() -> void:
	_state = start_state


func can_place(id: StringName) -> bool:
	return _state == "ready" and order_valid and id == expected_receiver


func place_at_receiver(id: StringName) -> bool:
	# Идемпотентно: повторное E во время intake вернёт false, второй коробки нет.
	if not can_place(id):
		return false
	_state = "intake"
	_elapsed = 0.0
	_receiver = id
	return true


func tick(delta: float) -> void:
	# Тикает контроллер уровня. Не зависит от того, загружен ли приёмник.
	if _state != "intake":
		return
	_elapsed += delta
	if _elapsed >= T_TOTAL:
		_elapsed = T_TOTAL
		_state = "done"   # завершение/сохранение — задача 04, тут ничего не пишем


func snapshot() -> Dictionary:
	return {"state": _state, "intake_elapsed_s": _elapsed, "receiver_id": _receiver}
