extends Node3D

const DROP := 42.0
const TRAVEL_SECONDS := 7.5
var order: Node
var moving := false
var at_bottom := false
var elapsed := 0.0

@onready var cabin: AnimatableBody3D = $Cabin

func _ready() -> void:
	_set_gate($UpperGate, false)
	_set_gate($LowerGate, true)
	set_physics_process(false)

func _set_gate(gate: StaticBody3D, closed: bool) -> void:
	gate.visible = closed
	gate.get_node("Hull").set_deferred("disabled", not closed)

func get_prompt_text() -> String:
	if order and order.state == "counter":
		return "Заберите посылку в окне 12-С"
	if moving:
		return "Подъёмник в пути"
	return "[%s] Грузовой подъёмник · пуск / вызов" % GameSettings.binding_label("interact")

# PlayerCourier resolves interact_with_courier by walking up from its ray hit.
func interact_with_courier() -> void:
	var rider := get_tree().get_first_node_in_group("player_courier") as CharacterBody3D
	if rider == null or moving or (order and order.state == "counter"):
		return
	var p := to_local(rider.global_position)
	var cabin_y := -DROP if at_bottom else 0.0
	var on_board := absf(p.y - cabin_y) < 0.6 and absf(p.x) < 2.52 and absf(p.z) < 2.52
	var call_from_top := at_bottom and absf(p.y) < 0.55 and p.z < -3.42 and p.z > -6.7
	var call_from_bottom := not at_bottom and absf(p.y + DROP) < 0.55 and p.z > 3.42 and p.z < 6.7
	if on_board or ((call_from_top or call_from_bottom) and absf(p.x) < 2.7):
		start_travel()

func start_travel() -> void:
	if moving:
		return
	moving = true
	elapsed = 0.0
	_set_gate($UpperGate, true)
	_set_gate($LowerGate, true)
	set_physics_process(true)

func _physics_process(dt: float) -> void:
	elapsed = minf(TRAVEL_SECONDS, elapsed + dt)
	var progress := 0.5 - 0.5 * cos(PI * elapsed / TRAVEL_SECONDS)
	cabin.position.y = lerpf(-DROP, 0.0, progress) if at_bottom else -DROP * progress
	if elapsed >= TRAVEL_SECONDS:
		at_bottom = not at_bottom
		moving = false
		_set_gate($UpperGate, at_bottom)
		_set_gate($LowerGate, not at_bottom)
		set_physics_process(false)

func restore_lower_landing() -> void:
	at_bottom = true
	cabin.sync_to_physics = false
	cabin.position.y = -DROP
	cabin.sync_to_physics = true
	_set_gate($UpperGate, true)
	_set_gate($LowerGate, false)
