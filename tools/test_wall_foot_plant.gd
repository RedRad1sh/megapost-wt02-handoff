extends SceneTree
## Focused, headless PlayerCourier + motor + real skinned FPS mesh. No main game, editor or renderer.
## With the guard: copy this source to scratch/gpf_wall_feet.gd, then
## python cargo_guard_cpu.py gpf_wall_feet gpf_wall_feet.gd
## Repeat with `lookdown` after the script name to sample a downward look instead of startup pitch.
## `wired` requires a production node; without it the fixture attaches one ONLY if missing.
const Plant := preload("res://player/parkour/WallFootPlant.gd")
const Grip := preload("res://world/parkour/DownpipeGrip.gd")

const RADIUS := 0.135
const KEYS := [&"move_forward", &"move_left", &"move_right", &"move_back", &"jump", &"sprint", &"interact", &"crouch"]

class Gauge extends SkeletonModifier3D:
	var read: Callable
	func _process_modification_with_delta(_dt: float) -> void:
		if read.is_valid(): read.call()

var stage := Node3D.new()
var actor: CharacterBody3D
var avatar
var motor
var rig: Skeleton3D
var skin: Skin
var fx: Plant
var errors := PackedStringArray()
var soles := [[], []]
var bones := PackedInt32Array()
var bind_rest: Array[Transform3D] = []

var pre: Array[Quaternion] = []
var route := ""
var face := Vector3.BACK
var plane_at := Vector3.ZERO
var pipe_axis := Vector3.ZERO
var lower_wall: StaticBody3D
var measures: Dictionary = {}
var previous := [{}, {}]
var camera: Camera3D
var last_meter_frame := -1
var foot_samples := [0, 0]
var look_degrees := -20.0

func _initialize() -> void: _run.call_deferred()
func check(ok: bool, why: String) -> void:
	if not ok and not errors.has(why):
		errors.append(why); printerr("FAIL_FOOT ", why)
func ticks(count: int) -> void:
	for j in count: await physics_frame
func release_keys() -> void:
	for key in KEYS: Input.action_release(key)
func place(at: Vector3, yaw := 0.0, settle := 12) -> void:
	route = ""; release_keys()
	if actor._downpipe.engaged: actor._downpipe.cancel(actor, false)
	actor.position = at; actor.velocity = Vector3.ZERO
	actor.rotation.y = yaw; motor.set_yaw(yaw)
	camera.rotation.x = deg_to_rad(look_degrees); motor.pitch_rad = camera.rotation.x
	motor.setState(motor.S.AIR); motor.walls.last_wall_normal = Vector3.ZERO
	await ticks(settle)
func begin(label: String, n := Vector3.BACK, pt := Vector3.ZERO) -> void:
	route = label; face = n; plane_at = pt; previous = [{}, {}]
	measures[label] = {"ticks":0,"stance":[0,0],"wanted":0,"healthy":0,"both":0,"swing":[0.,0.],"same":0,"drift":0.,"sole_gap":0.,"nearest_gap":0.,"deep":0.,"heel_deep":0.,"slope":0.,"reach":0.,"released":0,"residue":0.,"view":0,"phase_bad":0,"sliding":0,"max_step":0.,"mode":{}}
func box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new(); var hit := CollisionShape3D.new(); var sh := BoxShape3D.new()
	sh.size = size; hit.shape = sh; body.add_child(hit); body.position = at; stage.add_child(body); return body
func cylinder(at: Vector3, height: float) -> StaticBody3D:
	var solid := StaticBody3D.new(); var hit := CollisionShape3D.new(); var sh := CylinderShape3D.new()
	sh.radius = RADIUS; sh.height = height; hit.shape = sh; hit.position.y = height * 0.5
	solid.position = at; solid.add_child(hit); stage.add_child(solid); return solid

