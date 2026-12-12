extends ConditionLeaf

@export var fact: StringName

func tick(_actor: Node, blackboard: Blackboard) -> int:
	return SUCCESS if blackboard.get_value(fact, false) else FAILURE
