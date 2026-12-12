extends Node
## Perception and short-term memory for the Beehave leaves. No state transitions happen in step().
const BEHAVIOR := preload("res://world/scanners/ai/ScannerBehavior.tscn")
const THINK := 0.10
const DETECT := 40.0
const SHOT_RANGE := 23.5
const SCAN_SECONDS := 7.0
const WARN_SECONDS := 0.78
const LOCK_AFTER := 0.32
const EVADE_SPEED := 4.45
const EVADE_METRES := 1.35
const EVADE_TIME := 0.23
const CONTACT_OWNER := &"megapost_scanner_inspector"

enum Order { PATROL, INTERCEPT, INSPECT, CONTINUE, CHARGE, TRACK, PULSE, CLEARED, LOST, SPENT }
var has_sight := false
var tree: BeehaveTree
var unit: Node3D
var _period := 0.0
var _sample := Vector3.INF
var _motion_start := Vector2.ZERO
var _fast_time := 0.0
var _unseen := 0.0
var _scan_time := 0.0
var _locked := Vector3.INF
var _cancel_lock := false

func configure(actor: Node3D) -> void:
	unit = actor
	tree = BEHAVIOR.instantiate() as BeehaveTree
	tree.actor = self
	tree.enable()
	add_child(tree)

func _exit_tree() -> void:
	_release_contact()
	var debug := get_node_or_null("/root/BeehaveGlobalDebugger")
	if debug and is_instance_valid(tree): debug.call(&"unregister_tree",tree)

func _owner_for(target: Node) -> Node:
	if not target.has_meta(CONTACT_OWNER): return null
	var owner_ref := target.get_meta(CONTACT_OWNER) as WeakRef
	return owner_ref.get_ref() as Node if owner_ref else null

func _release_contact() -> void:
	if not is_instance_valid(unit): return
	var target: Node = unit.get("target")
	if is_instance_valid(target) and _owner_for(target) == self:
		target.remove_meta(CONTACT_OWNER)

func set_awake(on: bool) -> void:
	if not tree: return
	if on and not tree.enabled: tree.enable()
	elif not on and tree.enabled: tree.disable()
	_period = 0.0
	_sample = Vector3.INF
	_fast_time = 0.0
	# No stored line of fire survives a modal, a masked body, or a long sleep.
	_cancel_lock = unit.get("state") == "CHARGE"
	_locked = Vector3.INF
	has_sight = false

func _clear_line(a: Vector3, b: Vector3, target: Node3D) -> bool:
	if target is CollisionObject3D and (target as CollisionObject3D).collision_layer == 0: return false
	var q := PhysicsRayQueryParameters3D.create(a,b)
	q.hit_from_inside = true
	var hit := unit.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.get("collider") == target

func step(dt: float) -> void:
	_period += dt
	if _period + 0.00001 < THINK or not tree.enabled: return
	var elapsed := _period
	_period = 0.0
	var target: Node3D = unit.get("target")
	if not is_instance_valid(target): return
	var state: String = unit.get("state")
	var age: float = unit.get("state_time")
	var feet := target.global_position
	var prev := _sample
	_sample = feet
	var delta_pos := feet - prev if prev.is_finite() else Vector3.ZERO
	var teleported := delta_pos.length() > maxf(2.5,elapsed*24.0)
	var aim: Vector3 = unit.call("player_aim_point")
	var muzzle: Vector3 = unit.call("muzzle_position")
	var distance := muzzle.distance_to(aim)
	var active := state in ["INTERCEPT", "SCAN", "CHARGE"]
	# Other patrols do not pile onto the same flank or issue a second warning to this courier.
	var contact_owner := _owner_for(target)
	var available := float(unit.get("scan_cooldown")) <= 0.0 and (contact_owner == null or contact_owner == self)
	has_sight = (active or (state == "PATROL" and available)) and distance <= DETECT + 15.0 and _clear_line(muzzle,aim,target)
	_unseen = _unseen + elapsed if not has_sight and active else 0.0
	var xz := Vector2(feet.x,feet.z)
	var stride := Vector2(delta_pos.x,delta_pos.z)
	if state == "SCAN" and has_sight and not teleported and stride.length() >= EVADE_SPEED * elapsed:
		if _fast_time <= 0.0: _motion_start = xz - stride
		_fast_time += elapsed
	else:
		_fast_time = 0.0
	if state == "SCAN" and has_sight: _scan_time += elapsed
	var bb := tree.blackboard
	bb.set_value(&"visible",has_sight)
	bb.set_value(&"available",available)
	bb.set_value(&"detection_range",distance <= DETECT)
	bb.set_value(&"within_range",distance <= SHOT_RANGE)
	bb.set_value(&"approaching",state == "INTERCEPT")
	bb.set_value(&"at_station",state == "INTERCEPT" and bool(unit.call("at_scan_station")))
	bb.set_value(&"scanning",state == "SCAN")
	bb.set_value(&"check_complete",_scan_time >= SCAN_SECONDS and has_sight)
	bb.set_value(&"evasively_moving",age >= 0.3 and _fast_time >= EVADE_TIME and xz.distance_to(_motion_start) >= EVADE_METRES)
	bb.set_value(&"charging",state == "CHARGE")
	bb.set_value(&"charge_ready",age >= WARN_SECONDS and _locked.is_finite())
	bb.set_value(&"spent",state == "DISCHARGE")
	bb.set_value(&"recovered",age >= 0.38)
	bb.set_value(&"leaving",state == "LEAVE")
	bb.set_value(&"returned",age >= 14.0 or unit.global_position.distance_to(unit.get("patrol_origin")) <= 3.8)
	bb.set_value(&"lost",(active and (teleported or distance > DETECT+15.0 or _unseen > 1.25))
		or (state == "CHARGE" and (_cancel_lock or not has_sight or distance > SHOT_RANGE))
		or (state == "INTERCEPT" and age > 13.0) or (state == "SCAN" and distance > 25.0))
	tree.tick()

## Put the body behind the same stored line as the muzzle instead of visually homing after lock.
func gaze_point() -> Vector3:
	return _locked if _locked.is_finite() else unit.call("player_aim_point") as Vector3


## The reactive selector/conditions decide the order; these leaves perform only that order.
func carry_out(order: int) -> void:
	match order:
		Order.PATROL: unit.call("set_intent","PATROL")
		Order.INTERCEPT:
			var target: Node = unit.get("target")
			target.set_meta(CONTACT_OWNER,weakref(self))
			_scan_time = 0.0
			_unseen = 0.0
			_cancel_lock = false
			unit.call("set_intent","INTERCEPT")
		Order.INSPECT:
			_fast_time = 0.0
			_scan_time = 0.0
			unit.call("set_intent","SCAN")
		Order.CHARGE:
			_locked = unit.call("player_aim_point")
			unit.call("set_intent","CHARGE")
		Order.TRACK:
			if float(unit.get("state_time")) <= LOCK_AFTER: _locked = unit.call("player_aim_point")
		Order.PULSE:
			unit.call("set_intent","DISCHARGE")
			unit.call("fire_locked_shot",_locked)
		Order.CLEARED, Order.LOST, Order.SPENT:
			_release_contact()
			unit.set("scan_cooldown",120.0 if order == Order.CLEARED else (75.0 if order == Order.SPENT else 30.0))
			if order != Order.SPENT: unit.call("scanner_notice","cleared" if order == Order.CLEARED else "lost")
			unit.call("set_intent","LEAVE")
			_locked = Vector3.INF
			_cancel_lock = false
			_fast_time = 0.0
		Order.CONTINUE: pass