func build_sole_samples() -> void:
	var mesh: Mesh = avatar._body.mesh; skin = avatar._body.skin
	for b in skin.get_bind_count():
		var bone := rig.find_bone(skin.get_bind_name(b)) if not skin.get_bind_name(b).is_empty() else skin.get_bind_bone(b)
		bones.append(bone); bind_rest.append(rig.get_bone_global_rest(bone) * skin.get_bind_pose(b))
	var seen := {}
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var jj: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var ww: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]; var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var per := jj.size() / vv.size(); var used := PackedByteArray(); used.resize(vv.size())
		for k in idx: used[k] = 1
		for v in vv.size():
			if not used[v]: continue # only vertices in the mesh drawn by the normal camera
			var first := v * per; var rest := bind_rest[jj[first]] * vv[v]
			if rest.y > 0.0104: continue
			var i := 0 if rest.x > 0.0 else 1
			if seen.has(rest.snappedf(0.0001)): continue
			var boot_weight := 0.0; var bind := PackedInt32Array(); var weight := PackedFloat32Array()
			for j in per:
				var w := ww[first+j]; var index := jj[first+j]
				if w < 0.00001: continue
				bind.append(index); weight.append(w)
				if bones[index] == fx._feet[i].bones[2] or bones[index] == fx._feet[i].bones[3]: boot_weight += w
			if boot_weight < 0.5: continue
			seen[rest.snappedf(0.0001)] = true
			soles[i].append([vv[v], bind, weight, rest.z, rest.x])
			if rest.z > 0.020 and rest.z < 0.135: foot_samples[i] += 1
	for i in 2: check(foot_samples[i] >= 8 and soles[i].size() >= 35, "too few weighted sole vertices: %s" % str(foot_samples))

func read_base() -> void:
	pre.clear()
	for f in fx._feet:
		for bone in f.bones: pre.append(rig.get_bone_pose_rotation(bone))
func dist(w: Vector3) -> float:
	return (w-pipe_axis).slide(Vector3.UP).length() - RADIUS if route.begins_with("pipe") else (w-plane_at).dot(face)
