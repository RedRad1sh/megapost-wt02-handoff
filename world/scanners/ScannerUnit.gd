class_name ScannerUnit
extends Node3D
## Точка интеграции с курьером и менеджером секторов.
signal state_changed(previous: String, current: String)
signal message(text: String)
signal inspection_progress(fraction: float)

signal discharged(origin: Vector3, end: Vector3, collider: Object)

const FLIGHT := preload("res://world/scanners/ScannerFlight.gd")
const EFFECTS := preload("res://world/scanners/ScannerEffects.gd")
const BRAIN := preload("res://world/scanners/ai/ScannerBrain.gd")
const FAR_HIDE := 260.0
const FAR_WAKE := 225.0
const MODEL_SCALE := 1.6
const CONTACT := preload("res://world/scanners/ScannerContact.gd")
const CLIPS := {
	"PATROL": &"Drone_Patrol_Flight", "OBSERVE": &"Drone_Observe",
	"INTERCEPT": &"Drone_Hover_Scan", "SCAN": &"Drone_Deep_Scan",
	"WARNING": &"Drone_Warning", "CHARGE": &"Drone_Charge",
	"DISCHARGE": &"Drone_Discharge", "LEAVE": &"Drone_Release"
}
const SOUND := "res://assets/audio/scanner/observer/"
const SCAN_SOUND := SOUND + "sweep.wav"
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
var brain: BRAIN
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
var _hit: AnimatableBody3D
var _cue: AudioStreamPlayer3D
var _hum: AudioStreamPlayer3D
var _cues := {}
var _last_progress := -1.0
var _exclude: Array[RID] = []

## Вызывается системой урона после подтверждённого попадания игрока.
func notify_attacked(attacker: Node) -> void:
	if not is_instance_valid(target) or not is_instance_valid(attacker):
		return
	if attacker != target and not target.is_ancestor_of(attacker):
		return
	if brain and not _far and not _suspended and not _paused():
		brain.notify_attacked()

func take_damage(amount: float, attacker: Node = null) -> void:
	if amount > 0.0:
		notify_attacked(attacker)

func _paused() -> bool:
	return (is_instance_valid(_gm) and _gm.has_method("is_modal_open") and bool(_gm.call("is_modal_open"))) or (target is CollisionObject3D and (target as CollisionObject3D).collision_layer == 0)

func _make_contact() -> void:
	_hit = CONTACT.new()
	_hit.name = "ScannerContact"
	_hit.sync_to_physics = false
	_hit.collision_mask = 0
	_hit.collision_layer = 1
	_hit.position.y = 0.23
	var capsule := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.80
	shape.height = 1.01
	capsule.shape = shape
	_hit.add_child(capsule)
	add_child(_hit)
	_hit.add_to_group("scanner_contact")
	_exclude.append(_hit.get_rid())

