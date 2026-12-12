extends ActionLeaf

@export_enum("Patrol", "Intercept", "Inspect", "Continue", "Charge", "Track until lock", "Pulse", "Cleared", "Lost", "Spent") var order := 0

func tick(actor: Node, _blackboard: Blackboard) -> int:
	actor.call(&"carry_out", order)
	return RUNNING
