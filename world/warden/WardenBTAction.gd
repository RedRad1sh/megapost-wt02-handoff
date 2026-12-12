extends ActionLeaf

@export_enum("Commit", "Melee", "Pulse", "Chase", "Search", "Aim", "Return", "Patrol") var order := 0

func tick(actor: Node, _blackboard: Blackboard) -> int:
	return RUNNING if actor.call(&"execute_order", order) else FAILURE
