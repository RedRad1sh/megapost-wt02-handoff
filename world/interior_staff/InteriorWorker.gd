extends StaticBody3D
## Ambient shift worker. The imported rig drives the mesh; the player's own rig is untouched.

var role: StringName
var _player: AnimationPlayer
var _idle: StringName = &"ShiftIdle"
var _task: StringName
var _remaining := 0.0
var _working := false
var _awake := true
var _seed_value := 0

func prepare(scene: PackedScene, site: Dictionary) -> void:
	role = site.role
	_seed_value = int(site.seed)
	name = "PostalCourier" if role == &"courier" else "ShiftMechanic"
	var at_bench: bool = role == &"mechanic" and site.get("support", &"") == &"repair_workbench"
	if role == &"courier":
		_task = &"CheckRoute"
	elif at_bench:
		_idle = &"BenchRest"
		_task = &"BenchFile"
	add_to_group(&"interior_shift_worker")
	collision_layer = 1
	collision_mask = 0
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.68
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5
	add_child(shape)
	var body := scene.instantiate() as Node3D
	body.name = "Actor"
	add_child(body)
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		mi.layers = 2
		mi.extra_cull_margin = 0.25
		if role == &"mechanic" and mi.name in [&"BenchJob", &"MillFile"]:
			mi.visible = at_bench
	var players := body.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_player = players[0] as AnimationPlayer

func _ready() -> void:
	if _player == null or not _player.has_animation(_idle) or (not _task.is_empty() and not _player.has_animation(_task)):
		push_error("Interior staff: missing authored clips for %s" % role)
		set_process(false)
		return
	_player.get_animation(_idle).loop_mode = Animation.LOOP_LINEAR
	if not _task.is_empty():
		_player.get_animation(_task).loop_mode = Animation.LOOP_LINEAR
	_switch(role == &"mechanic" and not _task.is_empty(), true)
	# Cabinet: AnimationPlayer loops ShiftIdle itself. Do not restart or crossfade it.
	set_process(not _task.is_empty())

func _switch(work: bool, first := false) -> void:
	_working = work
	var clip := _task if work else _idle
	var length := _player.get_animation(clip).length
	_player.play(clip, 0.0 if first else 0.35)
	var phase := float(posmod(_seed_value, 17)) / 17.0 * length if first else 0.0
	if first:
		_player.seek(phase, true)
	_remaining = length * (1.0 if work else 2.0) - phase

func _process(dt: float) -> void:
	_remaining -= dt
	if _remaining <= 0.0:
		_switch(not _working)

func update_range(dist: float) -> void:
	if _player == null:
		return
	var wake := dist < (45.0 if _awake else 36.0)
	if wake != _awake:
		_awake = wake
		_player.active = wake
		set_process(wake and not _task.is_empty())
