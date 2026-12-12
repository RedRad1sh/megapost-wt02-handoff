class_name Ladder
extends Area3D

const TRIGGER_WIDTH := 1.2
const _MATS := preload("res://world/WorldMaterials.gd")
const _BATCH := preload("res://core/WorldBatch.gd")
const PROMPT := "[W/S] Лестница — подъём/спуск   [Пробел] Спрыгнуть"

@export var height: float = 24.5

var _built: bool = false

func _init() -> void:
	add_to_group("ladder_shaft")

func _ready() -> void:
	if _built:
		return
	_built = true
	_build_trigger()
	_build_visual()

func get_prompt_text() -> String:
	return PROMPT

func interact_with_courier() -> void:
	GameManager.status_message.emit("Лестница: держите W/S, чтобы подниматься и спускаться. Пробел — спрыгнуть.")

func _build_trigger() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(TRIGGER_WIDTH, height, TRIGGER_WIDTH)
	var cs := CollisionShape3D.new()
	cs.name = "Trigger"
	cs.shape = shape
	cs.position = Vector3(0, height * 0.5, 0)
	add_child(cs)

func _build_visual() -> void:
	var batch := _BATCH.new()
	var steel: Material = _MATS.steel()
	var dark: Material = _MATS.dark_steel()
	for side in [-1.0, 1.0]:
		batch.box(Vector3(side * 0.55, height * 0.5, -0.55), Vector3(0.09, height, 0.12), steel, false)
		for i in range(ceili(height / 1.8)):
			var y := minf(0.15 + i * 1.8, height - 0.1)
			batch.box(Vector3(side * 0.55, y, -0.72), Vector3(0.12, 0.10, 0.34), dark, false)
			batch.box(Vector3(side * 0.55, y, -0.49), Vector3(0.045, 0.045, 0.025), dark, false)
	for i in range(1, floori((height - 0.1) / 0.3) + 1):
		batch.box(Vector3(0, i * 0.3, -0.55), Vector3(1.1, 0.045, 0.08), steel, false)
	# Keep the climbing capsule and the top exit clear of cross-shaft geometry.
	var cage_top := 2.0 + floorf((height - 3.5) / 1.5) * 1.5
	if cage_top > 2.0:
		for angle in [0.0, PI * 0.25, PI * 0.5, PI * 0.75, PI]:
			batch.box(Vector3(cos(angle) * 0.8, (2.0 + cage_top) * 0.5, sin(angle) * 0.8), Vector3(0.035, cage_top - 2.0, 0.035), steel, false)
		var y := 2.0
		while y <= cage_top:
			for side in [-1.0, 1.0]:
				var start := Vector3(side * 0.55, y, -0.55)
				var end := Vector3(side * 0.8, y, 0)
				var delta := end - start
				batch.box((start + end) * 0.5, Vector3(0.045, delta.length(), 0.045), steel, false, Basis(Quaternion(Vector3.UP, delta.normalized())))
			for segment in 16:
				var a := float(segment) * PI / 16.0
				var b := float(segment + 1) * PI / 16.0
				var start := Vector3(cos(a) * 0.8, y, sin(a) * 0.8)
				var end := Vector3(cos(b) * 0.8, y, sin(b) * 0.8)
				var delta := end - start
				batch.box((start + end) * 0.5, Vector3(0.045, delta.length(), 0.045), steel, false, Basis(Quaternion(Vector3.UP, delta.normalized())))
			y += 1.5
	batch.commit(self)
