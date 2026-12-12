class_name ScannerUnit
extends Node3D
## Исполнитель: решения принимает Beehave, движение рассчитывает ScannerFlight.

signal discharged(origin: Vector3, end: Vector3, collider: Object)

const FLIGHT := preload("res://world/scanners/ScannerFlight.gd")
const EFFECTS := preload("res://world/scanners/ScannerEffects.gd")
const BRAIN := preload("res://world/scanners/ai/ScannerBrain.gd")
const FAR_HIDE := 260.0
const FAR_WAKE := 225.0
const MODEL_SCALE := 1.6
const CLIPS := {"PATROL": &"Drone_Patrol_Flight", "INTERCEPT": &"Drone_Hover_Scan", "SCAN": &"Drone_Deep_Scan",
	"CHARGE": &"Drone_Charge", "DISCHARGE": &"Drone_Discharge", "LEAVE": &"Drone_Patrol_Flight"}
const SCAN_SOUND := "res://assets/audio/scanner/m2_drone_deep_scan_4s.wav"
const VOICE_ROOT := "res://assets/audio/scanner/voice/"

static var voice_busy_until := 0
var target: Node3D
var patrol_origin: Vector3
var id: int
var state := "PATROL"
var state_time := 0.0
var scan_cooldown := 0.0
var model: Node3D
var anim: AnimationPlayer
var brain: Node
var flight := FLIGHT.new()
var fx: EFFECTS
var _scene: PackedScene
var _camera: Camera3D
var _capsule: CollisionShape3D
var _socket: Node3D
var _skeleton: Skeleton3D
var _socket_bone := -1
var _gm: Node
var _far := true
var _lod_timer := 0.0
var _far_step := 0.0
var _chatter := 50.0
var _pending := ""
var _pending_age := 0.0
var _spoken: Dictionary = {}
var _scan_sound: AudioStreamPlayer3D
var _voice: AudioStreamPlayer3D
var _shot_spent := false
var _suspended := false

func configure(scene: PackedScene, player: Node3D, spawn: Vector3, scanner_id: int) -> void:
	_scene = scene
	target = player
	id = scanner_id
	patrol_origin = spawn
	global_position = spawn
	rotation.y = float(posmod(id,7)) * 0.9
	_gm = get_node_or_null("/root/GameManager")
	_camera = player.get_node_or_null("Head/Camera3D") as Camera3D
	if player is Camera3D: _camera = player as Camera3D
	_capsule = player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	flight.configure(self,player,_camera,spawn,id)
	_chatter = 28.0 + float(posmod(id,5)) * 9.0
	_lod_timer = float(posmod(id,10)) * 0.023
	if spawn.distance_to(player.global_position) <= FAR_HIDE:
		_set_near(true)

func _set_near(near: bool) -> void:
	_far = not near
	if near and not model and _scene:
		model = _scene.instantiate() as Node3D
		model.name = "ScannerModel"
		model.rotation.y = PI # glTF +Z; полёт в Godot идёт по -Z
		model.scale = Vector3.ONE * MODEL_SCALE
		model.position.y = -0.5 * MODEL_SCALE
		add_child(model)
		var players := model.find_children("*","AnimationPlayer",true,false)
		if not players.is_empty(): anim = players[0] as AnimationPlayer
		_socket = model.find_child("EmitterSocket",true,false) as Node3D
		var skeletons := model.find_children("*","Skeleton3D",true,false)
		if not skeletons.is_empty():
			_skeleton = skeletons[0] as Skeleton3D
			_socket_bone = _skeleton.find_bone("EmitterSocket")
		if anim:
			anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
			for key: StringName in [&"Drone_Patrol_Flight",&"Drone_Hover_Scan",&"Drone_Deep_Scan"]:
				if anim.has_animation(key): anim.get_animation(key).loop_mode = Animation.LOOP_LINEAR
			_play_clip()
		_build_audio()
		brain = BRAIN.new()
		brain.name = "ScannerBrain"
		add_child(brain)
		brain.call("configure",self)
	if model: model.visible = near
	if anim: anim.active = near
	if brain: brain.call("set_awake",near)
	if not near: _silence()

func _play_clip() -> void:
	if anim == null: return
	var clip: StringName = CLIPS[state]
	if anim.has_animation(clip) and anim.current_animation != clip:
		anim.play(clip,0.07 if state == "DISCHARGE" else 0.20)

