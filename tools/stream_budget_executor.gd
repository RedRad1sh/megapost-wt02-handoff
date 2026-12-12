extends "res://world/WorldStreamer.gd"
## Тестовый исполнитель с предсказуемой ценой атомарной работы.
var walls_built := 0
var macros_built := 0
func _ready() -> void:
	pass
func _resolve_player() -> void:
	pass
func _update_horizon_follow() -> void:
	pass
func _prune(_plans: Dictionary = {}) -> void:
	pass
func _advance_cell(cell: Vector3i, _deadline: int) -> bool:
	# Имитируется только стоимость атомарного исполнителя, не логика очереди.
	var start := Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < 15000:
		pass
	built_cells[cell] = {}
	return true
func _build_wall(_item: Array, _budget_usec: int = STREAM_BUDGET_USEC) -> void:
	walls_built += 1
func _ensure_macro(m: Vector3i) -> void:
	macros_built += 1
	built_macros[m] = null

