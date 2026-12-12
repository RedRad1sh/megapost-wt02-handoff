extends RefCounted

const Footing := preload("res://world/warden/WardenFooting.gd")

static func flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


## Yaw only: the donor mesh faces local +Z.
static func turn(actor: CharacterBody3D, point: Vector3, delta: float, speed: float) -> float:
	var d := flat(point - actor.global_position)
	if d.length_squared() < 0.007:
		return 1.0
	var yaw := atan2(d.x, d.y)
	actor.rotation.y = rotate_toward(actor.rotation.y, yaw, speed * delta)
	return cos(yaw - actor.rotation.y)


## Cheap, local turn around a blocker. No navmesh rebuilds for the streamed slab.
static func detour(actor: CharacterBody3D, goal: Vector3, footing: Footing, exclude: Array[RID]) -> Vector3:
	var from := actor.global_position
	var delta := Vector3(goal.x - from.x, 0.0, goal.z - from.z)
	if delta.length_squared() < 0.50:
		return goal
	var direction := delta.normalized()
	var test := from + direction * minf(2.2, delta.length())
	if _clear(actor, from, test, exclude):
		return goal
	var side := direction.cross(Vector3.UP)
	var best := from
	var score := INF
	for sign_: float in [-1.0, 1.0]:
		for distance: float in [1.2, 2.2, 3.4]:
			var step := footing.project(flat(from + side * sign_ * distance + direction * 0.35))
			var alt := Vector3(step.x, from.y, step.y)
			if alt.distance_squared_to(from) > 0.30 and footing.can_traverse(flat(from), step) and _clear(actor, from, alt, exclude):
				var along := alt.move_toward(goal, 2.0)
				var weight := alt.distance_squared_to(goal) + (8.0 if not _clear(actor, alt, along, exclude) else 0.0)
				if weight < score:
					best = alt
					score = weight
	return best


static func _clear(actor: CharacterBody3D, from: Vector3, to: Vector3, exclude: Array[RID]) -> bool:
	var height := Vector3.UP * 0.72
	var ray := PhysicsRayQueryParameters3D.create(from + height, to + height, actor.collision_mask, exclude)
	return actor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
