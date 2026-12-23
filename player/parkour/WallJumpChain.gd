extends RefCounted
## A wall kick arms the next jump. Only a collision with a new face can
## spend it. Opposite walls may be two shapes of one streamed city body.

const MIN_APPROACH := 0.8

var active := false
var _from := Vector3.ZERO
var _normal := Vector3.ZERO
var _surface := RID()
var _jump_until := -1.0
var _contact_until := -1.0

func reset() -> void:
	active = false
	_surface = RID()
	_jump_until = -1.0
	_contact_until = -1.0

func launch(normal: Vector3) -> void:
	reset()
	active = true
	_from = normal

func request(clock: float, buffer: float) -> void:
	_jump_until = clock + buffer

func pending(clock: float) -> bool:
	return active and clock <= _jump_until

# The long side rays can see across a narrow shaft. Keep running along
# glancing walls, but let the player finish a crossing and choose a jump first.
func allows_run(clock: float, approach: float) -> bool:
	return not active or (approach < MIN_APPROACH and clock > _contact_until and not pending(clock))

func _touch(m, incoming: Vector3) -> void:
	var body: CharacterBody3D = m.body
	if _surface.is_valid() or not body.is_on_wall():
		return
	for i in body.get_slide_collision_count():
		var hit := body.get_slide_collision(i)
		var n := hit.get_normal()
		if absf(n.y) > 0.20 or not hit.get_collider() is StaticBody3D:
			continue
		n = n.slide(Vector3.UP).normalized()
		# An adjoining seam, or sliding along a wall, isn't another takeoff.
		if n.dot(_from) > 0.30 or incoming.dot(n) > -MIN_APPROACH:
			continue
		_normal = n
		_surface = hit.get_collider_rid()
		_contact_until = m.clock + m.tuning.wall_jump_grace
		return

func _supported(m) -> bool:
	# Recheck the actual face at takeoff. A thin vertical pier is sufficient,
	# a handrail, a corner glanced in passing or an unloaded chunk is not.
	for height: float in [0.65, 1.35]:
		var start: Vector3 = m.body.global_position + Vector3.UP * height
		var hit: Dictionary = m.raycast(start, start - _normal * (m.cap.radius + 0.12))
		if hit.is_empty() or hit.rid != _surface or _normal.dot(hit.normal) < 0.92:
			return false
	return true

func after_move(m, incoming: Vector3) -> bool:
	if not active: return false
	if m.body.velocity.y < m.tuning.wallrun_end_fall_speed or m.body.is_on_ceiling():
		reset()
		return false
	_touch(m, incoming)
	# Once the window closes, the same held button must not start a
	# second vertical climb from rest against this face.
	if _surface.is_valid() and m.clock > _contact_until:
		return false
	if not _surface.is_valid() or not pending(m.clock) or not _supported(m):
		return false

	# Carry the stride parallel to the wall without adding speed on each hop.
	var limit: float = m.tuning.speed_sprint
	var push := minf(m.tuning.wallclimb_kick_back_speed, limit)
	var along := incoming.slide(_normal).limit_length(sqrt(maxf(0.0, limit * limit - push * push)))
	var impulse: Vector3 = _normal * push + along + Vector3.UP * m.tuning.wall_jump_up_speed
	m.body.velocity = impulse
	m.air_peak_y = m.body.global_position.y
	m.walls.last_wall_normal = _normal
	m.ev(&"wall_rebound", {"normal": _normal})
	launch(_normal)
	return true
