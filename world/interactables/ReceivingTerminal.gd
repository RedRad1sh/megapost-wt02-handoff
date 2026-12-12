extends StaticBody3D
## Терминал автомата приёмной ячейки: подсказка и действие делегируются ReceivingCell (родителю).

func get_prompt_text() -> String:
	return get_parent().get_prompt_text()


func interact_with_courier() -> void:
	get_parent().interact_with_courier()
