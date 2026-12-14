extends StaticBody3D
var order: Node

func get_prompt_text() -> String:
	if order.state == "counter":
		return "[%s] Взять посылку · 6-Б" % GameSettings.binding_label("interact")
	return ""

func interact_with_courier() -> void:
	if order.state == "counter":
		order.take()
