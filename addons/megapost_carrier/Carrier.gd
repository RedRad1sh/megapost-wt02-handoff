extends Node3D
## The root is at floor level and local +X is forward.
signal motion_finished(clip: StringName)
signal cargo_attached(cargo: Node3D)
signal cargo_released(cargo: Node3D)
signal sync_event(kind: StringName, joint: StringName)
const STRIDE := 1.136
const PERIOD := 5.6
const DOCK := Vector3(3.406801, 1.256168, 0.0)
const FEET := [&"Sole_FL", &"Sole_AR", &"Sole_FR", &"Sole_AL"]
const FOOT_SOUNDS := [preload("audio/foot_1.wav"), preload("audio/foot_2.wav")]
const LEG_SOUND := preload("audio/leg_drive.wav")
const BOOM_SOUND := preload("audio/boom_drive.wav")
const LOCK_SOUND := preload("audio/magnet_lock.wav")
const UNLOCK_SOUND := preload("audio/magnet_release.wav")
const LAND_SOUND := preload("audio/cargo_land.wav")
@export_range(0.5, 2.0) var playback_rate := 1.0
## Scene dependencies are loaded by the freight manager's threaded request,
## not when the world planner preloads this controller's constants at startup.
@export_group("City LOD")
@export var city_near_rig: ArrayMesh
@export var city_near_chassis: ArrayMesh
@export var city_mid_mesh: ArrayMesh
@export var city_far_mesh: ArrayMesh
@export var city_shadow_mesh: ArrayMesh
var sound_enabled := true
var motion: StringName = &"Idle"
var elapsed := 0.0
var remaining := 0
var held_cargo: Node3D
var _candidate: Node3D
var _former_parent: Node
var _was_frozen := false
var _loaded_rest := false
var _travel_sign := 1
var _skeleton: Skeleton3D
var _animation: AnimationPlayer
var _socket: BoneAttachment3D
var _hull: MeshInstance3D
var _original_hull: Mesh
var _view_tier := -1 # -1: original/high; 0: full-detail rigid chassis; 1/2: compact LODs
var _chassis: MeshInstance3D
var _shadow: MeshInstance3D
var _pose_interval := 1
var _pose_tick := 0

func _ready() -> void:
	_skeleton = $Rig.find_children("*", "Skeleton3D", true, false)[0]
	_animation = $Rig.find_children("*", "AnimationPlayer", true, false)[0]
	_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_socket = BoneAttachment3D.new()
	_socket.name = "CargoSocket"
	_skeleton.add_child(_socket)
	_socket.bone_name = "LoadSocket"
	_start(&"Idle")

## Game-only render budget: animate a compact shadow caster independently
## of the visible hull. Leave the standalone rig unchanged.
func set_city_visual_detail(low: bool, distance := 16.0) -> void:
	if _hull == null:
		_hull = $Rig.find_child("Hull_and_linkages", true, false) as MeshInstance3D
		if _hull == null:
			return
		_original_hull = _hull.mesh
	var tier := -1
	if low:
		# Hysteresis: standing on a threshold must not repeatedly swap meshes.
		if distance >= (39.0 if _view_tier == 2 else 48.0) and city_far_mesh != null:
			tier = 2
		elif distance >= (12.0 if _view_tier > 0 else 16.0) and city_mid_mesh != null:
			tier = 1
		elif city_near_rig != null and city_near_chassis != null:
			tier = 0
	if tier != _view_tier:
		if tier == 0 and _chassis == null:
			_prepare_chassis()
			if _chassis == null: tier = -1
		_view_tier = tier
		var next_mesh: Mesh = _original_hull if tier < 0 else [city_near_rig,city_mid_mesh,city_far_mesh][tier]
		# Reuse the two live PBR materials, original UVs, tangents and joint indices.
		# Intermediate/far tiers compact the vertex buffer as well as the index buffer.
		if tier >= 0: _inherit_materials(next_mesh)
		_hull.mesh = next_mesh
		if _chassis != null: _chassis.visible = tier == 0
	if low and _shadow == null and city_shadow_mesh != null:
		_shadow = MeshInstance3D.new()
		_shadow.name = "HullShadowLOD"
		_shadow.mesh = city_shadow_mesh
		_shadow.skin = _hull.skin
		_shadow.skeleton = _hull.skeleton
		_shadow.transform = _hull.transform
		_shadow.layers = _hull.layers
		_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_hull.get_parent().add_child(_shadow)
	if _shadow != null:
		if _shadow.visible != low:
			_shadow.visible = low
	var casting := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low and _shadow != null else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if _hull.cast_shadow != casting:
		_hull.cast_shadow = casting
	# Retain full view detail up close and use the original imported LODs beyond it.
	_hull.lod_bias = lerpf(1.0, 0.39, smoothstep(4.5, 13.0, distance)) if low else 1.0
	if tier == 0: _chassis.lod_bias = _hull.lod_bias
	var interval := (3 if distance > 70.0 else (2 if distance > 34.0 else 1)) if low else 1
	if interval != _pose_interval:
		_pose_interval = interval
		_pose_tick = interval - 1

