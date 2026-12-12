extends RefCounted
## A unilateral spring cable. The winch changes its length; it never moves the body.
const Edge := preload("res://player/parkour/GrappleEdge.gd")
enum Phase { IDLE, CAST, REEL, LIFT, FLIGHT, RETRACT }
const RANGE := Edge.RANGE
const RETRACT_TIME := 0.26
const TAKEUP := 0.09
const WINCH_SPEED := 12.0
const WINCH_ACCEL := 150.0
const MIN_LENGTH := 0.78
const STIFFNESS := 144.0
const DAMPING := 18.0
const MAX_PULL := 142.0
const DRAG_START := 8.0
const LOADED_DRAG := 0.58
const HEAVE_TIME := 0.16
const PUSH_TIME := 0.115
const LIP_EXIT_SPEED := 3.8

var phase := Phase.IDLE
var age := 0.0
var pose := 0.0
var flight := 0.0
var edge: Dictionary = {}
var preview: Dictionary = {}
var last_result: StringName = &""
var cable_length := 0.0
var tension := 0.0 # acceleration along the line, m/s²
var slack := 0.0
var touchdown_speed := 0.0
var _cast_length := 0.0
var _reel_speed := 0.0
var _stall := 0.0
var _heave_impulse := 0.0
var _push_impulse := 0.0
var _preview_left := 0.0
var _travel_age := 0.0
var _detach_at := 0.0
var _retract_start := 0.0

func active() -> bool:
	return phase >= Phase.CAST and phase <= Phase.FLIGHT

func line_reach() -> float:
	match phase:
		Phase.CAST: return clampf(age / flight, 0.0, 1.0)
		Phase.REEL: return 1.0
		Phase.LIFT, Phase.FLIGHT: return 1.0 - smoothstep(0.0, RETRACT_TIME, _travel_age - _detach_at)
		Phase.RETRACT: return _retract_start * (1.0 - smoothstep(0.0, RETRACT_TIME, age))
	return 0.0

func inspect(body: CharacterBody3D, eye: Transform3D, radius: float, dt: float) -> void:
	if active():
		return
	if phase == Phase.RETRACT:
		age += dt
		if age < RETRACT_TIME:
			return
		reset()
	_preview_left -= dt
	if _preview_left <= 0.0:
		_preview_left = 0.04 if Edge.falling(body) else 0.085
		preview = Edge.aimed(body, eye, radius)

func begin(eye: Vector3, target: Dictionary) -> bool:
	if active() or target.is_empty():
		return false
	edge = target
	preview = {}
	flight = clampf(eye.distance_to(edge.lip) / 100.0, 0.105, 0.31)
	phase = Phase.CAST
	age = 0.0
	pose = 0.0
	_travel_age = 0.0
	_reel_speed = 0.0
	_stall = 0.0
	touchdown_speed = 0.0
	cable_length = 0.0
	slack = 0.0
	tension = 0.0
	last_result = &""
	return true

func reset() -> void:
	phase = Phase.IDLE
	preview = {}
	edge = {}
	cable_length = 0.0
	tension = 0.0
	slack = 0.0
	pose = 0.0
	age = 0.0
	_preview_left = 0.0

func finish(result: StringName) -> void:
	_retract_start = line_reach()
	last_result = result
	phase = Phase.RETRACT
	age = 0.0
	preview = {}
	tension = 0.0
	_preview_left = 0.0