func _audio(label: String, path: String, db: float, radius: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = &"Voice" if "voice" in path.to_lower() else &"SFX"
	p.name = label
	if path != "": p.stream = load(path) as AudioStream
	p.volume_db = db
	p.unit_size = radius
	p.max_distance = 115.0
	add_child(p)
	return p

func _build_audio() -> void:
	_scan_sound = _audio("ScanSound",SCAN_SOUND,-7.5,10.0)
	_voice = _audio("Radio","",0.0,16.0)
	for key: String in ["patrol","detected","scanning","cleared","lost"]:
		_spoken[key] = load(VOICE_ROOT + key + ".wav")

func scanner_notice(key: String) -> void:
	if _spoken.has(key):
		_pending = key
		_pending_age = 0.0

func _pump_audio(delta: float, distance: float) -> void:
	if _voice == null: return
	if state == "PATROL":
		_chatter -= delta
		if _chatter <= 0.0:
			_chatter = 55.0 + float(posmod(id,7)) * 8.0
			if distance < 85.0: scanner_notice("patrol")
	if _pending == "": return
	_pending_age += delta
	if _pending_age > 6.0:
		_pending = ""
		return
	var now := Time.get_ticks_msec()
	if _voice.playing or now < voice_busy_until: return
	_voice.stream = _spoken[_pending]
	_voice.play()
	voice_busy_until = now + int(_voice.stream.get_length() * 1000.0) + 600
	_pending = ""

func _silence() -> void:
	_pending = ""
	for stream: AudioStreamPlayer3D in [_voice,_scan_sound]:
		if stream: stream.stop()
	if fx: fx.quiet()

func _ensure_fx() -> void:
	if fx: return
	fx = EFFECTS.new()
	fx.name = "ScannerEffects"
	add_child(fx)

## Действия при входе в выбранную деревом ветку — не выбирают следующую ветку.
func set_intent(next: String) -> void:
	if state == next or not CLIPS.has(next): return
	if state == "SCAN" and _scan_sound: _scan_sound.stop()
	if state == "CHARGE" and fx: fx.cancel_warning()
	state = next
	state_time = 0.0
	_play_clip()
	match state:
		"INTERCEPT":
			flight.begin_inspection()
			_shot_spent = false
			scanner_notice("detected")
		"SCAN":
			_ensure_fx()
			scanner_notice("scanning")
			if _scan_sound: _scan_sound.play()
		"CHARGE":
			_ensure_fx()
			fx.warning()
			if _gm: _gm.status_message.emit("Сканер: заряд электрошокера")

func at_scan_station() -> bool:
	return flight.at_station()

func player_aim_point() -> Vector3:
	# Центр живой капсулы, в том числе в приседе, подкате и прыжке; не глаза.
	return _capsule.global_position if is_instance_valid(_capsule) else target.global_position + Vector3.UP * 0.95

func muzzle_position() -> Vector3:
	if is_instance_valid(_socket): return _socket.global_position
	if _socket_bone >= 0: return _skeleton.to_global(_skeleton.get_bone_global_pose(_socket_bone).origin)
	# Для пользовательской модели без сокета: передняя точка, не центр дрона.
	return model.to_global(Vector3(0.0,0.52,0.44)) if model else global_position

func _eye() -> Vector3:
	return _camera.global_position if is_instance_valid(_camera) else target.global_position + Vector3.UP * 1.65

func fire_locked_shot(point: Vector3) -> void:
	if _shot_spent or (state != "CHARGE" and state != "DISCHARGE") or not is_instance_valid(target) or not point.is_finite(): return
	if _suspended or (_gm and _gm.call("is_modal_open")) or (target is CollisionObject3D and (target as CollisionObject3D).collision_layer == 0): return
	var start := muzzle_position()
	var dir := start.direction_to(point)
	if dir.length_squared() < 0.5 or start.distance_to(point) > EFFECTS.RANGE: return
	_shot_spent = true
	# Первый физический контакт по сохранённому направлению; игрок может выйти с линии огня.
	var end := start + dir * EFFECTS.RANGE
	var ray := PhysicsRayQueryParameters3D.create(start,end)
	ray.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var collider: Object = hit.get("collider")
	if not hit.is_empty(): end = hit.position
	_ensure_fx()
	fx.discharge(start,end,_eye())
	if collider == target and target.has_method("on_scanner_shock"):
		target.call("on_scanner_shock")
	discharged.emit(start,end,collider)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(target) or target.is_queued_for_deletion(): return
	var dist := global_position.distance_to(target.global_position)
	_lod_timer -= delta
	if _lod_timer <= 0.0:
		_lod_timer = 0.27
		if _far and dist < FAR_WAKE: _set_near(true)
		elif not _far and dist > FAR_HIDE and state == "PATROL": _set_near(false)
	var suspend: bool = (_gm != null and _gm.call("is_modal_open")) or (target is CollisionObject3D and (target as CollisionObject3D).collision_layer == 0)
	if suspend:
		if not _suspended:
			_silence()
			if anim: anim.active = false
			if brain: brain.call("set_awake",false)
		_suspended = true
		return
	if _suspended:
		if anim: anim.active = not _far
		if brain: brain.call("set_awake",not _far)
	_suspended = false
	state_time += delta
	scan_cooldown = maxf(0.0,scan_cooldown - delta)
	if _far:
		_far_step += delta
		if _far_step >= 0.24:
			flight.step("PATROL",state_time,_far_step,false)
			_far_step = 0.0
		return
	_far_step = 0.0
	if not brain: return
	brain.call("step",delta)
	flight.step(state,state_time,delta,dist < 58.0,brain.call("gaze_point"))
	_pump_audio(delta,dist)
	if fx:
		fx.present(state,state_time,muzzle_position(),target.global_position,player_aim_point(),_eye(),bool(brain.get("has_sight")),delta)