func _inherit_materials(mesh: Mesh) -> void:
	if mesh.surface_get_material(0) == null:
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, _original_hull.surface_get_material(i))

func _prepare_chassis() -> void:
	# All three vertices of each chassis triangle have weight 1 on this joint.
	# One rigid transform suffices; every other triangle remains on the donor rig.
	var joint := _skeleton.find_bone(&"Chassis")
	var skin := _hull.skin
	if skin == null or joint < 0: return
	for i in skin.get_bind_count():
		var named := skin.get_bind_name(i)
		if named != &"Chassis" and not (named == &"" and skin.get_bind_bone(i) == joint): continue
		var attachment := BoneAttachment3D.new()
		attachment.name = "CityChassisSocket"
		attachment.bone_name = &"Chassis"
		_skeleton.add_child(attachment)
		attachment.transform = _skeleton.get_bone_global_pose(joint)
		_chassis = MeshInstance3D.new()
		_chassis.name = "RigidChassis"
		_chassis.skeleton = NodePath()
		_inherit_materials(city_near_chassis)
		_chassis.mesh = city_near_chassis
		_chassis.layers = _hull.layers
		_chassis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_chassis.transform = skin.get_bind_pose(i)
		attachment.add_child(_chassis)
		return

func dock_transform() -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY, DOCK)

func walk_cycles(count: int = 1, direction: int = 1) -> bool:
	if motion != &"Idle" or count < 1 or absi(direction) != 1:
		return false
	remaining = count
	_travel_sign = direction
	_start(&"Carry" if is_instance_valid(held_cargo) else &"Walk")
	return true

func pick_up(load_item: Node3D) -> bool:
	if motion != &"Idle" or is_instance_valid(held_cargo) or not is_instance_valid(load_item):
		return false
	var dock := dock_transform()
	if load_item.global_position.distance_to(dock.origin) > 0.12:
		return false
	if load_item.global_basis.orthonormalized().get_rotation_quaternion().angle_to(dock.basis.orthonormalized().get_rotation_quaternion()) > deg_to_rad(8):
		return false
	_candidate = load_item
	_start(&"Pickup")
	return true

func set_down() -> bool:
	if motion != &"Idle" or not is_instance_valid(held_cargo):
		return false
	_start(&"SetDown")
	return true

func _start(clip: StringName) -> void:
	motion = clip
	elapsed = 0.0
	_loaded_rest = clip == &"Idle" and is_instance_valid(held_cargo)
	var visible_clip := &"Carry" if _loaded_rest else clip
	_animation.play(visible_clip, 0.0)
	var reverse := _travel_sign < 0 and (clip == &"Walk" or clip == &"Carry")
	_animation.seek(_animation.current_animation_length if reverse else 0.0, true)
	_animation.advance(0.0)

