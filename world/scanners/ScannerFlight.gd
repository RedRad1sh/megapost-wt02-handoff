extends RefCounted
## Полёт, удержание дистанции и поворот корпуса. Состояние задаёт ScannerBrain.

const RADIUS := 6.1
const HEIGHT := 2.34
const PATROL_SPEED := 2.6
const APPROACH_SPEED := 6.3
const DEPART_SPEED := 6.0
const EYE_CLEARANCE := 3.6
const HULL_RADIUS := 0.88
const STATION_ANGLE := 0.37

var body: Node3D
var target: Node3D
var camera: Camera3D
var origin: Vector3
var number: int
var velocity := Vector3.ZERO
var side := 1.0
var _anchor_forward := Vector3.FORWARD
var _hold := Vector3.ZERO
var _clock := 0.0
var _route_to := Vector3.INF
var _route_until := 0.0
var _space_mask := 0xffffffff
var _ignore: Array[RID] = []

func configure(unit: Node3D, player: Node3D, view: Camera3D, home: Vector3, uid: int) -> void:
	body = unit
	target = player
	camera = view
	origin = home
	number = uid
	_clock = float(posmod(uid, 107))
	if target is CollisionObject3D:
		_ignore.append((target as CollisionObject3D).get_rid())
	if target is PhysicsBody3D and (target as PhysicsBody3D).collision_mask != 0:
		_space_mask = (target as PhysicsBody3D).collision_mask

func ignore_body(other: CollisionObject3D) -> void:
	_ignore.append(other.get_rid())

func _forward() -> Vector3:
	var f := -camera.global_basis.z if is_instance_valid(camera) else -target.global_basis.z
	f.y = 0.0
	if f.length_squared() < 0.01:
		f = -target.global_basis.z
		f.y = 0.0
	return f.normalized() if f.length_squared() > 0.001 else Vector3.FORWARD

func _eye() -> Vector3:
	return camera.global_position if is_instance_valid(camera) else target.global_position + Vector3.UP * 1.6

func begin_inspection() -> void:
	_hold = body.global_position
	# Камера задаёт только начальный ракурс. Быстрый поворот головы не тащит дрон по кругу.
	_anchor_forward = _forward()
	var rel := body.global_position - target.global_position
	var x := rel.dot(_forward().cross(Vector3.UP))
	side = signf(x) if absf(x) > 0.4 else (1.0 if posmod(number,2) == 0 else -1.0)
	_route_until = 0.0
	_route_to = Vector3.INF

func _station(f: Vector3, attempt: float, elapsed: float, sweep: bool) -> Vector3:
	var arc := STATION_ANGLE + (0.07 * sin(elapsed * 0.78) if sweep else 0.0)
	var dir := f * cos(arc) + f.cross(Vector3.UP) * sin(arc) * attempt
	# Присед снижает станцию, не линзу камеры: сигнал остаётся различимым и сидя.
	var posture := clampf(_eye().y - target.global_position.y - 1.65,-0.75,0.0)
	return target.global_position + dir * RADIUS + Vector3.UP * (HEIGHT + posture + (0.20 * sin(elapsed * 1.12) if sweep else 0.0))

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a,b,_space_mask,_ignore)
	q.hit_from_inside = true
	return body.get_world_3d().direct_space_state.intersect_ray(q)

func _station_goal(elapsed: float, sweep: bool) -> Vector3:
	var f := _anchor_forward
	# Keep a flank through the scan. Switch only when the current flank is actually behind a wall.
	if _route_until <= 0.0 or _route_to == Vector3.INF:
		_route_until = 0.24
		var candidate := _station(f,side,elapsed,sweep)
		var eye := _eye()
		var obstruction := _ray(eye,candidate)
		if not obstruction.is_empty():
			var alt := _station(f,-side,elapsed,sweep)
			if _ray(eye,alt).is_empty():
				side = -side
				candidate = alt
			else:
				# Narrow room: never pull a flier through the wall or park it on the camera.
				var safe: Vector3 = obstruction.position - eye.direction_to(candidate) * (HULL_RADIUS + 0.2)
				candidate = safe if safe.distance_to(eye) > EYE_CLEARANCE + HULL_RADIUS else body.global_position
		_route_to = candidate
	return _route_to

func at_station() -> bool:
	if _route_to == Vector3.INF: return false
	var d := body.global_position.distance_to(_eye())
	return d >= EYE_CLEARANCE + HULL_RADIUS and d < RADIUS + 2.0 and body.global_position.distance_to(_route_to) <= 1.6