func advance(body: CharacterBody3D, radius: float, gravity: float, air_accel: Vector3, dt: float) -> void:
	age += dt
	_travel_age += dt
	# Same gravity as ordinary parkour, including while the cable is taut.
	body.velocity += (air_accel - Vector3.UP * gravity) * dt
	var harness := Edge.harness(body)
	if _travel_age > 5.0:
		finish(&"timeout")
	elif phase <= Phase.LIFT and not Edge.exists_now(body, edge):
		finish(&"lost_edge")
	elif phase <= Phase.REEL and not Edge.visible_line(body, harness, edge):
		finish(&"blocked")
	else:
		match phase:
			Phase.CAST:
				pose = 0.30 * minf(age / flight, 1.0)
				if age >= flight:
					# Cable pays out during the shot. Latching never sets velocity.
					cable_length = maxf(MIN_LENGTH, harness.distance_to(Edge.latch_point(edge)) + TAKEUP)
					_cast_length = cable_length
					slack = TAKEUP
					phase = Phase.REEL
					age = 0.0
			Phase.REEL:
				_apply_tension(body, harness, dt)
				var paid_in := clampf(1.0 - cable_length / _cast_length, 0.0, 1.0)
				pose = 0.31 + paid_in * 0.29 + 0.10 * smoothstep(2.0, 60.0, tension)
				if _at_lip(body, radius):
					_begin_lift(body, gravity)
			Phase.LIFT:
				pose = lerpf(0.69, 0.89, smoothstep(0.0, 0.34, age))
				body.velocity.y += _heave_impulse * _impulse_fraction(HEAVE_TIME, dt)
				var lip: Vector3 = edge.lip
				var normal: Vector3 = edge.normal
				if body.global_position.y >= lip.y + 0.085 and age >= HEAVE_TIME:
					# A hand pushes off the top only after the capsule can clear it.
					# Only the wall-normal component receives this finite impulse.
					_push_impulse = clampf(LIP_EXIT_SPEED + body.velocity.dot(normal), -5.0, 5.0)
					phase = Phase.FLIGHT
					age = 0.0
				elif age > HEAVE_TIME and body.velocity.y <= 0.0:
					finish(&"missed_crest")
			Phase.FLIGHT:
				body.velocity -= (edge.normal as Vector3) * (_push_impulse * _impulse_fraction(PUSH_TIME, dt))
				pose = lerpf(0.89, 1.0, smoothstep(0.0, 0.24, age))

	var from := body.global_position
	var was_grounded := body.is_on_floor()
	var down_speed := maxf(0.0, -body.velocity.y)
	var snap := body.floor_snap_length
	body.floor_snap_length = 0.0
	body.move_and_slide()
	body.floor_snap_length = snap
	if active():
		_absorb_wall_contact(body)
	if phase == Phase.FLIGHT and body.is_on_floor():
		touchdown_speed = down_speed
		var lip: Vector3 = edge.lip
		var normal: Vector3 = edge.normal
		var reached := (body.global_position - lip).dot(normal) < -radius * 0.55 \
			and absf(body.global_position.y - float(edge.floor.y)) < 0.16
		finish(&"landed" if reached else &"landed_elsewhere")
	elif phase == Phase.FLIGHT and body.global_position.y < float(edge.floor.y) - 0.25:
		finish(&"missed_floor")
	elif not active() and not was_grounded and body.is_on_floor():
		touchdown_speed = down_speed
	elif phase == Phase.REEL:
		var stalled := tension > 14.0 and from.distance_squared_to(body.global_position) < 0.000004
		_stall = _stall + dt if stalled else 0.0
		if _stall > 0.32:
			finish(&"blocked")

func _absorb_wall_contact(body: CharacterBody3D) -> void:
	# Godot can stop the capsule at a wall yet leave the requested inward
	# velocity intact. Do not store that blocked speed and launch it over the lip.
	# Remove only motion into actual wall contacts; keep the up/sideways swing.
	for i in body.get_slide_collision_count():
		var collision := body.get_slide_collision(i)
		var normal := collision.get_normal()
		if absf(normal.y) > 0.28:
			continue
		normal = normal.slide(Vector3.UP).normalized()
		var into_wall := body.velocity.dot(normal)
		if into_wall < 0.0:
			body.velocity -= normal * into_wall

func _apply_tension(body: CharacterBody3D, harness: Vector3, dt: float) -> void:
	var to_anchor := Edge.latch_point(edge) - harness
	var distance := to_anchor.length()
	_reel_speed = move_toward(_reel_speed, minf(WINCH_SPEED, 1.3 + (cable_length - MIN_LENGTH) * 4.4), WINCH_ACCEL * dt)
	var shortening := minf(maxf(0.0, cable_length - MIN_LENGTH), _reel_speed * dt)
	cable_length -= shortening
	var stretch := distance - cable_length
	slack = maxf(0.0, -stretch)
	tension = 0.0
	if stretch <= 0.0:
		return
	var along := to_anchor / distance
	var stretch_rate := shortening / dt - body.velocity.dot(along)
	tension = clampf(STIFFNESS * stretch + DAMPING * stretch_rate, 0.0, MAX_PULL)
	body.velocity += along * (tension * dt)
	# Soft speed-dependent damping while under load. It reduces overspeed
	# before a facade impact, but never locks a direction or erases momentum.
	if tension > 0.0:
		var excess := maxf(0.0, body.velocity.length() - DRAG_START)
		body.velocity *= exp(-LOADED_DRAG * excess * dt)

func _at_lip(body: CharacterBody3D, radius: float) -> bool:
	var lip: Vector3 = edge.lip
	var normal: Vector3 = edge.normal
	var rel := body.global_position - lip
	var outward := rel.dot(normal)
	var sideways := rel.dot(Vector3.UP.cross(normal))
	if outward > radius + 0.29 or outward < -radius or absf(sideways) > 1.18:
		return false
	if rel.y < -1.96 or rel.y > 2.0 or body.velocity.y < -1.6:
		return false
	return Edge.can_heave(body, edge, radius, true)

func _begin_lift(body: CharacterBody3D, gravity: float) -> void:
	var rise := maxf(0.0, float(edge.lip.y) + Edge.HEAVE_APEX - body.global_position.y)
	# Budget a short arm heave at contact, not a series of target positions.
	_heave_impulse = clampf(sqrt(2.0 * gravity * rise) + gravity * HEAVE_TIME * 0.40 - body.velocity.y, 0.0, 10.8)
	phase = Phase.LIFT
	_detach_at = _travel_age
	age = 0.0
	tension = 0.0

func _impulse_fraction(duration: float, dt: float) -> float:
	return smoothstep(0.0, duration, age) - smoothstep(0.0, duration, age - dt)
