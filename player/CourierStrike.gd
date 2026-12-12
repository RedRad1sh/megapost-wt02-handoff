extends RefCounted
## Один короткий удар. Физический контакт приходится на вынос кисти в Punch_Jab.

const CLIP := "Punch_Jab"
const RATE := 1.25
const CONTACT := 0.16
const DURATION := 0.70
const REACH := 1.20

var elapsed := -1.0


func start() -> bool:
	if elapsed >= 0.0:
		return false
	elapsed = 0.0
	return true


func advance(delta: float, allowed: bool) -> bool:
	if elapsed < 0.0:
		return false
	if not allowed:
		elapsed = -1.0
		return false
	var contact := elapsed < CONTACT and elapsed + delta >= CONTACT
	elapsed += delta
	if elapsed >= DURATION:
		elapsed = -1.0
	return contact


func contact(courier: CharacterBody3D, camera: Camera3D) -> void:
	var origin := camera.global_position
	var ray := PhysicsRayQueryParameters3D.create(origin, origin - camera.global_basis.z.normalized() * REACH, courier.collision_mask, [courier.get_rid()])
	ray.hit_from_inside = true
	var hit := courier.get_world_3d().direct_space_state.intersect_ray(ray)
	var actor := hit.get("collider") as Node3D
	if actor == null or not actor.is_in_group(&"warden_781"):
		return
	var encounter := actor.get_node_or_null("Encounter")
	if encounter != null:
		encounter.call("receive_courier_strike", courier)