func read_result() -> void:
	# SkeletonModifier3D results are transient; an arbitrary process_frame sees the restored clip.
	if route.is_empty() or last_meter_frame == Engine.get_process_frames() or pre.size() != 8: return
	last_meter_frame = Engine.get_process_frames()
	var s: Dictionary = measures[route]; s.ticks += 1
	s.mode[fx._mode] = s.mode.get(fx._mode, 0) + 1
	var palette := {}; var n_pins := 0
	for i in 2:
		var f = fx._feet[i]
		var actual_delta := 0.0
		for j in 4:
			var q := rig.get_bone_pose_rotation(f.bones[j]); var q0 := pre[i*4+j]
			actual_delta = maxf(actual_delta, minf((Vector4(q.x,q.y,q.z,q.w)-Vector4(q0.x,q0.y,q0.z,q0.w)).length(),(Vector4(q.x,q.y,q.z,q.w)+Vector4(q0.x,q0.y,q0.z,q0.w)).length()))
		if not f.wants_ik and f.weight == 0.0:
			s.released += 1; s.residue = maxf(s.residue,actual_delta)
		if f.wants_ik: s.wanted += 1
		if f.pinned and route.begins_with("pipe") and actor._downpipe.ascending:
			var expected := 1 if fposmod(actor._downpipe.climb_distance/0.84,1.0)<0.5 else 0
			if i != expected: s.phase_bad += 1
		if f.pinned: n_pins += 1
		if fx._mode == Plant.Mode.OFF or (not f.wants_ik and not f.pinned): previous[i] = {}; continue
		var center := Vector3.ZERO; var count := 0; var heel_min := INF; var sole_min := INF; var pressure_gap := 0.0
		var back := Vector3.ZERO; var front := Vector3.ZERO; var nb := 0; var nf := 0
		for v in soles[i]:
			var w := Vector3.ZERO; var bind: PackedInt32Array = v[1]; var weights: PackedFloat32Array = v[2]
			for j in bind.size():
				var b := bind[j]
				if not palette.has(b): palette[b] = rig.global_transform * rig.get_bone_global_pose(bones[b]) * skin.get_bind_pose(b)
				w += ((palette[b] as Transform3D) * (v[0] as Vector3)) * weights[j]
			var gap := dist(w); heel_min = minf(gap,heel_min)
			if v[3] > 0.020 and v[3] < 0.135:
				center += w; count += 1; pressure_gap = maxf(absf(gap),pressure_gap); sole_min = minf(sole_min,gap)
				if v[3] < 0.058: back += w; nb += 1
				if v[3] > 0.094: front += w; nf += 1
		if count == 0: continue
		center /= float(count)
		if not f.pinned and fx._mode != Plant.Mode.PIPE_SLIDE:
			if f.weight >= .999: s.swing[i] = maxf(s.swing[i],dist(center))
			previous[i] = {}; continue
		if f.weight < .999: previous[i] = {}; continue # measure only loaded stance, count coverage separately
		if f.pinned: s.stance[i] += 1
		else: s.sliding += 1
		if not camera.is_position_behind(center) and Rect2(Vector2.ZERO,root.get_visible_rect().size).has_point(camera.unproject_position(center)): s.view += 1
		s.sole_gap = maxf(s.sole_gap,pressure_gap); s.nearest_gap = maxf(s.nearest_gap,sole_min); s.deep = minf(s.deep,sole_min); s.heel_deep = minf(s.heel_deep,heel_min)
		var normal: Vector3 = (center-pipe_axis).slide(Vector3.UP).normalized() if route.begins_with("pipe") else face
		if nb > 0 and nf > 0: s.slope = maxf(s.slope,absf((front/float(nf) - back/float(nb)).normalized().dot(normal)))
		var hip := rig.to_global(rig.get_bone_global_pose(f.bones[0]).origin)
		var knee := rig.to_global(rig.get_bone_global_pose(f.bones[1]).origin)
		var ankle := rig.to_global(rig.get_bone_global_pose(f.bones[2]).origin)
		s.reach = maxf(s.reach,hip.distance_to(ankle)/(knee.distance_to(hip)+ankle.distance_to(knee)))
		if not f.pinned: previous[i] = {}; continue
		if previous[i].has("anchor") and (previous[i].anchor as Vector3).distance_to(f.anchor)<.0001:
			s.same += 1; s.drift = maxf(s.drift, center.distance_to(previous[i].first)); s.max_step = maxf(s.max_step,center.distance_to(previous[i].last)); previous[i].last = center
		else: previous[i] = {"anchor":f.anchor,"first":center,"last":center}
	if n_pins > 0: s.healthy += 1
	if n_pins == 2: s.both += 1

