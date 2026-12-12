extends SceneTree
## Где верх тела относительно камеры по клипам (система камеры: -z вперёд). z < 0.05 у плеч/шеи = камера внутри или за грудью.
const CLIPS := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Crouch_Fwd", "Jump", "pov/Slide", "pov/WallRun_L", "Roll"]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var fl := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(40, 1, 40)
	cs.shape = bx
	fl.add_child(cs)
	fl.position.y = -0.5
	world.add_child(fl)
	var c := (load("res://player/PlayerCourier.tscn") as PackedScene).instantiate() as CharacterBody3D
	c.position.y = 0.05
	world.add_child(c)
	for _i in 30: await physics_frame
	var av := c.get_node("Body")
	av.set_process(false)
	var cam := c.get_node("Head/Camera3D") as Camera3D
	var an := av.get("_anim") as AnimationPlayer
	var sk := av.get("_skeleton") as Skeleton3D
	for clip in CLIPS:
		an.play(clip)
		var worst := 9.0
		var worst_bone := ""
		var ln: float = an.get_animation(clip).length
		for k in 8:
			an.seek(ln * k / 8.0, true)
			an.advance(0.0)
			av.call("_pin_body")
			sk.force_update_all_bone_transforms()
			var inv := cam.global_transform.affine_inverse()
			for n in ["neck_01", "spine_03", "clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r"]:
				var q := inv * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin)
				if q.z < worst:
					worst = q.z
					worst_bone = n
		print("BC %-14s самая передняя кость верха: %-10s z=%+.2f %s" % [clip, worst_bone, worst, "ВНУТРИ/ВПЕРЕДИ КАМЕРЫ" if worst < 0.05 else "ok"])
	quit(0)
