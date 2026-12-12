extends CharacterBody3D
signal action_cue(clip: StringName)
signal palm_fired(origin: Vector3, endpoint: Vector3, collider: Object)
signal motion_changed(clip: StringName)
signal defeated_finished
@export var walk_speed := 0.542
@export var run_speed := 2.60
@export var side_speed := 0.333
@export var reverse_speed := 0.50
@export var patrol_turn_speed := 64.0
@export var walk_acceleration := 2.1
@export var run_acceleration := 4.1
@export var stop_deceleration := 5.0
@export var foley_enabled := true
@export var live_coat_enabled := true
@export var pulse_range := 12.0
@export var target_turn_speed := 122.0
@export_range(0.5, 2.5) var sprint_clip_rate := 1.0
@export_range(0.5, 2.5) var melee_clip_rate := 1.0
@export_range(0.5, 2.5) var palm_clip_rate := 1.0
@export_range(1.0, 2.5) var hit_clip_rate := 1.0
@export var palm_lock_on_release := false
@export var mobile_palm := false
var movement_bounds := Rect2() # optional world XZ arena; no limit in the donor demo
var constrain_step: Callable
const AimProfile = preload("res://addons/megapost_warden/HumanoidAimProfile.gd")
@export var aim_profile: AimProfile
@export_flags_3d_physics var pulse_mask := 1
const STRIKES := {&"Sword_Regular_C":1.00,&"Sword_Attack":0.74,&"Sword_Dash":0.78}
const DASH_START := 0.69
const DASH_END := 1.34
const DASH_DISTANCE := 1.04
const HITS := [&"Hit_Chest",&"Hit_Head",&"Hit_Knockback"]
const GAITS := [&"Idle",&"Walk",&"Sprint",&"WalkBack",&"StepLeft",&"StepRight",
	&"StepFrontLeft",&"StepFrontRight",&"StepBackLeft",&"StepBackRight"]
const MOVE_AXES := {
	&"Walk": Vector2(0,1), &"Sprint": Vector2(0,1), &"WalkBack": Vector2(0,-1),
	&"StepLeft": Vector2(1,0), &"StepRight": Vector2(-1,0),
	&"StepFrontLeft": Vector2(1,1), &"StepFrontRight": Vector2(-1,1),
	&"StepBackLeft": Vector2(1,-1), &"StepBackRight": Vector2(-1,-1)
}
const OCTANTS := [&"Walk",&"StepFrontLeft",&"StepLeft",&"StepBackLeft",
	&"WalkBack",&"StepBackRight",&"StepRight",&"StepFrontRight"]
const SPELL := [&"Spell_Simple_Enter",&"Spell_Simple_Idle",&"Spell_Simple_Shoot",&"Spell_Simple_Exit"]
const OLD := {&"Hook":&"Sword_Regular_C",&"Rake":&"Sword_Attack",&"Ram":&"Sword_Dash"}
var motion: StringName = &"Idle"
var gait: StringName = &"Idle"
var elapsed := 0.0
var _speed := 0.0
var _drive_local := Vector2.ZERO
var _jump_axis := Vector2(0,1)
var _air_speed := 0.0
var _jumping := false
var _last_step := -1
var _recoil := 0.0
var _back_motion := 0.0
var _torso: int
var _neck: int
var is_defeated := false
var _defeat_started := false
var _optics: Array[StandardMaterial3D] = []
var _lumens := PackedFloat32Array()
var _brightness := 0.55
var meet_eyes := false
var _eye_lock := 0.0
var _lens := -1
const WATCH := [&"Watch_Listen", &"Watch_Inspect", &"Watch_Release"]
const WATCH_SOUND := {
 &"Watch_Listen": preload("res://addons/megapost_warden/Latch.wav"),
 &"Watch_Inspect": preload("res://addons/megapost_warden/Focus.wav"),
 &"Watch_Release": preload("res://addons/megapost_warden/Index.wav")
}
var _strike_coat := preload("res://addons/megapost_warden/AttackCoat.gd").new()
var _coat := preload("res://addons/megapost_warden/CoatMotion.gd").new()
var _spell_phase := -1
var _spell_time := 0.0
var _spell_overlay := false
var _tracks := {}
var _saved := {}
var _cue_name: StringName
var _player: AnimationPlayer
var _rig: Skeleton3D
var _aim := preload("res://addons/megapost_warden/HumanoidAim.gd").new()
var _look_target: Variant = null
var _shot_target: Variant = null
var _shot_node: WeakRef
var _shot_offset := Vector3.ZERO
var _current_target: Variant
var _turn_to_look := false
var _world_move: Variant = null
var _world_sprint := false
var _world_octant := -1
var _want_shot := false
var _hand_weight := 0.0
var _aligned := INF
var _palm: int
var _wrist: int
var _upper_arm: int
var _elbow: int
var _arm_pairs: Array[Vector3i] = []
var _shoulders: Array[PackedInt32Array] = []
var _coat_legs: Array[Vector3i] = []
var _fx_material := StandardMaterial3D.new()
const STEP := preload("res://addons/megapost_warden/ServoStep.wav")
const LAND := preload("res://addons/megapost_warden/Landing.wav")
const PULSE := preload("res://addons/megapost_warden/Pulse.wav")
const BACK_TIME := [0.0,.08,.24,.43,.65,.89,1.10,1.58]
const BACK_DISTANCE := [0.0,.01,.24,.425,.60,.69,.71,.71]

func notify_attacked(courier: CharacterBody3D) -> void:
	var encounter := get_node_or_null("Encounter")
	if encounter and encounter.has_method(&"receive_courier_strike"):
		encounter.call(&"receive_courier_strike", courier)