func _run() -> void:
	look_degrees = -62.0 if OS.get_cmdline_user_args().has("lookdown") else -20.0
	stage.name = "FootFixture"; root.add_child(stage); current_scene = stage
	box(Vector3(0,-.5,0),Vector3(90,1,65))
	for x: float in [-7.0,7.0]: box(Vector3(x,4,0),Vector3(0.4,8,28))
	box(Vector3(17,4,-.5),Vector3(7,8,1))
	# Hand lip exists in both trials. Remove only the geometry beneath it.
	box(Vector3(25,3.04,-.5),Vector3(7,.32,1)); lower_wall = box(Vector3(25,1.44,-.5),Vector3(7,2.88,1))
	pipe_axis = Vector3(35,0,0); var pipe_solid := cylinder(pipe_axis,6.0)
	box(pipe_axis+Vector3(0,2.4,-0.66), Vector3(3,4.8,.12)) # facade behind the pole is NOT pipe contact
	var grip := Grip.new(); grip.position = pipe_axis; grip.configure(Vector3.ZERO,Vector3.UP*6.0,Vector3.BACK,Vector3(1.45,4.7,0.4)); stage.add_child(grip)
	box(pipe_axis+Vector3(2.25,4.50,0.4),Vector3(2.15,.4,2.1))
	actor = load("res://player/PlayerCourier.tscn").instantiate(); actor.position = Vector3(0,.05,8); stage.add_child(actor)
	avatar = actor.get_node("Body"); rig = avatar._skeleton; motor = actor.parkour; camera = actor.get_node("Head/Camera3D")
	check(rig != null and rig.get_bone_count() == 65 and avatar.show_in_first_person and camera.current,"wrong rig / not the game camera")
	for c in rig.get_children():
		if c.get_script() == Plant:
			check(fx == null,"duplicate production modifier"); fx = c
	var wired := fx != null
	if not wired and OS.get_cmdline_user_args().has("wired"):
		check(false,"no production WallFootPlant under Body._skeleton"); quit(1); return
	if fx == null: # parent may not have wired the production node yet
		fx = Plant.new(); fx.courier = actor; fx.enabled = true; rig.add_child(fx)
	check(fx.courier == actor and fx.enabled,"parent didn't enable the modifier on this courier")
	var before := Gauge.new(); before.read = read_base; rig.add_child(before); rig.move_child(before,fx.get_index())
	var after := Gauge.new(); after.read = read_result; rig.add_child(after); rig.move_child(after,fx.get_index()+1)
	build_sole_samples(); await ticks(12); root.get_node("GameManager").close_dialogue(); await ticks(8)
	check(not root.get_node("GameManager").is_modal_open(),"modal blocks movement")
	begin("gait"); Input.action_press("move_forward"); await ticks(36); var gait_clip: String = avatar._clip
	check(gait_clip != "" and not "Idle" in gait_clip,"outside-state gait not playing")
	var gait_clock: float = avatar._anim.current_animation_position; await ticks(4)
	check(not is_equal_approx(gait_clock,avatar._anim.current_animation_position),"gait playhead paused")
	for side: int in [-1, 1]:
		await place(Vector3(side*6.28,.04,9)); Input.action_press("move_forward"); Input.action_press("sprint"); await ticks(36)
		begin("run_L" if side < 0 else "run_R",Vector3.LEFT*side,Vector3(side*6.8,0,0)); Input.action_press("jump")
		await ticks(50); release_keys(); await ticks(12)
	await place(Vector3(17,.04,2.75)); Input.action_press("move_forward"); Input.action_press("sprint"); await ticks(37)
	begin("climb"); Input.action_press("jump"); await ticks(40); release_keys(); await ticks(12)
	# Start a fall into the hand catch window. Entry is detected by the real motor.
	await place(Vector3(25,1.72,.68),0.0,1); begin("hang"); Input.action_press("jump")
	for k in 22:
		await ticks(1)
		if motor.state == motor.S.LEDGE_HANG: break
	check(motor.state == motor.S.LEDGE_HANG,"ledge catch failed"); release_keys(); await ticks(55)
	begin("disabled"); fx.enabled = false; await ticks(14)
	route = ""; fx.enabled = true; await ticks(12)
	for key: String in ["move_right","move_left"]:
		begin("shimmy_" + key); Input.action_press(key)
		await ticks(59); Input.action_release(key); await ticks(12)
	begin("lip"); lower_wall.collision_layer = 0
	var release_ticks := 0
	for k in 12:
		await ticks(1)
		if release_ticks == 0 and fx._feet[0].weight == 0.0 and fx._feet[1].weight == 0.0: release_ticks = k+1
	check(release_ticks > 0 and release_ticks <= 7,"slow contact release")
	check(motor.state == motor.S.LEDGE_HANG and not fx._feet[0].wants_ik and not fx._feet[1].wants_ik and fx._feet[0].weight == 0.0 and fx._feet[1].weight == 0.0,"held hands but ghost boots below lip")
	begin("miss"); await ticks(20); route = ""; lower_wall.collision_layer = 1; await ticks(1)
	await place(pipe_axis+Vector3(0,.05,.73)); begin("pipe_up"); Input.action_press("interact"); Input.action_press("move_forward"); await ticks(102)
	check(actor._downpipe.engaged and actor._downpipe.ascending,"could not ascend real grip")
	begin("pipe_hold"); Input.action_release("move_forward"); var hold: float = actor._downpipe.climb_distance; await ticks(38)
	check(absf(actor._downpipe.climb_distance-hold)<.0001,"climb phase changed on hold")
	begin("pipe_missing"); pipe_solid.collision_layer = 0; await ticks(18)
	check(actor._downpipe.engaged and actor._downpipe.ascending,"pipe miss did not exercise a live grip")
	route = ""; pipe_solid.collision_layer = 1; await ticks(10)
	check(fx._feet[0].pinned != fx._feet[1].pinned,"could not reacquire real pipe while held stationary")
	begin("pipe_down"); Input.action_press("move_back"); await ticks(13); release_keys(); await ticks(14)
	begin("off"); await ticks(30)
	# Reboard from the bottom; use the real exit flag, never set it from the fixture.
	await place(pipe_axis+Vector3(0,.05,.73)); Input.action_press("interact"); Input.action_press("move_forward")
	for j in 270:
		await ticks(1)
		if actor._downpipe.exiting_top: break
	check(actor._downpipe.exiting_top,"upper exit did not engage on the real grip")
	begin("top_exit"); await ticks(11)
	check(not fx._feet[0].pinned and not fx._feet[1].pinned and fx._feet[0].weight == 0.0 and fx._feet[1].weight == 0.0,"feet stayed planted on top exit")
	print("MEGAPOST_PROBE skin=",[soles[0].size(),soles[1].size()]," patch=",foot_samples," gait=",gait_clip," parent_wired=",wired," pitch=",look_degrees," release_ticks=",release_ticks)
	for label in measures: print("MEGAPOST_PROBE ",label," ",JSON.stringify(measures[label]))
	for label in ["gait","off","miss","disabled","pipe_missing"]:
		var s: Dictionary = measures[label]; check(s.wanted == 0 and s.released > 20 and s.residue < 0.00001,label+" did not leave clip untouched")
	for label in ["run_L","run_R","climb","hang","shimmy_move_left","shimmy_move_right","pipe_up","pipe_hold"]:
		var s: Dictionary = measures[label]
		check(s.same >= 3 and s.stance[0]+s.stance[1] >= 6,label+" too few fully loaded frames")
		check(s.drift < .003 and s.nearest_gap < .007 and s.sole_gap < .025 and s.heel_deep > -.015 and s.slope < .17 and s.reach < .995,label+" skin gap / drift / reach")
		check(s.phase_bad == 0,label+" wrong supporting leg")
		if OS.get_cmdline_user_args().has("lookdown"):
			check(s.view >= 2,label+" loaded sole never projected into the gameplay camera")
	for i in 2:
		check(measures["run_L" if i==0 else "run_R"].stance[i] > 5 and measures["run_L" if i==0 else "run_R"].stance[1-i] == 0,"wrong wallrun boot")
		check(measures.pipe_up.stance[i] >= 6 and measures.pipe_up.swing[i] > .060,"no pipe load/swing alternation")
		for label in ["shimmy_move_left","shimmy_move_right"]:
			check(measures[label].swing[i] > .060 and measures[label].stance[i] >= 8,label+" no load/swing")
	check(measures.hang.both >= 15,"two-foot wall brace missing")
	check(measures.climb.healthy >= 0.8*int(measures.climb.mode.get(Plant.Mode.CLIMB,0)),"boost without loaded leg")
	check(measures.pipe_hold.healthy == measures.pipe_hold.ticks and measures.pipe_hold.both == 0,"unloaded stationary pipe hold")
	check(measures.pipe_down.sliding >= 10 and measures.pipe_down.healthy == 0 and measures.pipe_down.nearest_gap < .007 and measures.pipe_down.sole_gap < .025,"slide not a sliding brace")
	check(measures.top_exit.wanted == 0 and measures.top_exit.released >= 10,"top exit still using feet")
	route = ""; release_keys(); stage.queue_free(); await ticks(3)
	print("MEGAPOST_PROBE FOOT ","PASS" if errors.is_empty() else errors); quit(0 if errors.is_empty() else 1)
