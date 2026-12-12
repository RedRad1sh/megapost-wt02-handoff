class_name IntakeController
extends Node

@export var adapter_path: NodePath
@export var auto_tick: bool = true
var _adapter: PrologueOrderAdapter


func _ready() -> void:
	if not adapter_path.is_empty():
		_adapter = get_node_or_null(adapter_path)


func bind(a: PrologueOrderAdapter) -> void:
	_adapter = a


func _process(delta: float) -> void:
	if auto_tick and _adapter != null:
		_adapter.tick(delta)
