extends "res://player/PlayerCourier.gd"
## Only the V3 scene uses this subclass. E and the player's drop binding
## resolve the same receiver. Loose physical copies cannot be thrown.
func throw_or_drop_held_object(_force: float = 3.5) -> void:
	var target := _ray_target("interact_with_courier")
	if target is Receiver6B:
		target.interact_with_courier()

func get_interaction_prompt() -> String:
	if is_holding_something and not _ray_target("get_prompt_text"):
		return ""
	return super.get_interaction_prompt()

func release_at_tray() -> void:
	_on_parcel_cleared()

func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	if not is_holding_something:
		return
	# Carry below the sight line, tuck the parcel when both hands are busy.
	var hands := parkour.state in [ParkourMotor.S.LEDGE_HANG,ParkourMotor.S.LEDGE_PULLUP,
		ParkourMotor.S.LEDGE_LEAP,ParkourMotor.S.VAULT,ParkourMotor.S.ROLL]
	var near_wall := interact_ray.is_colliding() and camera.global_position.distance_to(interact_ray.get_collision_point()) < 0.79
	held_parcel_slot.visible = not (hands or near_wall or _recovering)
	held_parcel_slot.scale = Vector3.ONE * 0.73
	held_parcel_slot.position = Vector3(0.01,-0.07,0.0)

func has_grapple() -> bool:
	return false