func step(mode: String, age: float, delta: float, near: bool, gaze := Vector3.INF) -> void:
	_clock += delta
	_route_until -= delta
	var goal: Vector3
	var facing: Vector3
	var speed := APPROACH_SPEED
	match mode:
		"PATROL":
			goal = origin + Vector3(sin(_clock*0.17 + number)*26.0, sin(_clock*0.31 + number*2.0)*4.0, cos(_clock*0.13 + number)*24.0)
			facing = goal
			speed = PATROL_SPEED
		"OBSERVE":
			goal = _hold
			facing = gaze
			speed = 1.0
		"CHARGE", "DISCHARGE":
			goal = body.global_position
			facing = gaze
			speed = 0.0
		"LEAVE":
			goal = origin
			facing = gaze if age < 0.85 else goal
			speed = DEPART_SPEED
		_:
			goal = _station_goal(age, mode == "SCAN")
			if mode == "WARNING":
				speed = 8.2
			facing = gaze if gaze.is_finite() else target.global_position + Vector3.UP
	# Walk around the personal clearance circle if the destination jumped across it on a camera turn.
	var pos := body.global_position
	if near:
		var eye := _eye()
		var radial := Vector3(pos.x-eye.x,0,pos.z-eye.z)
		var wish := Vector3(goal.x-pos.x,0,goal.z-pos.z)
		var close := radial + wish * clampf(-radial.dot(wish) / maxf(0.001,wish.length_squared()), 0.0, 1.0)
		if close.length_squared() < EYE_CLEARANCE * EYE_CLEARANCE and radial.length() > EYE_CLEARANCE and wish.length_squared() > 0.6:
			var away := radial.normalized()
			var tangent := Vector3(-away.z,0,away.x)
			var handed := tangent.dot(wish)
			tangent *= signf(handed) if absf(handed) > 0.05 else side
			goal = Vector3(eye.x,goal.y,eye.z) + away * maxf(EYE_CLEARANCE + 0.9,radial.length() - 1.2) + tangent * 3.0
	var d := goal - pos
	var want := d.normalized() * minf(speed, d.length() * 2.5)
	velocity = velocity.lerp(want,1.0 - exp(-4.0 * delta))
	var next := pos + velocity * delta
	if near:
		var eye := _eye()
		var rel := next - eye
		if rel.length_squared() < EYE_CLEARANCE * EYE_CLEARANCE:
			# Last resort when the courier dashes directly into the unit. No camera transforms are touched.
			var normal := rel.normalized() if rel.length() > 0.05 else _forward().cross(Vector3.UP) * side
			next = eye + normal * EYE_CLEARANCE
			velocity -= normal * minf(0.0,velocity.dot(normal))
		if not next.is_equal_approx(pos):
			var direction := pos.direction_to(next)
			var hit := _ray(pos,next + direction * HULL_RADIUS)
			if not hit.is_empty():
				var travel := maxf(0.0,pos.distance_to(hit.position) - HULL_RADIUS - 0.02)
				next = pos + direction * minf(travel,pos.distance_to(next))
				# Не застревать при неглубоком контакте со стеной.
				var n: Vector3 = hit.normal
				var slide := velocity.slide(n) if not n.is_zero_approx() else Vector3.ZERO
				var side_step := slide * delta
				if side_step.length_squared() > 0.000001 and _ray(next, next + side_step + side_step.normalized() * HULL_RADIUS).is_empty():
					next += side_step
					velocity = slide
				else:
					velocity = Vector3.ZERO
	body.global_position = next
	var to := facing - next
	if Vector2(to.x,to.z).length_squared() > 0.0025:
		body.rotation.y = lerp_angle(body.rotation.y,atan2(-to.x,-to.z),1.0-exp(-5.0*delta))
	# Небольшой крен на развороте и наклон к курьеру. Остальное даёт подвес оптики.
	var look_down := 0.0
	if mode not in ["PATROL", "LEAVE"]:
		look_down = clampf(atan2(to.y - 0.21, maxf(0.1, Vector2(to.x,to.z).length())) + 0.13, -0.72, 0.44)
	var bank := clampf(-velocity.dot(body.global_basis.x) * 0.020, -0.12, 0.12)
	body.rotation.x = lerp_angle(body.rotation.x, look_down, 1.0-exp(-4.6*delta))
	body.rotation.z = lerp_angle(body.rotation.z, bank, 1.0-exp(-3.9*delta))
