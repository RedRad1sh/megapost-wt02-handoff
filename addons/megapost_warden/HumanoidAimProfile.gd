extends Resource

@export var trunk: Array[StringName] = [&"UpperChest", &"Neck", &"Head"]
@export var shares := Vector3(.32, .20, .48)
@export var upper_arm: StringName = &"RightUpperArm"
@export var forearm: StringName = &"RightLowerArm"
@export var hand: StringName = &"RightHand"
@export var emitter: StringName = &"PalmEmitter"
@export var look_axis := Vector3.BACK
@export var emitter_axis := Vector3.RIGHT
@export var arm_side := -1.0
@export var gaze_limits := Vector2(77, 50)
@export var arm_limits := Vector2(52, 53)
@export var gaze_speed := 6.0
