extends ConditionLeaf

@export var key: StringName

func tick(_actor: Node, blackboard: Blackboard) -> int:
	return SUCCESS if blackboard.get_value(key, false) else FAILURE
