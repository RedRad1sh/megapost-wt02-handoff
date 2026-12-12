extends Node3D

func get_prompt_text() -> String:
	if GameManager.active_parcel == null:
		return "[E] Получить новую Посылку Дальнего Следования в окне транзитной станции"
	return "Активный заказ: " + GameManager.active_parcel.target_address

func interact_with_courier() -> void:
	if GameManager.active_parcel != null:
		GameManager.status_message.emit("Сначала оставьте текущую посылку на паллете: " + GameManager.active_parcel.target_address)
		return
	var cm: Node = get_tree().get_first_node_in_group("chunk_manager")
	if cm and cm.has_method("request_new_delivery_from_station"):
		cm.request_new_delivery_from_station()
