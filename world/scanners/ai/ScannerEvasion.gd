extends RefCounted
## Измеряет собственное горизонтальное движение курьера от наблюдателя.
## Сближение дрона, бег поперёк, поворот камеры и высота не увеличивают счётчик.

const MIN_SPEED := 4.45
const MIN_OUTWARD := 3.2
const BREAK_TIME := 0.40
const FORGET_AFTER := 3.6
const FIRST_TIME := 0.70
const FIRST_METRES := 3.20
const LONG_TIME := 2.80
const LONG_METRES := 13.0
const MAX_ATTEMPTS := 3

var attempts := 0
var calm := 0.0
var running := false
var sustained := false
var _time := 0.0
var _metres := 0.0
var _counted := false

func break_run() -> void:
	running = false
	sustained = false
	_time = 0.0
	_metres = 0.0
	_counted = false

func reset() -> void:
	break_run()
	attempts = 0
	calm = 0.0

func sample(step: Vector3, separation: Vector3, dt: float) -> void:
	var radial := Vector2(separation.x, separation.z)
	var stride := Vector2(step.x, step.z)
	var outward := stride.dot(radial.normalized())
	running = stride.length() >= dt * MIN_SPEED and outward >= dt * MIN_OUTWARD
	if not running:
		calm += dt
		if calm >= BREAK_TIME:
			break_run()
		if calm >= FORGET_AFTER:
			attempts = 0
		return
	calm = 0.0
	_time += dt
	_metres += outward
	if not _counted and _time >= FIRST_TIME and _metres >= FIRST_METRES:
		attempts += 1
		_counted = true
	sustained = _time >= LONG_TIME and _metres >= LONG_METRES

func is_persistent() -> bool:
	return running and (attempts >= MAX_ATTEMPTS or sustained)
