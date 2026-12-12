extends SceneTree
## Проверка RetargetRig: клип подката UAL2 двигает кости персонажа Mixamo.

const CHAR := "res://assets/models/courier/Character_output.glb"
const UAL := "res://assets/models/courier/anim/UAL2_Standard.glb"

const MAP_CHAR := {
	"Hips": "Hips", "Spine": "Spine", "Chest": "Spine01", "UpperChest": "Spine02",
	"Neck": "neck", "Head": "Head",
	"LeftShoulder": "LeftShoulder", "LeftUpperArm": "LeftArm",
	"LeftLowerArm": "LeftForeArm", "LeftHand": "LeftHand",
	"RightShoulder": "RightShoulder", "RightUpperArm": "RightArm",
	"RightLowerArm": "RightForeArm", "RightHand": "RightHand",
	"LeftUpperLeg": "LeftUpLeg", "LeftLowerLeg": "LeftLeg",
	"LeftFoot": "LeftFoot", "LeftToes": "LeftToeBase",
	"RightUpperLeg": "RightUpLeg", "RightLowerLeg": "RightLeg",
	"RightFoot": "RightFoot", "RightToes": "RightToeBase",
}

const MAP_UAL := {
	"Hips": "pelvis", "Spine": "spine_01", "Chest": "spine_02", "UpperChest": "spine_03",
	"Neck": "neck_01", "Head": "Head",
	"LeftShoulder": "clavicle_l", "LeftUpperArm": "upperarm_l",
	"LeftLowerArm": "lowerarm_l", "LeftHand": "hand_l",
	"RightShoulder": "clavicle_r", "RightUpperArm": "upperarm_r",
	"RightLowerArm": "lowerarm_r", "RightHand": "hand_r",
	"LeftUpperLeg": "thigh_l", "LeftLowerLeg": "calf_l",
	"LeftFoot": "foot_l", "LeftToes": "ball_l",
	"RightUpperLeg": "thigh_r", "RightLowerLeg": "calf_r",
	"RightFoot": "foot_r", "RightToes": "ball_r",
}

var _fails: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _find(node: Node, cls: String) -> Node:
	if node.is_class(cls):
		return node
	for c in node.get_children():
		var f: Node = _find(c, cls)
		if f != null:
			return f
	return null


func _run() -> void:
	var char_scene: Node = (load(CHAR) as PackedScene).instantiate()
	root.add_child(char_scene)
	var ual_scene: Node = (load(UAL) as PackedScene).instantiate()
	root.add_child(ual_scene)
	await process_frame
	var char_skel: Skeleton3D = _find(char_scene, "Skeleton3D") as Skeleton3D
	var ual_skel: Skeleton3D = _find(ual_scene, "Skeleton3D") as Skeleton3D
	var ual_anim: AnimationPlayer = _find(ual_scene, "AnimationPlayer") as AnimationPlayer
	if char_skel == null or ual_skel == null or ual_anim == null:
		print("RETARGET MIN FAIL: скелеты не найдены")
		quit(1)
		return

	var rig = load("res://player/parkour/RetargetRig.gd")
	var r = rig.bind(ual_skel, char_skel, MAP_UAL, MAP_CHAR)
	print("связано костей: %d (valid=%s)" % [r.bone_count(), r.is_valid()])
	if not r.is_valid():
		print("RETARGET MIN FAIL: мало костей в связке")
		quit(1)
		return

	var head_i: int = char_skel.find_bone("Head")
	var larm_i: int = char_skel.find_bone("LeftArm")
	var lleg_i: int = char_skel.find_bone("LeftUpLeg")
	# Позы ДО анимации (rest)
	r.reset()
	await process_frame
	var h0: Vector3 = char_skel.get_bone_global_pose(head_i).origin
	var a0: Vector3 = char_skel.get_bone_global_pose(larm_i).origin
	var l0: Vector3 = char_skel.get_bone_global_pose(lleg_i).origin

	# Клип подката: Godot обрезает «_Loop», берём по префиксу.
	# Прогоняем все анимации паркура: каждая должна ощутимо двигать персонажа.
	var wanted := ["Slide_Start", "Slide", "Slide_Exit", "NinjaJump_Start",
		"NinjaJump_Land", "NinjaJump_Idle", "ClimbUp_1m", "Hit_Knockback"]
	var results: Array[String] = []
	var all_ok := true
	for clip in wanted:
		var real := ""
		for a in ual_anim.get_animation_list():
			if String(a) == clip:
				real = a
				break
		if real.is_empty():
			results.append("%s: нет клипа" % clip)
			all_ok = false
			continue
		r.reset()
		await physics_frame
		var base_h: Vector3 = char_skel.get_bone_global_pose(head_i).origin
		var base_a: Vector3 = char_skel.get_bone_global_pose(larm_i).origin
		var base_l: Vector3 = char_skel.get_bone_global_pose(lleg_i).origin
		ual_anim.play(real)
		var peak := 0.0
		var anim_len: float = ual_anim.get_animation(real).length
		var frames: int = maxi(12, int(anim_len * 40.0))
		for step in frames:
			await physics_frame
			r.apply()
			var hn: Vector3 = char_skel.get_bone_global_pose(head_i).origin
			var an: Vector3 = char_skel.get_bone_global_pose(larm_i).origin
			var ln: Vector3 = char_skel.get_bone_global_pose(lleg_i).origin
			peak = maxf(peak, maxf(base_h.distance_to(hn), maxf(base_a.distance_to(an), base_l.distance_to(ln))))
		var ok: bool = peak > 0.02
		all_ok = all_ok and ok
		results.append("%-18s %5.2fs  сдвиг=%.2f м %s" % [real, anim_len, peak, "ok" if ok else "ПУСТО"])
	print("\n".join(results))
	print("RETARGET MIN %s" % ("PASS" if all_ok else "FAIL"))
	quit(0 if all_ok else 1)
