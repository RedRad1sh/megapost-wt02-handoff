extends Node3D
## Один Носильщик и одна кассета; повторяемый обмен между двумя доками.

const Porter := preload("res://addons/megapost_carrier/Carrier.gd")
const Cassette := preload("res://addons/megapost_carrier/FreightCassette.tscn")
const Solids := preload("res://world/freight/FreightCollision.gd")
const MARKS := preload("res://world/freight/FreightMarkings.gd")
const ROUTE := [
	[&"walk", 1, 1], [&"pick", 0, 0], [&"walk", 0, 1], [&"drop", 0, 0],
	[&"walk", 1, -1], [&"walk", 1, 1], [&"pick", 0, 0], [&"walk", 0, -1],
	[&"drop", 0, 0], [&"walk", 1, -1],
]

var site: Dictionary
var carrier: Porter
var cargo: Node3D
var lane_cycles := 8
var phase := 0
var simulating := true
var _carrier_scene: PackedScene
var _waiting := false
var _rest := 0.8
var _failed := false


func configure(spec: Dictionary, carrier_scene: PackedScene) -> void:
	site = spec
	_carrier_scene = carrier_scene
	position = spec.origin
	rotation.y = float(spec.yaw)
	lane_cycles = clampi(floori((float(spec.length) - 24.0) / Porter.STRIDE), 7, 10)


func _ready() -> void:
	carrier = _carrier_scene.instantiate() as Porter
	var lane_half := float(lane_cycles) * Porter.STRIDE * 0.5
	carrier.position.x = -lane_half - Porter.STRIDE
	carrier.playback_rate = 1.55
	add_child(carrier)
	cargo = Cassette.instantiate() as Node3D
	cargo.position = Vector3(-lane_half, 0.0, 0.0) + Porter.DOCK
	add_child(cargo)
	Solids.carrier_bodies(carrier)
	Solids.cargo_body(cargo)
	MARKS.build(self, lane_half, Porter.DOCK.x, site.side)
	carrier.motion_finished.connect(_on_motion_finished)
	carrier.cargo_released.connect(_settle_cargo)


func set_simulating(active: bool) -> void:
	if simulating == active:
		return
	simulating = active
	carrier.sound_enabled = active
	carrier.set_physics_process(active and not _failed)
	set_physics_process(active and not _failed)


func _physics_process(delta: float) -> void:
	if _waiting:
		return
	_rest -= delta
	if _rest > 0.0:
		return
	var order: Array = ROUTE[phase]
	var accepted := false
	match order[0]:
		&"walk":
			var cycles := int(order[1]) if int(order[1]) > 0 else lane_cycles
			accepted = carrier.walk_cycles(cycles, int(order[2]))
		&"pick":
			accepted = carrier.pick_up(cargo)
		&"drop":
			accepted = carrier.set_down()
	_waiting = accepted
	if not accepted:
		_failed = true
		set_physics_process(false)
		carrier.set_physics_process(false)
		push_error("Freight post %s: carrier refused %s (phase %d)" % [site.id, order[0], phase])


func _on_motion_finished(clip: StringName) -> void:
	phase = (phase + 1) % ROUTE.size()
	_rest = 2.1 if clip == &"SetDown" else (1.2 if phase == 0 else 0.2)
	_waiting = false


func _settle_cargo(item: Node3D) -> void:
	# Компенсация сантиметровой погрешности ключа расцепления, без переброса между доками.
	var dock := carrier.dock_transform()
	if item.global_position.distance_to(dock.origin) < 0.03:
		item.global_transform = dock
