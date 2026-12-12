extends AnimatableBody3D
## Физический адресат обычного попадания. Столкновение само по себе нейтрально.
func notify_attacked(attacker: Node) -> void:
	get_parent().call(&"notify_attacked", attacker)

func take_damage(amount: float, attacker: Node = null) -> void:
	if amount > 0.0:
		notify_attacked(attacker)