func _physics_process(delta: float) -> void:
	if _loaded_rest:
		return
	_pose_tick = (_pose_tick + 1) % _pose_interval
	var amount := delta * playback_rate
	while amount > 0.000001 and not _loaded_rest:
		var length := _animation.current_animation_length
		if length <= 0.0:
			return
		var old := elapsed
		var step := minf(amount, length - elapsed)
		elapsed += step
		amount -= step
		var moving := motion == &"Walk" or motion == &"Carry"
		if moving:
			position += basis.x * (float(_travel_sign) * STRIDE * step / PERIOD)
		# Keep root travel and timeline events on every physics tick. Pickup and
		# release still sample exactly on their contact tick, at any distance.
		if _pose_tick == 0 or motion in [&"Pickup", &"SetDown"] or elapsed >= length - 0.000001:
			_animation.seek(length - elapsed if moving and _travel_sign < 0 else elapsed, true)
			_skeleton.force_update_all_bone_transforms()
		if moving:
			for i in 4:
				var lift := i * PERIOD * 0.25
				var plant := lift + 0.215 * PERIOD
				if _travel_sign < 0:
					var reverse_lift := length - plant
					plant = length - lift
					lift = reverse_lift
				var foot: StringName = FEET[i]
				if (old == 0.0 and lift == 0.0) or (old < lift and elapsed >= lift):
					_sound(LEG_SOUND, foot, -6.0, &"drive")
				if old < plant and elapsed >= plant - 0.000001:
					_sound(FOOT_SOUNDS[i % 2], foot, 1.0, &"plant")
		elif motion == &"Pickup" or motion == &"SetDown":
			_load_events(old)
		if elapsed >= length - 0.000001:
			var completed := motion
			if moving:
				remaining -= 1
			if moving and remaining > 0:
				_start(completed)
			else:
				_start(&"Idle")
				if completed != &"Idle":
					motion_finished.emit(completed)

func _load_events(old: float) -> void:
	if old == 0.0:
		_sound(BOOM_SOUND, &"Boom_R", -2.0, &"lower")
	if motion == &"Pickup":
		if old < 2.65 and elapsed >= 2.65 and is_instance_valid(_candidate):
			_sync_load_socket()
			held_cargo = _candidate
			_candidate = null
			_former_parent = held_cargo.get_parent()
			if held_cargo is RigidBody3D:
				_was_frozen = held_cargo.freeze
				held_cargo.freeze = true
			held_cargo.reparent(_socket, false)
			held_cargo.transform = Transform3D.IDENTITY
			_sound(LOCK_SOUND, &"LoadSocket", 0.0, &"lock")
			cargo_attached.emit(held_cargo)
		if old < 3.25 and elapsed >= 3.25:
			_sound(BOOM_SOUND, &"Boom_L", -1.0, &"lift")
	else:
		if old < 2.70 and elapsed >= 2.70:
			_sound(LAND_SOUND, &"LoadSocket", -2.0, &"touchdown")
		if old < 3.15 and elapsed >= 3.15 and is_instance_valid(held_cargo):
			_sync_load_socket()
			var load_item := held_cargo
			held_cargo = null
			var destination := _former_parent if is_instance_valid(_former_parent) else get_parent()
			load_item.reparent(destination, true)
			if load_item is RigidBody3D:
				load_item.freeze = _was_frozen
			_sound(UNLOCK_SOUND, &"LoadSocket", -1.5, &"unlock")
			cargo_released.emit(load_item)
		if old < 3.35 and elapsed >= 3.35:
			_sound(BOOM_SOUND, &"Boom_L", -4.0, &"retract")

func _sync_load_socket() -> void:
	# BoneAttachment3D can still hold the previous pose after the manual animation seek.
	# Reparent cargo only after the socket has adopted the sampled pose of this tick.
	_socket.transform = _skeleton.get_bone_global_pose(_socket.bone_idx)

func _sound(stream: AudioStream, joint: StringName, gain: float, kind: StringName) -> void:
	sync_event.emit(kind, joint)
	if not sound_enabled or DisplayServer.get_name() == "headless":
		return
	var voice := AudioStreamPlayer3D.new()
	voice.stream = stream
	voice.volume_db = gain
	voice.unit_size = 9.0
	voice.max_distance = 75.0
	add_child(voice)
	voice.top_level = true
	voice.global_position = _skeleton.to_global(_skeleton.get_bone_global_pose(_skeleton.find_bone(joint)).origin)
	voice.finished.connect(voice.queue_free)
	voice.play()