func is_watching() -> bool:
	return motion in WATCH

func interrupt_watch() -> void:
	if not is_watching() or is_defeated: return
	halt_drive()
	_switch(&"Idle")
	clear_look_target()

func _set_optics(level: float) -> void:
	for i in _optics.size():
		_optics[i].emission_energy_multiplier = _lumens[i] * level

func _tick_optics(dt: float) -> void:
	var goal := 0.55
	if motion == &"Watch_Listen": goal = 0.82
	elif motion == &"Watch_Inspect": goal = 0.9 + 0.33 * sin(PI * elapsed / anim_length(motion))
	elif motion == &"Watch_Release": goal = 0.32
	elif is_casting_palm() or STRIKES.has(motion): goal = 1.55
	elif motion in HITS: goal = 0.09 if elapsed < 0.16 else 1.3
	_brightness = lerpf(_brightness,goal,1.0 - exp(-dt * 9.0))
	_set_optics(_brightness)

func _ready() -> void:
	# Instance-local materials. A second unit must not inherit focus or brownout.
	for mesh in $Rig.find_children("*","MeshInstance3D",true,false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as StandardMaterial3D
			if material == null or not material.emission_enabled: continue
			var local := material.duplicate() as StandardMaterial3D
			_optics.append(local)
			_lumens.append(local.emission_energy_multiplier)
			mesh.set_surface_override_material(surface, local)
	_set_optics(_brightness)
	_player = $Rig.find_children("*","AnimationPlayer",true,false)[0]
	_rig = $Rig.find_children("*","Skeleton3D",true,false)[0]
	_lens = _rig.find_bone("WitnessLens")
	_palm = _rig.find_bone("PalmEmitter")
	_wrist = _rig.find_bone("hand_r")
	_upper_arm = _rig.find_bone("upperarm_r")
	_elbow = _rig.find_bone("lowerarm_r")
	_arm_pairs.append(Vector3i(_rig.find_bone("upperarm_l"),_rig.find_bone("lowerarm_l"),_rig.find_bone("hand_l")))
	_arm_pairs.append(Vector3i(_upper_arm,_elbow,_wrist))
	_torso = _rig.find_bone("spine_03")
	for side in ["l","r"]:
		var plates := PackedInt32Array()
		for limb in ["Mantle","Lame1","Lame2","Lame3"]:
			plates.append(_rig.find_bone(limb+"_"+side))
		_shoulders.append(plates)
		_coat_legs.append(Vector3i(_rig.find_bone("thigh_"+side),_rig.find_bone("calf_"+side),_rig.find_bone("foot_"+side)))
	_neck = _rig.find_bone("neck_01")
	_coat.setup(_rig)
	_strike_coat.setup(_rig)
	if aim_profile != null: _aim.setup(_rig, aim_profile)
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for name_ in GAITS + [&"Spell_Simple_Idle"]:
		_player.get_animation(name_).loop_mode = Animation.LOOP_LINEAR
	var clavicle := _rig.find_bone("clavicle_r")
	for name_ in SPELL:
		var tracks := {}
		var anim := _player.get_animation(name_)
		for t in anim.get_track_count():
			var kind := anim.track_get_type(t)
			if kind != Animation.TYPE_ROTATION_3D and kind != Animation.TYPE_POSITION_3D: continue
			var path := anim.track_get_path(t)
			if path.get_subname_count() == 0: continue
			var bone := _rig.find_bone(path.get_subname(0))
			var parent := bone
			while parent >= 0 and parent != clavicle: parent = _rig.get_bone_parent(parent)
			if parent == clavicle: tracks[t] = bone
		_tracks[name_] = tracks
	_fx_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fx_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fx_material.albedo_color = Color(0.70,0.82,0.86,0.84)
	_fx_material.emission_enabled = true
	_fx_material.emission = Color(0.42,0.64,0.70)
	_switch(&"Idle")

func set_gait(value: StringName) -> void:
	if value in [&"Run", &"Sprint_Loop"]: value = &"Sprint"
	if value in GAITS:
		_world_move = null
		_world_octant = -1
		gait = value

## X is local left, Y is local forward. Movement does not turn the character.
func set_move_input(direction: Vector2, sprint := false) -> void:
	_world_move = null
	_world_octant = -1
	_select_gait(direction, sprint)

## Direction in world coordinates. The physics body follows slopes under its usual gravity.
func set_move_world(direction: Vector3, sprint := false) -> void:
	_world_move = Vector3(direction.x, 0.0, direction.z).limit_length()
	_world_sprint = sprint
	_select_world_gait()

func _select_world_gait() -> void:
	var local: Vector3 = global_basis.orthonormalized().inverse() * _world_move
	_select_gait(Vector2(local.x,local.z),_world_sprint)

func set_look_target(point: Vector3, turn_body := true) -> void:
	_look_target = point
	_turn_to_look = turn_body

func clear_look_target() -> void:
	_look_target = null
	_turn_to_look = false

## Targets a point for one pulse. The pulse can abort if the pose cannot align.
func fire_at(point: Vector3) -> bool:
	if not _aim.ready_for_aim or not perform(&"PalmFire"): return false
	_shot_target = point
	return true

## Follows a moving target throughout the windup. Offset is local to that node.
func fire_at_node(target: Node3D, offset := Vector3.ZERO) -> bool:
	if not is_instance_valid(target) or not target.is_inside_tree() or not fire_at(target.to_global(offset)): return false
	_shot_node = weakref(target)
	_shot_offset = offset
	return true

func update_palm_target_offset(offset: Vector3) -> void:
	if _shot_node != null:
		_shot_offset = offset

func is_casting_palm() -> bool:
	return _spell_phase >= 0

func cancel_palm() -> void:
	if _spell_phase < 0 or _spell_phase == 3:
		return
	_shot_target = null
	_shot_node = null
	_start_phase(3)

func is_action_busy() -> bool:
	return is_drive_locked() or is_casting_palm()

func is_drive_locked() -> bool:
	return motion not in GAITS

func halt_drive() -> void:
	set_move_input(Vector2.ZERO)
	_drive_local = Vector2.ZERO
	_speed = 0.0
	velocity.x = 0.0
	velocity.z = 0.0

func _sample_target() -> Variant:
	if _shot_node != null:
		var target := _shot_node.get_ref() as Node3D
		if is_instance_valid(target) and target.is_inside_tree(): return target.to_global(_shot_offset)
		_shot_node = null
		_shot_target = null
		_start_phase(3)
	return _shot_target

func _turn_toward(point: Vector3, dt: float) -> void:
	if motion not in GAITS and _spell_phase < 0: return
	var flat := point - global_position
	flat.y = 0.0
	if flat.length_squared() < .042: return
	var heading := atan2(flat.x, flat.z)
	var offset := wrapf(heading-global_rotation.y,-PI,PI)
	var collar := deg_to_rad(18.0 if _shot_target != null else 48.0)
	if _shot_target != null:
		var chest_point := _rig.to_global(_rig.get_bone_global_pose(_torso).origin)
		var pitch := atan2(absf(point.y-chest_point.y),flat.length())
		collar *= lerpf(1.0,.32,smoothstep(deg_to_rad(35),deg_to_rad(70),pitch))
	var turn := signf(offset) * maxf(0.0,absf(offset)-collar)
	var speed := target_turn_speed if _shot_target != null else minf(target_turn_speed,patrol_turn_speed)
	var step := clampf(turn*4.0,-deg_to_rad(speed),deg_to_rad(speed))*dt
	global_rotation.y += signf(turn)*minf(absf(turn),absf(step))

func _select_gait(direction: Vector2, sprint: bool) -> void:
	if direction.length_squared() < .025:
		gait = &"Idle"
		_world_octant = -1
		return
	var heading := atan2(direction.x,direction.y)
	var sector := posmod(roundi(heading/(PI*.25)),8)
	if _world_move != null:
		if _world_octant >= 0:
			var change := absf(wrapf(heading-_world_octant*(PI*.25),-PI,PI))
			if change < deg_to_rad(27.0): sector = _world_octant
		_world_octant = sector
	gait = &"Sprint" if sprint and sector==0 else OCTANTS[sector]

## A final state. Returns true only for the first accepted defeat request.
func defeat() -> bool:
	if is_defeated or not is_node_ready(): return false
	is_defeated = true
	_spell_phase = -1
	_shot_target = null
	_shot_node = null
	clear_look_target()
	_world_move = null
	_speed = 0.0
	_drive_local = Vector2.ZERO
	gait = &"Idle"
	return true

func _tick_defeated(dt: float) -> void:
	if not _defeat_started:
		if not is_on_floor():
			velocity.x = 0
			velocity.z = 0
			velocity.y -= 12.0*dt
			move_and_slide()
			return
		_defeat_started = true
		velocity = Vector3.ZERO
		_switch(&"Defeated")
	var before := elapsed
	elapsed = minf(elapsed+dt,anim_length(&"Defeated"))
	_player.advance(dt)
	_set_optics((1.0-smoothstep(.30,.80,elapsed)) * _brightness)
	if before<.43 and elapsed>=.43: _play_foley(STEP,-7.5,.69)
	if before<1.20 and elapsed>=1.20:
		_play_foley(LAND,-3.3,.63)
		action_cue.emit(&"DefeatedImpact")
	if elapsed < anim_length(&"Defeated"): return
	_rig.force_update_all_bone_transforms()
	$BodyShape.set_deferred("disabled",true)
	set_physics_process(false)
	defeated_finished.emit()

func perform(value: StringName) -> bool:
	var clip: StringName = OLD.get(value,value)
	if clip == &"Defeated": return defeat()
	if is_defeated: return false
	if clip in HITS:
		_spell_phase = -1
		_shot_target = null
		_shot_node = null
		_back_motion = 0.0
		_switch(clip)
		if live_coat_enabled:
			var side := -1.0 if clip==&"Hit_Head" else 1.0
			_coat.add_impulse(global_basis*Vector3(side*.48,0,-1.0))
		_impact_flash(clip)
		return true
	if motion not in GAITS or _spell_phase >= 0: return false
	if clip in WATCH:
		halt_drive()
		_switch(clip)
		_play_foley(WATCH_SOUND[clip],-11.0,1.0)
	elif clip == &"Jump" or clip == &"Jump_Start":
		if not is_on_floor(): return false
		_air_speed = _speed
		_jump_axis = _drive_local.normalized() if _speed>.10 else Vector2(0,1)
		_switch(&"Jump_Start")
	elif clip == &"PalmFire" or clip == &"Spell_Simple_Enter":
		_spell_overlay = mobile_palm or gait != &"Idle"
		_start_phase(0)
	elif STRIKES.has(clip) or clip == &"Intimidate":
		_cue_name = value
		_switch(clip)
	else: return false
	return true

func _switch(clip: StringName) -> void:
	var previous := motion
	var phase := -1.0
	if previous in MOVE_AXES and clip in MOVE_AXES:
		phase = fposmod(_player.current_animation_position / anim_length(previous),1.0)
	motion = clip
	elapsed = 0.0
	var transition := .095
	if STRIKES.has(clip): transition = .34 / melee_clip_rate
	elif clip in HITS: transition /= hit_clip_rate
	elif clip in WATCH or previous in WATCH: transition = .23
	elif clip == &"Intimidate": transition = .34
	elif STRIKES.has(previous) and clip in GAITS: transition = .30 / melee_clip_rate
	elif previous in GAITS and clip in GAITS: transition = .28
	if clip == &"Idle": _last_step = -1
	_player.speed_scale = 1.0
	_player.play(clip,transition)
	if phase >= 0.0: _player.seek(phase*anim_length(clip),false)
	if clip == &"Idle" and STRIKES.has(previous):
		# The clip has already returned to the first neutral pose. Keep that match as the blend starts.
		_player.seek(0.0,false)
	motion_changed.emit(clip)

func _start_phase(index: int) -> void:
	_spell_phase = index
	_spell_time = 0.0
	if not _spell_overlay: _switch(SPELL[index])

func _spell_step(dt: float) -> void:
	var clip: StringName = SPELL[_spell_phase]
	var anim := _player.get_animation(clip)
	var old_time := _spell_time
	_spell_time += dt
	if _spell_overlay:
		var w := 1.0
		if _spell_phase == 0: w=smoothstep(0,.15,_spell_time)
		if _spell_phase == 3: w=1.0-smoothstep(anim.length-.18,anim.length,_spell_time)
		for track: int in _tracks[clip]:
			var bone: int = _tracks[clip][track]
			var base := _rig.get_bone_pose(bone)
			if not _saved.has(bone): _saved[bone] = base
			var time := minf(_spell_time,anim.length)
			if anim.track_get_type(track)==Animation.TYPE_ROTATION_3D:
				var sample := anim.rotation_track_interpolate(track,time)
				var rotation := base.basis.get_rotation_quaternion()
				_rig.set_bone_pose_rotation(bone,rotation.slerp(sample,w))
			else:
				var sample := anim.position_track_interpolate(track,time)
				_rig.set_bone_pose_position(bone,base.origin.lerp(sample,w))
		if _current_target == null:
			var aim := _spell_weight(anim.length)
			if aim > 0.0:
				_steer_segment(_upper_arm,_elbow,Vector3(-.31,-.16,1),aim*.89)
				_steer_segment(_elbow,_wrist,Vector3(.11,.10,1),aim*.92)
				_steady_wrist(aim)
	_hand_weight = _spell_weight(anim.length)
	if _spell_phase == 2 and palm_lock_on_release and _shot_node != null and _spell_time >= .065 and _current_target is Vector3:
		# The last few frames of the release use a fixed point, not a magnetized hit.
		_shot_target = _current_target
		_shot_node = null
	if _spell_phase == 2 and old_time < .11 and _spell_time >= .11:
		_want_shot = true
	elif _spell_overlay and _spell_phase == 2 and _recoil > 0.0:
		_brace_recoil()
	var duration := anim.length
	if _spell_phase == 1:
		duration = .32
		if _current_target != null and _spell_time >= duration:
			if _aligned > deg_to_rad(1.4):
				if _spell_time >= 1.9: _start_phase(3)
				return
		if _spell_overlay and motion == &"Sprint":
			var phase := fposmod(_player.current_animation_position/anim_length(&"Sprint"),.5)
			if _spell_time < .60 and not (phase >= .45 or phase < .045):
				return
	if _spell_time >= duration:
		if _spell_phase < 3: _start_phase(_spell_phase+1)
		else:
			_spell_phase = -1
			_shot_target = null
			_shot_node = null
			if not _spell_overlay: _switch(gait)

func _spell_weight(duration: float) -> float:
	if _spell_phase == 0: return smoothstep(.10,duration,_spell_time)
	if _spell_phase == 3: return 1.0-smoothstep(0.0,minf(.32,duration),_spell_time)
	return 1.0

func _skeleton_facing() -> Basis:
	return _rig.global_basis.orthonormalized().inverse() * global_basis.orthonormalized()

func _physics_process(dt: float) -> void:
	_strike_coat.restore()
	_coat.restore()
	for index in _saved: _rig.set_bone_pose(index,_saved[index])
	_saved.clear()
	if is_defeated:
		_tick_defeated(dt)
		return
	_hand_weight = 0.0
	_want_shot = false
	_current_target = _sample_target()
	var prior_drive := global_basis * Vector3(_drive_local.x,0,_drive_local.y)
	if _current_target != null and not (mobile_palm and _world_move is Vector3):
		_turn_toward(_current_target, dt)
	elif _turn_to_look and _look_target is Vector3:
		_turn_toward(_look_target, dt)
	if _world_move is Vector3:
		_select_world_gait()
		var local := global_basis.orthonormalized().inverse() * prior_drive
		_drive_local = Vector2(local.x,local.z)
	# Keep the step cycle alive through deceleration, then settle into idle.
	if motion in GAITS and motion != gait and (gait != &"Idle" or _speed <= .12):
		_switch(gait)
	var before := elapsed
	_recoil = maxf(0.0,_recoil-dt)
	# Sample the clip, displacement and contact cues on the same authored timeline.
	var clip_dt := dt
	if STRIKES.has(motion): clip_dt *= melee_clip_rate
	elif motion in HITS: clip_dt *= hit_clip_rate
	elif _spell_phase >= 0 and not _spell_overlay: clip_dt *= palm_clip_rate
	elapsed += clip_dt
	var travel := Vector2.ZERO
	if motion in GAITS:
		travel = _ground_drive(dt)
	_player.advance(clip_dt)
	if motion in GAITS:
		if motion in MOVE_AXES and _speed > .13: _footfall()
		if _recoil > 0.0 and _spell_overlay and not mobile_palm:
			travel *= 1.0-.54*smoothstep(0.0,.25,_recoil)
	elif motion == &"Hit_Knockback" and not _jumping:
		_drive_local = Vector2.ZERO
		_speed = 0.0
		var displacement := _backstep(elapsed)
		travel.y = -(displacement-_back_motion)/dt
		_back_motion = displacement
		if (before < .38 and elapsed >= .38) or (before < .67 and elapsed >= .67):
			_play_foley(STEP,-5.5,.84)
	elif motion == &"Jump_Start":
		travel = _jump_axis*_air_speed*(1.0-smoothstep(0.0,.31,elapsed))
	elif motion == &"Jump" or _jumping:
		travel = _jump_axis*_air_speed
	elif STRIKES.has(motion) or motion == &"Intimidate":
		_drive_local = _drive_local.move_toward(Vector2.ZERO, dt*maxf(stop_deceleration, 8.0))
		_speed = _drive_local.length()
		travel = _drive_local
		if motion == &"Sword_Dash":
			travel.y += (_dash_travel(elapsed)-_dash_travel(before))/dt
	else:
		_drive_local = Vector2.ZERO
		_speed = 0.0
	var drive := global_basis.x*travel.x + global_basis.z*travel.y
	if constrain_step.is_valid():
		var from := Vector2(global_position.x, global_position.z)
		var next := from + Vector2(drive.x, drive.z) * dt
		var step: Vector2 = constrain_step.call(from, next) - from
		drive = Vector3(step.x, 0.0, step.y) / dt
	elif movement_bounds.has_area():
		var planar := Vector2(global_position.x, global_position.z)
		var step := (planar + Vector2(drive.x, drive.z) * dt).clamp(movement_bounds.position, movement_bounds.end) - planar
		drive = Vector3(step.x, 0.0, step.y) / dt
	velocity.x = drive.x
	velocity.z = drive.z
	if motion == &"Jump_Start" and before < .49 and elapsed >= .49 and is_on_floor():
		velocity.y = 3.95
		_jumping = true
		_air_speed = clampf(_air_speed*.58+.65,.65,2.62)
		_play_foley(STEP,-5.5,.85)
	var downward := velocity.y
	velocity.y -= (14.6 if _jumping else 9.8)*dt
	move_and_slide()
	if _jumping and is_on_floor() and downward <= 0.0:
		_jumping = false
		_ground_discharge(true)
		_play_foley(LAND,-3.8,.91)
		_switch(&"Jump_Land")
	if _spell_phase >= 0: _spell_step(dt * palm_clip_rate)
	elif STRIKES.has(motion) and before < STRIKES[motion] and elapsed >= STRIKES[motion]:
		action_cue.emit(_cue_name)
	if motion == &"Jump_Start" and elapsed >= _player.get_animation(motion).length:
		_switch(&"Jump" if _jumping else &"Jump_Land")
	elif motion == &"Jump_Land" and elapsed >= _player.get_animation(motion).length:
		_switch(gait)
	elif (motion in WATCH or motion in HITS or STRIKES.has(motion) or motion == &"Intimidate") and elapsed >= _player.get_animation(motion).length:
		_switch(&"Jump" if _jumping else gait)
	if live_coat_enabled:
		_keep_hands_outside_hem()
	var facing := _skeleton_facing()
	var look: Variant = _current_target if _current_target != null else _look_target
	if motion in HITS or STRIKES.has(motion) or motion == &"Intimidate": look = null
	# When stared at, the lens snaps to centre, then the neck catches up.
	_eye_lock = move_toward(_eye_lock, 1.0 if meet_eyes and motion == &"Watch_Inspect" else 0.0, dt * 5.0)
	if _eye_lock > 0.0 and _lens >= 0:
		var pose := _rig.get_bone_pose(_lens)
		_saved[_lens] = pose
		var centre := _rig.get_bone_rest(_lens).origin
		centre.z += 0.0018
		_rig.set_bone_pose_position(_lens, pose.origin.lerp(centre, smoothstep(0.0,0.44,_eye_lock)))
	var correction := lerpf(0.24,1.0,_eye_lock) if is_watching() else 1.0
	_aim.apply_gaze(look, facing, dt, _saved, correction)
	_tick_optics(dt)
	_aligned = INF
	if _current_target != null:
		_brace_toward_target(_current_target,facing)
		_aligned = _aim.apply_hand(_current_target, facing, _hand_weight, _saved)
	_fit_shoulder_rig()
	if _want_shot and (_current_target == null or _aligned <= deg_to_rad(1.4)):
		_recoil = .25
		_shoot()
	if live_coat_enabled:
		var lunge := motion == &"Sword_Dash"
		var combat_fit := lunge or motion == &"Sword_Attack"
		if (motion in MOVE_AXES and _speed > .13) or lunge: _fit_stride_to_coat()
		var floor_sample := to_global(Vector3.ZERO) if is_on_floor() else Vector3(0,-10000,0)
		var floor_y := _rig.to_local(floor_sample).y if is_on_floor() else -10000.0
		_coat.solve(dt,get_real_velocity(),floor_y)
		if combat_fit:
			var fit := smoothstep(.015,.12,elapsed)*(1.0-smoothstep(anim_length(motion)-.20,anim_length(motion),elapsed))
			_strike_coat.solve(dt,fit,lunge)
		else:
			_strike_coat.reset()

func _ground_drive(dt: float) -> Vector2:
	var axis: Vector2 = MOVE_AXES.get(gait, Vector2.ZERO)
	var top_speed := _gait_speed(gait)
	var target_speed := top_speed
	if _world_move is Vector3:
		var local: Vector3 = global_basis.orthonormalized().inverse() * _world_move
		axis = Vector2(local.x, local.z)
		target_speed *= axis.length()
	var acceleration := run_acceleration if gait == &"Sprint" else walk_acceleration
	var braking := stop_deceleration if motion == &"Sprint" or _speed > walk_speed else stop_deceleration*.60
	_drive_local = _drive_local.move_toward(axis.normalized()*target_speed, dt*(acceleration if target_speed > _speed else braking))
	_speed = _drive_local.length()
	if motion in MOVE_AXES:
		var fraction := clampf(_speed/maxf(.01,_gait_speed(motion)), 0.0, 1.0)
		var rate := lerpf(1.0, sprint_clip_rate, fraction) if motion == &"Sprint" else 1.0
		_player.speed_scale = lerpf(.66, 1.0, fraction) * rate
	return _drive_local

func _gait_speed(clip: StringName) -> float:
	match clip:
		&"Idle": return 0.0
		&"Walk": return walk_speed
		&"WalkBack": return reverse_speed
		&"Sprint": return run_speed
		_: return side_speed

func _dash_travel(t: float) -> float:
	var phase := clampf((t-DASH_START)/(DASH_END-DASH_START), 0.0, 1.0)
	return (.5-.5*cos(PI*phase))*DASH_DISTANCE

func _fit_stride_to_coat() -> void:
	var pelvis_pose := _rig.get_bone_global_pose(_coat.pelvis)
	var local := pelvis_pose.affine_inverse()
	for chain in _coat_legs:
		var hip := _rig.get_bone_global_pose(chain.x).origin
		var knee := _rig.get_bone_global_pose(chain.y).origin
		var foot := _rig.get_bone_global_pose(chain.z)
		var ankle := local * foot.origin
		var knee_back := (local * knee).z
		var shortened := clampf((-.205-ankle.z)*.92,0.0,.168)
		shortened += clampf((-.233-knee_back)*.69,0.0,.07)
		var sideways := clampf((absf(ankle.x)-.185)*.88,0.0,.100) * (1.0-smoothstep(-.04,.18,ankle.z))
		if motion == &"Sword_Dash":
			sideways += clampf((absf(ankle.x)-.117)*.71,0.0,.074)*smoothstep(.12,.33,ankle.z)
		if shortened + sideways < .001: continue
		var goal := pelvis_pose * Vector3(ankle.x-signf(ankle.x)*sideways,ankle.y,ankle.z+shortened)
		var upper := hip.distance_to(knee)
		var lower := knee.distance_to(foot.origin)
		var ray := goal - hip
		var distance := clampf(ray.length(),absf(upper-lower)+.001,upper+lower-.002)
		var direction := ray.normalized()
		var current := (foot.origin-hip).normalized()
		var bend := knee-hip
		bend = bend-current*bend.dot(current)
		bend -= direction*bend.dot(direction)
		if bend.length_squared() < .00001: continue
		var along := (upper*upper - lower*lower + distance*distance)/(2.0*distance)
		var hinge := hip + direction*along + bend.normalized()*sqrt(maxf(.00001,upper*upper-along*along))
		var fitted_hinge := local*hinge
		fitted_hinge.z += clampf((-.245-fitted_hinge.z)*.85,0.0,.106)
		hinge = pelvis_pose*fitted_hinge
		for bone in [chain.x,chain.y,chain.z]:
			if not _saved.has(bone): _saved[bone] = _rig.get_bone_pose(bone)
		_steer_segment(chain.x,chain.y,hinge-hip,1.0)
		knee = _rig.get_bone_global_pose(chain.y).origin
		_steer_segment(chain.y,chain.z,hip+direction*distance-knee,1.0)
		var shin := _rig.get_bone_global_pose(chain.y).basis.get_rotation_quaternion()
		_rig.set_bone_pose_rotation(chain.z,(shin.inverse()*foot.basis.get_rotation_quaternion()).normalized())

func _brace_toward_target(point: Vector3, facing: Basis) -> void:
	if _hand_weight < .001: return
	var chest := _rig.get_bone_global_pose(_torso)
	var direction := facing.inverse() * (_rig.to_local(point)-chest.origin).normalized()
	var parent := _rig.get_bone_global_pose(_rig.get_bone_parent(_torso))
	if not _saved.has(_torso): _saved[_torso] = _rig.get_bone_pose(_torso)
	# Shift the torso into the gesture while leaving the gait and grounded legs in charge of travel.
	var weight_shift := facing * Vector3(direction.x*.042, absf(direction.y)*.020,.015)
	_rig.set_bone_pose_position(_torso,_rig.get_bone_pose_position(_torso)+parent.basis.inverse()*weight_shift*_hand_weight)

func anim_length(clip: StringName) -> float:
	return _player.get_animation(clip).length

func _backstep(t: float) -> float:
	for i in range(1,BACK_TIME.size()):
		if t <= BACK_TIME[i]:
			var weight := smoothstep(float(BACK_TIME[i-1]),float(BACK_TIME[i]),t)
			return lerpf(float(BACK_DISTANCE[i-1]),float(BACK_DISTANCE[i]),weight)
	return float(BACK_DISTANCE[-1])

func _footfall() -> void:
	var p := _player.current_animation_position / anim_length(motion)
	var foot := int(floor(fposmod(p + (.035 if motion == &"Sprint" else .01),1.0)*2.0))
	if foot == _last_step: return
	_last_step = foot
	_play_foley(STEP,-6.5 if motion == &"Sprint" else -9.5,.83 if foot == 0 else .89)

func _play_foley(stream: AudioStream, volume: float, pitch: float) -> void:
	if not foley_enabled or DisplayServer.get_name() == "headless": return
	var audio := AudioStreamPlayer3D.new()
	if AudioServer.get_bus_index(&"SFX") >= 0: audio.bus = &"SFX"
	if stream in WATCH_SOUND.values(): audio.position = Vector3(0,1.95,0.15)
	elif stream == PULSE: audio.position = Vector3(-0.4,1.36,0.43)
	audio.stream = stream
	audio.volume_db = volume
	audio.pitch_scale = pitch
	audio.unit_size = 6.0
	audio.max_distance = 26.0
	add_child(audio)
	audio.finished.connect(audio.queue_free)
	audio.play()

func _brace_recoil() -> void:
	var kick := smoothstep(0.0,.25,_recoil)
	if not _saved.has(_torso): _saved[_torso] = _rig.get_bone_pose(_torso)
	if not _saved.has(_neck): _saved[_neck] = _rig.get_bone_pose(_neck)
	var chest := _rig.get_bone_pose_rotation(_torso)
	var neck := _rig.get_bone_pose_rotation(_neck)
	_rig.set_bone_pose_rotation(_torso,(chest * Quaternion(Vector3(-1,.36,0).normalized(),.25*kick)).normalized())
	_rig.set_bone_pose_rotation(_neck,(neck * Quaternion(Vector3.RIGHT,.15*kick)).normalized())
	if _current_target == null: _steady_wrist(1.0)

func _fit_shoulder_rig() -> void:
	var chest := _rig.get_bone_global_pose(_torso).basis.get_rotation_quaternion()
	var chest_inverse := chest.inverse()
	var follow := [0.78,0.90,0.99,1.0]
	for side in _arm_pairs.size():
		var joints := _arm_pairs[side]
		var shoulder := _rig.get_bone_global_pose(joints.x).origin
		var elbow := _rig.get_bone_global_pose(joints.y).origin
		var neutral := _rig.get_bone_rest(joints.y).origin.normalized()
		var direction := chest_inverse * (elbow-shoulder).normalized()
		var swing := Quaternion(neutral,direction)
		var ease := smoothstep(.20,.86,neutral.cross(direction).length())
		var sign_ := 1.0 if side==0 else -1.0
		for i in 4:
			var bone := _shoulders[side][i]
			if not _saved.has(bone):
				_saved[bone] = _rig.get_bone_pose(bone)
			var parent_id := _rig.get_bone_parent(bone)
			var parent_basis := _rig.get_bone_global_pose(parent_id).basis.get_rotation_quaternion()
			var trim := Quaternion(Vector3.BACK,deg_to_rad(sign_*(.75+.22*i)))
			var slide := chest * Vector3(sign_*.030,.0047,.0016) * ease
			var mount := _rig.get_bone_rest(bone).origin
			_rig.set_bone_pose_position(bone,mount+parent_basis.inverse()*slide)
			var goal := chest * Quaternion.IDENTITY.slerp(swing,follow[i]) * trim
			_rig.set_bone_pose_rotation(bone,(parent_basis.inverse()*goal).normalized())


func _keep_hands_outside_hem() -> void:
	var waist := _rig.get_bone_global_pose(_coat.pelvis)
	var local := waist.affine_inverse()
	for i in _arm_pairs.size():
		var pair := _arm_pairs[i]
		var side := 1.0 if i==0 else -1.0
		var elbow := _rig.get_bone_global_pose(pair.y).origin
		var pivot := _rig.get_bone_global_pose(pair.x).origin
		var local_elbow := local*elbow
		var elbow_low := 1.0-smoothstep(.22,.42,local_elbow.y)
		var elbow_near := 1.0-smoothstep(.14,.37,absf(local_elbow.z))
		var elbow_clearance := clampf(.330-local_elbow.x*side,0.0,.16)*elbow_low*elbow_near
		if elbow_clearance > .002:
			if not _saved.has(pair.x): _saved[pair.x] = _rig.get_bone_pose(pair.x)
			var reach := (elbow-pivot)+waist.basis*Vector3(side*elbow_clearance,0,0)
			_steer_segment(pair.x,pair.y,reach,.86)
			elbow = _rig.get_bone_global_pose(pair.y).origin
		var wrist := _rig.get_bone_global_pose(pair.z).origin
		var hand := local*wrist
		var low := 1.0-smoothstep(.16,.37,hand.y)
		var near := 1.0-smoothstep(.22,.38,absf(hand.z-.025))
		var opening := .335 - .10*smoothstep(.13,.37,absf(hand.z-.025))
		var correction := clampf(opening-hand.x*side,0.0,.17)*low*near
		if correction < .002: continue
		if not _saved.has(pair.y): _saved[pair.y] = _rig.get_bone_pose(pair.y)
		var goal := wrist+waist.basis*Vector3(correction*side,.012*near,-.013*near)
		_steer_segment(pair.y,pair.z,goal-elbow,.79)

func _steer_segment(bone: int, child: int, direction: Vector3, weight: float) -> void:
	var pose := _rig.get_bone_global_pose(bone)
	var distal := _rig.get_bone_global_pose(child).origin
	var rotor := Quaternion((distal-pose.origin).normalized(),direction.normalized())
	var parent_q := _rig.get_bone_global_pose(_rig.get_bone_parent(bone)).basis.get_rotation_quaternion()
	var goal := parent_q.inverse() * rotor * pose.basis.get_rotation_quaternion()
	var start := _rig.get_bone_pose_rotation(bone)
	_rig.set_bone_pose_rotation(bone,start.slerp(goal.normalized(),weight))

func _steady_wrist(weight: float) -> void:
	var muzzle := _rig.get_bone_global_pose(_palm).basis.x.normalized()
	var forearm := _rig.get_bone_global_pose(_rig.get_bone_parent(_wrist)).basis.get_rotation_quaternion()
	var wrist := _rig.get_bone_global_pose(_wrist).basis.get_rotation_quaternion()
	var level := forearm.inverse() * Quaternion(muzzle, Vector3.BACK) * wrist
	var current := _rig.get_bone_pose_rotation(_wrist)
	_rig.set_bone_pose_rotation(_wrist, current.slerp(level.normalized(), weight))

func _shoot() -> void:
	_rig.force_update_all_bone_transforms()
	var emitter := _rig.global_transform * _rig.get_bone_global_pose(_palm)
	var start := emitter.origin
	_play_foley(PULSE,-1.5,1.0)
	var end := start + emitter.basis.x.normalized()*pulse_range
	var query := PhysicsRayQueryParameters3D.create(start,end,pulse_mask,[get_rid()])
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty(): end = hit.position
	palm_fired.emit(start,end,hit.get("collider"))
	action_cue.emit(&"PalmFire")
	if start.distance_to(end) < 0.001: return
	var beam := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.height = start.distance_to(end)
	mesh.top_radius = 0.021
	mesh.bottom_radius = 0.062
	mesh.radial_segments = 10
	mesh.material = _fx_material
	beam.mesh = mesh
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(beam)
	beam.top_level = true
	beam.global_transform = Transform3D(Basis(Quaternion(Vector3.UP,start.direction_to(end))),start.lerp(end,0.5))
	var flash := OmniLight3D.new()
	flash.light_color = Color("#a2cad0")
	flash.omni_range = 3.0
	flash.light_energy = 3.8
	beam.add_child(flash)
	flash.global_position = start
	var tween := beam.create_tween()
	tween.tween_property(beam,"scale",Vector3(0.02,1,0.02),0.17)
	var blast := MeshInstance3D.new()
	var flare := SphereMesh.new()
	flare.radius = .15
	flare.height = .30
	blast.mesh = flare
	blast.material_override = _fx_material
	blast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.add_child(blast)
	blast.global_position = start
	var flare_tween := blast.create_tween()
	flare_tween.tween_property(blast,"scale",Vector3.ONE*.035,.085)
	if not hit.is_empty(): _mark_impact(end)
	tween.tween_callback(beam.queue_free)

func _mark_impact(at: Vector3) -> void:
	var simple := OmniLight3D.new()
	simple.light_color = Color("#a6c9dc")
	simple.light_energy = 4.0
	simple.omni_range = 2.6
	add_child(simple)
	simple.top_level = true
	simple.global_position = at
	var fade := simple.create_tween()
	fade.tween_property(simple,"light_energy",0.0,.24)
	fade.tween_callback(simple.queue_free)

func _ground_discharge(landing: bool) -> void:
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.25
	mesh.outer_radius = 0.31
	mesh.rings = 24
	mesh.ring_segments = 6
	ring.mesh = mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tint := _fx_material.duplicate() as StandardMaterial3D
	tint.albedo_color = Color(0.30,0.67,0.76,0.45 if landing else 0.63)
	ring.material_override = tint
	add_child(ring)
	ring.top_level = true
	ring.global_position = global_position + Vector3.UP*.052
	ring.scale = Vector3(1,.18,1)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("#8db0bf")
	lamp.light_energy = 1.15 if landing else .80
	lamp.omni_range = 2.2
	ring.add_child(lamp)
	lamp.position.y = 1.5
	var tween := ring.create_tween().set_parallel(true)
	tween.tween_property(ring,"scale",Vector3(3.5,.10,3.5) if landing else Vector3(2,.12,2),.34)
	tween.tween_property(tint,"albedo_color:a",0.0,.27)
	tween.tween_property(lamp,"light_energy",0.0,.30)
	tween.chain().tween_callback(ring.queue_free)

func _impact_flash(clip: StringName) -> void:
	var burst := MeshInstance3D.new()
	var triangles := ImmediateMesh.new()
	var tint := _fx_material.duplicate() as StandardMaterial3D
	tint.albedo_color = Color("#c9d4d6")
	triangles.surface_begin(Mesh.PRIMITIVE_TRIANGLES,tint)
	for i in range(17):
		var angle := float(i)*2.39996
		var distance := .075+.035*float(i%5)
		var direction := Vector3(cos(angle),sin(angle),0.55)
		var offset := direction*distance
		triangles.surface_add_vertex(offset+Vector3(.011,.004,0))
		triangles.surface_add_vertex(offset-Vector3(.011,.004,0))
		triangles.surface_add_vertex(offset+direction*.05)
	triangles.surface_end()
	burst.mesh = triangles
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(burst)
	burst.position = Vector3(0,2.13 if clip==&"Hit_Head" else 1.81,.30)
	var tween := burst.create_tween().set_parallel(true)
	tween.tween_property(burst,"scale",Vector3.ONE*2.4,.22)
	tween.tween_property(tint,"albedo_color:a",0.0,.19)
	tween.chain().tween_callback(burst.queue_free)