func clear_view(start: Vector3, end: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(start, end, 0xffffffff, _exclude)
	q.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.get("collider") == target


func configure(scene: PackedScene, player: Node3D, spawn: Vector3, scanner_id: int) -> void:
	add_to_group("scanners")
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
		_make_contact()
		flight.ignore_body(_hit)
		_build_audio()
		brain = BRAIN.new()
		brain.name = "ScannerBrain"
		add_child(brain)
		brain.call("configure",self)
	if _hit:
		_hit.collision_layer = 1 if near else 0
	if model: model.visible = near
	if anim: anim.active = near
	if brain: brain.call("set_awake",near)
	if not near: _silence()

func _play_clip() -> void:
	if anim == null: return
	var clip: StringName = CLIPS[state]
	if not anim.has_animation(clip):
		clip = &"Drone_Hover_Scan" if state != "LEAVE" else &"Drone_Patrol_Flight"
	if anim.has_animation(clip) and anim.current_animation != clip:
		anim.play(clip, 0.04 if state == "DISCHARGE" else 0.15)
		if state == "PATROL":
			anim.seek(posmod(id, 37) * 0.101, true)

func _audio(label: String, path: String, db: float, radius: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var bus: StringName = &"Voice" if label == "Radio" else &"SFX"
	p.bus = bus if AudioServer.get_bus_index(bus) >= 0 else &"Master"
	p.name = label
	if path != "" and ResourceLoader.exists(path):
		p.stream = load(path) as AudioStream
	p.volume_db = db
	p.unit_size = radius
	p.max_distance = 115.0
	add_child(p)
	return p

func _build_audio() -> void:
	_scan_sound = _audio("ScanSound",SCAN_SOUND,-7.5,10.0)
	_voice = _audio("Radio","",0.0,16.0)
	_cue = _audio("Servo", "", -6.0, 8.0)
	_hum = _audio("Bearing", SOUND + "bearing.wav", -15.0, 6.0)
	_hum.max_distance = 43.0
	_hum.pitch_scale = 0.97 + float(posmod(id,8)) * 0.009
	for key: String in ["patrol","detected","scanning","cleared","lost"]:
		var path := VOICE_ROOT + key + ".wav"
		if ResourceLoader.exists(path):
			_spoken[key] = load(path)
	for key: String in ["focus","caution","cleared","lost"]:
		_cues[key] = load(SOUND + key + ".wav")

func _sound(key: String) -> void:
	if _cue and _cues.has(key):
		_cue.stream = _cues[key]
		_cue.play()

func feedback(text: String) -> void:
	message.emit(text)
	if is_instance_valid(_gm) and _gm.has_signal("status_message"):
		_gm.emit_signal("status_message", text)

func begin_contact() -> void:
	_shot_spent = false
	flight.begin_inspection()
	_last_progress = -1.0

func warn_escape(attempt: int) -> void:
	_sound("caution")
	feedback("Сканер • Остановитесь для проверки." if attempt == 1 else "Сканер • Последнее предупреждение. Остановитесь.")


func scanner_notice(key: String) -> void:
	if key in ["cleared", "lost"]:
		_sound(key)
		if key == "cleared":
			inspection_progress.emit(1.0)
			feedback("Сканер • Проверка завершена. Проходите.")
	if _spoken.has(key):
		_pending = key
		_pending_age = 0.0

func _pump_audio(delta: float, distance: float) -> void:
	if _voice == null: return
	if distance < 42.0 and not _hum.playing and _hum.stream:
		_hum.play()
	elif distance >= 42.0 and _hum.playing:
		_hum.stop()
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
	for stream: AudioStreamPlayer3D in [_voice,_scan_sound,_cue,_hum]:
		if stream: stream.stop()
	if fx: fx.quiet()

func _ensure_fx() -> void:
	if fx: return
	fx = EFFECTS.new()
	fx.name = "ScannerEffects"
	add_child(fx)

func set_intent(next: String) -> void:
	if state == next or not CLIPS.has(next):
		return
	var previous := state
	if previous == "SCAN" and _scan_sound:
		_scan_sound.stop()
	if previous == "CHARGE" and fx:
		fx.cancel_warning()
	state = next
	state_time = 0.0
	if state not in ["INTERCEPT","LEAVE"]:
		_pending = ""
	_play_clip()
	match state:
		"OBSERVE":
			_sound("focus")
			scanner_notice("detected")
			feedback("Сканер • Обнаружен курьер. Дождитесь проверки.")
		"SCAN":
			_ensure_fx()
			var resume := brain.scan_time if brain else 0.0
			if resume > 0.0 and anim and anim.current_animation == CLIPS["SCAN"]:
				anim.seek(resume, true)
			if _scan_sound and _scan_sound.stream:
				_scan_sound.play(resume)
		"WARNING":
			_ensure_fx()
		"CHARGE":
			_ensure_fx()
			fx.warning()
			feedback("Сканер • Ответ на нападение." if brain.get("cause") == "attack" else "Сканер • Остановитесь. Заряд.")
	state_changed.emit(previous, state)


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
	if _suspended or _paused() or not brain or brain.get("cause") not in ["attack", "escape"]: return
	var start := muzzle_position()
	var dir := start.direction_to(point)
	if dir.length_squared() < 0.5 or start.distance_to(point) > EFFECTS.RANGE: return
	_shot_spent = true
	# Первый физический контакт по сохранённому направлению; игрок может выйти с линии огня.
	var end := start + dir * EFFECTS.RANGE
	var ray := PhysicsRayQueryParameters3D.create(start,end,0xffffffff,_exclude)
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
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		if not _far:
			_set_near(false)
		return
	var dist := global_position.distance_to(target.global_position)
	_lod_timer -= delta
	if _lod_timer <= 0.0 and not _suspended:
		_lod_timer = 0.27
		if _far and dist < FAR_WAKE and _scene: _set_near(true)
		elif not _far and dist > FAR_HIDE and state == "PATROL": _set_near(false)
	var suspend := _paused()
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
	if state == "LEAVE" and state_time >= 1.4 and anim and anim.current_animation != &"Drone_Patrol_Flight" and anim.has_animation(&"Drone_Patrol_Flight"):
		anim.play(&"Drone_Patrol_Flight", 0.25)
	if state == "SCAN":
		var progress := clampf(float(brain.get("scan_time")) / BRAIN.SCAN_SECONDS, 0.0, 1.0)
		if not is_equal_approx(progress, _last_progress):
			_last_progress = progress
			inspection_progress.emit(progress)
	flight.step(state, state_time, delta, dist < 58.0, brain.call("gaze_point"))
	_pump_audio(delta,dist)
	if fx:
		fx.present(state,brain.scan_time if state == "SCAN" else state_time,muzzle_position(),target.global_position,player_aim_point(),_eye(),bool(brain.get("has_sight")),delta)
