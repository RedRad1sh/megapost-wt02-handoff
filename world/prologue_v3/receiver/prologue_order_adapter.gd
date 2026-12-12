class_name PrologueOrderAdapter
extends Node
# Один вход к заказу. Переключается между автозагрузкой и инъекцией заглушки.

@export var use_autoload: bool = true
@export var autoload_node: NodePath = NodePath("/root/PrologueOrder")
@export var injected_order: NodePath   # для тестов: путь к PrologueOrderStub

var _cached: Object = null


func _order() -> Object:
	if _cached != null and is_instance_valid(_cached):
		return _cached
	if not use_autoload and not injected_order.is_empty():
		_cached = get_node_or_null(injected_order)
	elif use_autoload:
		_cached = get_node_or_null(autoload_node)
	return _cached


func can_place(id: StringName) -> bool:
	var o := _order()
	if o == null:
		return false
	if o.has_method("can_place"):
		return bool(o.can_place(id))
	return String(_snap(o).get("state", "")) == "ready"   # запасной вариант


func place_at_receiver(id: StringName) -> bool:
	var o := _order()
	if o == null or not o.has_method("place_at_receiver"):
		return false
	return bool(o.place_at_receiver(id))


func snapshot() -> Dictionary:
	return _snap(_order())


func _snap(o: Object) -> Dictionary:
	if o == null or not o.has_method("snapshot"):
		return {"state": "none", "intake_elapsed_s": 0.0}
	return o.snapshot()


func tick(delta: float) -> void:
	# Единственное место, где мне нужен метод заказа сверх контракта — см. примечание.
	var o := _order()
	if o == null:
		return
	if o.has_method("tick"):
		o.tick(delta)
	elif o.has_method("advance_intake"):
		o.advance_intake(delta)
	# иначе считаем, что заказ сам тикает в своём _process (pull-режим)
