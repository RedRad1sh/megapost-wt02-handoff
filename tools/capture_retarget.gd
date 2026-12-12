extends SceneTree
## Визуальная проверка: персонаж с ретаргетом, кадры из клипов подката и прыжка.
## Godot --path . --resolution 960x540 --script res://tools/capture_retarget.gd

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

var _r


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
	var stage := Node3D.new()
	root.add_child(stage)

	# Свет и фон, чтобы силуэт читался.
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.12, 0.16)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.60, 0.70)
	env.ambient_light_energy = 1.4
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42.0, 38.0, 0.0)
	key.light_energy = 1.5
	stage.add_child(key)

	var floor_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(8, 8)
	floor_mesh.mesh = pm
	floor_mesh.position = Vector3(0, -0.01, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.20, 0.24)
	mat.roughness = 0.9
	floor_mesh.material_override = mat
	stage.add_child(floor_mesh)

	# Персонаж + скелет UAL2 (он невидим: меша не добавляем, нужны только кости).
	var char_scene: Node = (load(CHAR) as PackedScene).instantiate()
	stage.add_child(char_scene)
	var ual_scene: Node = (load(UAL) as PackedScene).instantiate()
	stage.add_child(ual_scene)
	# Меш UAL2 убираем из кадра: нам нужен только его скелет.
	var ual_mesh: Node = _find(ual_scene, "MeshInstance3D")
	if ual_mesh != null:
		(ual_mesh as Node3D).visible = false
	await process_frame

	var char_skel: Skeleton3D = _find(char_scene, "Skeleton3D") as Skeleton3D
	var ual_skel: Skeleton3D = _find(ual_scene, "Skeleton3D") as Skeleton3D
	var ual_anim: AnimationPlayer = _find(ual_scene, "AnimationPlayer") as AnimationPlayer
	_r = load("res://player/parkour/RetargetRig.gd").bind(ual_skel, char_skel, MAP_UAL, MAP_CHAR)
	print("связано: ", _r.bone_count())

	var cam := Camera3D.new()
	cam.fov = 42.0
	cam.position = Vector3(2.9, 1.35, 3.4)
	stage.add_child(cam)
	cam.look_at(Vector3(0.0, 1.0, 0.0))
	cam.current = true

	# Кадры из ключевых клипов паркура.
	var shots := [
		["", 0.0, "retarget_00_rest.png"],
		["Slide_Start", 0.25, "retarget_01_slide_start.png"],
		["Slide", 0.5, "retarget_02_slide_loop.png"],
		["NinjaJump_Start", 0.3, "retarget_03_jump.png"],
		["ClimbUp_1m", 0.35, "retarget_04_climb.png"],
		["NinjaJump_Land", 0.4, "retarget_05_land.png"],
	]
	for s in shots:
		var clip: String = s[0]
		if clip.is_empty():
			_r.reset()
		else:
			ual_anim.play(clip)
			ual_anim.seek(float(s[1]), true)
		for _i in 4:
			await process_frame
			_r.apply()
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("res://captures/" + String(s[2]))
		print("saved ", s[2])
	quit(0)
