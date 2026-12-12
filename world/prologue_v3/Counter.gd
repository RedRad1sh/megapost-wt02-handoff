extends StaticBody3D
var order: Node

func get_prompt_text() -> String:
	if order.state == "counter":
		return "[%s] Взять посылку" % GameSettings.binding_label("interact")
	return ""

func interact_with_courier() -> void:
	order.take()
