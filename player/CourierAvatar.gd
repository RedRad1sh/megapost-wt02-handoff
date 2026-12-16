extends Node3D
## CourierAvatar — тело Expedition на игровом скелете UAL и камера от первого лица.
## Порт тестового проекта mirrors_edge_pov_godot4_test (TdSwanNeck, SetHipsOffset):
##  - камера берёт положение от кости Head и сглаживает анимацию отдельно от мыши;
##  - подкат, стена и кувырок используют опору мотора без скачка при переходе;
##  - в POV голова скрыта, а все части тела отбрасывают полную тень;
##  - TdSwanNeck: при взгляде вниз ниже 15° камера уходит вперёд до 35 см и вниз до 30 см (видно грудь, ноги, стопы);
##  - SetHipsOffset: при взгляде вниз, в подкате, лазании и в воздухе скелет отъезжает назад.
## Клипы (скелет у всех один, 65 костей, UE-имена):
##  - UAL1 Standard (библиотека по умолчанию): Idle, Walk, Jog_Fwd, Sprint, присед, прыжок, кувырок;
##  - addons/courier_pov/Courier.glb («pov/»): бег по стене WallRun_L/R, подкат Slide_Start/Slide;
##  - UAL2 Standard («ual/»): лазание ClimbUp_1m.
## set_first_person(false) (спектатор F9, съёмки): целое тело, камера не трогается.

const CityLook := preload("res://core/CityLook.gd")
const CHARACTER := "res://assets/models/courier/Expedition_GameRig_Fixed.glb"
const PREVIOUS_MODELS := [
	"res://assets/models/courier/Expedition_Wardrobe_Sorter.glb",
	"res://assets/models/courier/Expedition_GameRig.glb",
]
const CORRECTIONS := "res://assets/models/courier/anim/ExpeditionCorrections.tres"
const MAX_STRIDE_HZ := 1.7
var _expedition_fixed := false
var _grounded_roll := false
const UAL_CLIPS := "res://assets/models/courier/anim/UAL2_Standard.glb"
const UAL1_CLIPS := "res://assets/models/courier/anim/UAL1_Standard.glb"
const POV_CLIPS := "res://addons/courier_pov/Courier.glb"
# Два клипа WallRun из MegaPost_Courier_POV_Godot_Patch (1), без изменения ключей.
const PATCH_WALL_RUN := "res://assets/models/courier/anim/PatchWallRun.tres"
const WALL_PALM_CONTACT := preload("res://player/WallrunPalmContact.gd")
const WALL_FOOT_PLANT := preload("res://player/parkour/WallFootPlant.gd")
const LEDGE_HANDS := preload("res://player/parkour/LedgeGripHands.gd")
const Travel := preload("res://player/parkour/ParkourPresentation.gd")
var _travel := Travel.new()
const STRIKE := preload("res://player/CourierStrike.gd")
# Mannequin_F из mirrors_edge_pov_godot4_test (4): исходные ключи и темп POV.
const REFERENCE_GROUND := "res://assets/models/courier/anim/ReferenceGroundPort.tres"
const REFERENCE_GROUND_LIBRARY := "reference_ground"
const GROUND_GAIT := "res://assets/models/courier/anim/CourierGroundGait.res"
const S := ParkourMotor.S
const LOOP_CLIPS := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Crouch_Idle", "Crouch_Fwd", "Jump",
		"pov/WallRun_L", "pov/WallRun_R", "pov/Slide", "travel/SlideLow", "travel/Hang",
		"travel/PipeSlide", "travel/Float", "travel/Fall", "travel/Climb"]
const POV_VARIANTS := {
	"Jump_Start": "travel/Rise", "Jump": "travel/Float", "Roll": "travel/RollTuck",
	"pov/Slide_Start": "travel/SlideEnter", "pov/Slide": "travel/SlideLow", "pov/Slide_Exit": "travel/SlideRise"
}
const CLIMB_CLIP := "ual/ClimbUp_1m"
const IDLE_CLIP := "Idle"
# Обычный ход курьера — 3.4 м/с. Разные пороги входа и выхода убирают дрожание на границе.
const WALK_MAX := 3.65
const JOG_MAX := 5.6
const GAIT_MARGIN := 0.15
const GAIT_REFERENCE_SPEED := 4.0
const SLIDE_ENTER_TIME := 0.16

## TdSwanNeck
const SWAN_FORWARD := 0.35
const SWAN_DOWN := 0.30
const SWAN_START_DEG := 15.0
const SWAN_MAX_DEG := 89.0
const SWAN_SMOOTH := 0.070
## SetHipsOffset: отвод таза назад при взгляде вниз (20°..85°) + добавка по состоянию.
const HIPS_BACK_MAX := 0.14
const HIPS_BACK_BY_STATE := {S.AIR: 0.08, S.SLIDE: 0.16, S.WALLCLIMB: 0.12, S.LEDGE_HANG: 0.12,
		S.LEDGE_PULLUP: 0.12, S.VAULT: 0.12, S.LEDGE_DESCEND: 0.12, S.LEDGE_LEAP: 0.12}
## Одинаковая плоскость отсечения во всех позах от первого лица, включая бег по стене.
const NEAR_POV := 0.05
# faith_true_fp_pov.gd из mirrors_edge_pov_godot4_test (4).
const REFERENCE_EYE_OFFSET := Vector3(0.0, 0.08, 0.09)
const REFERENCE_HEAD_BOB := 0.25
const REFERENCE_FOV := 59.0
const SPRINT_FOV_GAIN := 3.5
# Затухание без перелёта. Обе скорости — только для добавки от позы, не для обзора мышью.
const EYE_TRACK_RATE := 24.0
const ANGLE_TRACK_RATE := 23.0
const VISUAL_TELEPORT_DISTANCE := 0.8
const SLIDE_POSE_IN := 0.10
const SLIDE_POSE_OUT := 0.18
const LEDGE_EYE_RELEASE_TIME := 0.22
const WALL_FOV := 72.0
## Кость головы держится на столько позади камеры (глаза впереди черепа).
const EYE_BACK := 0.15
## Предел сдвига тела под камеру (м) — защита от рывков на кривых клипах.
const PIN_MAX := 0.6
## Скорость подтягивания тела под камеру (1/с): без сглаживания тело дёргается при смене клипа (присед -> стойка).
const PIN_RATE := 18.0
## Переходы между клипами (с): присед <-> стойка — по времени опускания камеры (мотор ~0.6 с), руки не мелькают.
const BLEND_DEFAULT := 0.15
const BLEND_CROUCH := 0.55


var courier: CharacterBody3D = null
## Камера от первого лица (тело без головы, камера в глазах). false — спектатор/съёмки.
var show_in_first_person: bool = false

var _state: int = -1
var _clip: String = ""
var _gaits := AnimationLibrary.new()
var _driven := false
var _base_fov := 68.0
var _mount_interpolation := Node.PHYSICS_INTERPOLATION_MODE_INHERIT
var _skeleton: Skeleton3D = null
var _anim: AnimationPlayer = null
var _holder: Node3D = null
var _mesh_root: Node3D = null
var _body: MeshInstance3D = null
var _shadow: MeshInstance3D = null
var _parts: Array[BodyPart] = []
var _wall_palm: WALL_PALM_CONTACT
var _wall_feet: WALL_FOOT_PLANT
var _ledge_hands: LEDGE_HANDS
var _camera: Camera3D = null
var _base_near := 0.35
var _state_age := 0.0
var _head_bone := -1
var _bind_head_basis := Basis.IDENTITY
var _view_valid := false
var _view_eye := Vector3.ZERO
var _view_eye_velocity := Vector3.ZERO
var _view_angles := Vector3.ZERO
var _view_angle_velocity := Vector3.ZERO
var _slide_pose_weight := 0.0
var _ledge_eye_from := Vector3.ZERO # last hanging eye relative to the interpolated player
var _ledge_eye_release := 1.0
var _motion_sampled := false
var _motion_previous := Vector3.ZERO
var _motion_current := Vector3.ZERO
var _visual_offset := Vector3.ZERO
var _swan := Vector2.ZERO
var _hips := 0.0
var _ready_ok: bool = false


class BodyPart:
	var model: MeshInstance3D
	var shadow: MeshInstance3D
	var full: Mesh
	var pov: Mesh # null for parts hidden in first person


func _ready() -> void:
	# В _process выбираем клип, обновляем позу и только затем читаем её для камеры.
	process_priority = 1000
	process_physics_priority = 1000 # Снять позицию после шага мотора.
	_build()


func _build() -> void:
	var character: PackedScene
	for path: String in [CHARACTER] + PREVIOUS_MODELS:
		if ResourceLoader.exists(path):
			character = load(path) as PackedScene
			if character != null:
				_expedition_fixed = path == CHARACTER
				break
	if character == null:
		push_warning("CourierAvatar: не удалось загрузить %s" % CHARACTER)
		return
	var instance := character.instantiate()
	var scene := instance as Node3D
	if scene == null:
		if instance != null:
			instance.free()
		push_warning("CourierAvatar: корень модели должен быть Node3D")
		return
	_holder = Node3D.new()
	_holder.name = "Body"
	# Персонаж из GLB смотрит в +Z, курьер — в -Z.
	_holder.rotation.y = PI
	add_child(_holder)
	_holder.add_child(scene)
	_mesh_root = scene
	_skeleton = _find(scene, "Skeleton3D") as Skeleton3D
	if _skeleton == null:
		_holder.hide()
		push_warning("CourierAvatar: в модели Expedition нет скелета")
		return
	_head_bone = _skeleton.find_bone("Head")
	if _head_bone >= 0:
		_bind_head_basis = _skeleton.get_bone_global_rest(_head_bone).basis.orthonormalized()
	_build_mesh_parts()
	if _body == null:
		_holder.hide()
		push_warning("CourierAvatar: в модели Expedition нет Character_Mesh")
		return
	# Руки, плечи и торс — один меш на одном скелете, в том числе на стене.
	_wall_palm = WALL_PALM_CONTACT.new()
	_wall_palm.name = "WallrunPalmContact"
	_skeleton.add_child(_wall_palm)
	_wall_feet = WALL_FOOT_PLANT.new()
	_wall_feet.name = "WallFootPlant"
	_skeleton.add_child(_wall_feet)
	_ledge_hands = LEDGE_HANDS.new()
	_ledge_hands.name = "LedgeGripHands"
	_skeleton.add_child(_ledge_hands)
	_load_clips()
	_ready_ok = not _view_clip(IDLE_CLIP).is_empty()
	if not _ready_ok:
		_holder.hide()
		push_warning("CourierAvatar: нет Idle, используется обычная камера")
		return
	var parent := get_parent()
	_camera = parent.get_node_or_null("Head/Camera3D") as Camera3D if parent != null else null
	if _camera != null:
		_base_near = _camera.near
		_base_fov = _camera.fov
		_mount_interpolation = _camera.get_parent().physics_interpolation_mode
	_apply_visibility()
	play_clip(IDLE_CLIP)


func _build_mesh_parts() -> void:
	for child in _skeleton.get_children():
		var model := child as MeshInstance3D
		if model == null or model.mesh == null or model.skin == null:
			continue
		var part := BodyPart.new()
		part.model = model
		part.full = model.mesh
		match model.name:
			&"Character_Mesh":
				# У основного меша есть также поверхности лица и капюшона.
				part.pov = _strip_bones(part.full, model.skin, ["Head", "neck_01"], 0.22)
			&"Inner_Collar":
				part.pov = part.full
			# Portrait_Head (включая шею) в POV не виден.
		model.extra_cull_margin = 2.0
		var shadow := MeshInstance3D.new()
		shadow.name = "Shadow_%s" % model.name
		shadow.mesh = part.full
		shadow.skin = model.skin
		shadow.skeleton = model.skeleton
		shadow.transform = model.transform
		shadow.layers = model.layers
		shadow.extra_cull_margin = model.extra_cull_margin
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_skeleton.add_child(shadow)
		part.shadow = shadow
		_parts.append(part)
		if model.name == &"Character_Mesh":
			_body = model
			_shadow = shadow


## Клипы на наш скелет: пути треков переписываются на «Skeleton3D:<кость>» от предка скелета.
func _load_clips() -> void:
	_anim = AnimationPlayer.new()
	_anim.name = "Clips"
	# Кадр скелета вычисляется один раз, после выбора клипа и до чтения глаз.
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	add_child(_anim)
	_anim.root_node = _anim.get_path_to(_skeleton.get_parent())
	var standard := _library_from(UAL1_CLIPS)
	var pov := _library_from(POV_CLIPS)
	_merge_library(pov, _optional_library(PATCH_WALL_RUN))
	var ground := _optional_library(REFERENCE_GROUND)
	if ground.has_animation(IDLE_CLIP) and standard.has_animation(IDLE_CLIP):
		var idle := _make_relaxed_idle(ground.get_animation(IDLE_CLIP), standard.get_animation(IDLE_CLIP))
		ground.remove_animation(IDLE_CLIP)
		ground.add_animation(IDLE_CLIP, idle)
	_gaits = _optional_library(GROUND_GAIT)
	_merge_library(ground, _gaits)
	_anim.add_animation_library("", standard)
	_anim.add_animation_library("pov", pov)
	_anim.add_animation_library("travel", _optional_library(Travel.LIBRARY_PATH))
	_anim.add_animation_library("ual", _library_from(UAL_CLIPS))
	_anim.add_animation_library(REFERENCE_GROUND_LIBRARY, ground)
	if _expedition_fixed and ResourceLoader.exists(CORRECTIONS):
		_apply_corrections()
	# У каждого игрока свои копии. Не меняем общие ресурсы и одноразовые действия.
	for key in _anim.get_animation_list():
		var name_in_pack := String(key).trim_prefix(REFERENCE_GROUND_LIBRARY + "/")
		if name_in_pack in LOOP_CLIPS:
			_anim.get_animation(key).loop_mode = Animation.LOOP_LINEAR


## Правим только копии анимаций текущего игрока.
func _apply_corrections() -> void:
	var corrections := load(CORRECTIONS) as AnimationLibrary
	if corrections == null:
		return
	for label in corrections.get_animation_list():
		var key := String(label).replace("__", "/")
		if not _anim.has_animation(key):
			continue
		var target := _anim.get_animation(key)
		var patch := corrections.get_animation(label)
		if not is_equal_approx(target.length, patch.length):
			push_warning("CourierAvatar: изменилась длина %s, правки пропущены" % key)
			continue
		for i in patch.get_track_count():
			var path := patch.track_get_path(i)
			if path.get_subname_count() != 1 or _skeleton.find_bone(path.get_subname(0)) < 0:
				continue
			var previous := target.find_track(path, patch.track_get_type(i))
			if previous >= 0:
				target.remove_track(previous)
			patch.copy_track(i, target)
			if key == "travel/RollTuck" and path.get_subname(0) == &"pelvis" and patch.track_get_type(i) == Animation.TYPE_POSITION_3D:
				_grounded_roll = true


func _optional_library(path: String) -> AnimationLibrary:
	var source := load(path) as AnimationLibrary if ResourceLoader.exists(path) else null
	var result := AnimationLibrary.new()
	if source == null:
		push_warning("CourierAvatar: недоступна библиотека %s" % path)
		return result
	for key in source.get_animation_list():
		result.add_animation(key, _for_skeleton(source.get_animation(key)))
	return result


func _merge_library(target: AnimationLibrary, source: AnimationLibrary) -> void:
	for key in source.get_animation_list():
		if target.has_animation(key):
			target.remove_animation(key)
		target.add_animation(key, source.get_animation(key))


func _for_skeleton(source: Animation) -> Animation:
	var result := source.duplicate() as Animation
	for i in range(result.get_track_count() - 1, -1, -1):
		var path := result.track_get_path(i)
		if path.get_subname_count() != 1:
			continue
		var bone := path.get_subname(0)
		# При новой ориентации ключиц положение плеч задаётся скелетом.
		if _expedition_fixed and bone in [&"upperarm_l", &"upperarm_r"] and result.track_get_type(i) == Animation.TYPE_POSITION_3D and result.track_get_key_count(i) == 1:
			result.remove_track(i)
			continue
		if _skeleton.find_bone(bone) >= 0:
			result.track_set_path(i, NodePath("%s:%s" % [_skeleton.name, bone]))
	return result


## Сохраняем корпус и ноги из POV Idle. Только плечи, предплечья и кисти — из обычной стойки.
func _make_relaxed_idle(reference: Animation, standing: Animation) -> Animation:
	var idle: Animation = reference.duplicate()
	for i in standing.get_track_count():
		if standing.track_get_type(i) != Animation.TYPE_ROTATION_3D:
			continue
		var path := standing.track_get_path(i)
		var bone := String(path.get_concatenated_subnames())
		var track := idle.find_track(path, Animation.TYPE_ROTATION_3D)
		if bone.begins_with("clavicle_") or bone.begins_with("upperarm_") or bone.begins_with("lowerarm_") or bone.begins_with("hand_"):
			if track >= 0:
				idle.remove_track(track)
			standing.copy_track(i, idle)
		elif track >= 0 and standing.track_get_key_count(i) == 1 and idle.track_get_key_count(track) == 1:
			if bone.get_slice("_", 0) not in ["thumb", "index", "middle", "ring", "pinky"]:
				continue
			var straight: Quaternion = idle.track_get_key_value(track, 0)
			var closed: Quaternion = standing.track_get_key_value(i, 0)
			idle.track_set_key_value(track, 0, straight.slerp(closed, 0.38))
	return idle


func _view_clip(base_name: String) -> String:
	# Сначала проверяем фактический клип. У POV может не быть одноимённого клипа UAL.
	if show_in_first_person:
		var variant: String = POV_VARIANTS.get(base_name, "")
		if not variant.is_empty() and _anim.has_animation(variant):
			return variant
	var ground := "%s/%s" % [REFERENCE_GROUND_LIBRARY, base_name]
	if (show_in_first_person or (_expedition_fixed and _gaits.has_animation(base_name))) and _anim.has_animation(ground):
		return ground
	if _anim.has_animation(base_name):
		return base_name
	if _anim.has_animation(ground):
		return ground
	if not base_name.contains("/") and _anim.has_animation("ual/" + base_name):
		return "ual/" + base_name
	return ""


func _library_from(path: String) -> AnimationLibrary:
	var library := AnimationLibrary.new()
	if not ResourceLoader.exists(path):
		push_warning("CourierAvatar: нет %s" % path)
		return library
	var packed := load(path) as PackedScene
	if packed == null:
		return library
	var scene := packed.instantiate()
	var src_anim := _find(scene, "AnimationPlayer") as AnimationPlayer
	if src_anim != null:
		for clip_name in src_anim.get_animation_list():
			var src: Animation = src_anim.get_animation(clip_name)
			if src != null:
				library.add_animation(clip_name, _for_skeleton(src))
	scene.free()
	return library


## Копия меша без треугольников, чьи вершины привязаны к костям bones (суммарный вес > threshold).
func _strip_bones(src: Mesh, skin: Skin, bones: Array, threshold: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	var drop := {}
	if skin != null:
		for b in skin.get_bind_count():
			var n := String(skin.get_bind_name(b))
			if n.is_empty() and skin.get_bind_bone(b) >= 0 and skin.get_bind_bone(b) < _skeleton.get_bone_count():
				n = _skeleton.get_bone_name(skin.get_bind_bone(b))
			if n in bones:
				drop[b] = true
	for s in src.get_surface_count():
		var arr := src.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bi := PackedInt32Array() if arr[Mesh.ARRAY_BONES] == null else PackedInt32Array(arr[Mesh.ARRAY_BONES])
		var bw := PackedFloat32Array() if arr[Mesh.ARRAY_WEIGHTS] == null else PackedFloat32Array(arr[Mesh.ARRAY_WEIGHTS])
		var idx := PackedInt32Array() if arr[Mesh.ARRAY_INDEX] == null else PackedInt32Array(arr[Mesh.ARRAY_INDEX])
		if verts.is_empty() or bi.is_empty() or bw.size() != bi.size():
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(s))
			continue
		if idx.is_empty():
			idx = PackedInt32Array(range(verts.size()))
		var per := bi.size() / verts.size()
		var cut := PackedByteArray()
		cut.resize(verts.size())
		for v in verts.size():
			var w := 0.0
			for k in per:
				if drop.has(bi[v * per + k]):
					w += bw[v * per + k]
			cut[v] = 1 if w > threshold else 0
		var keep := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if cut[idx[t]] == 0 and cut[idx[t + 1]] == 0 and cut[idx[t + 2]] == 0:
				keep.append(idx[t])
				keep.append(idx[t + 1])
				keep.append(idx[t + 2])
		if keep.is_empty():
			continue
		arr[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(s))
	return out


func _find(node: Node, cls: String) -> Node:
	if node.is_class(cls):
		return node
	for c in node.get_children():
		var f := _find(c, cls)
		if f != null:
			return f
	return null


func is_ready() -> bool:
	return _ready_ok


func clip_list() -> PackedStringArray:
	return _anim.get_animation_list() if _anim != null else PackedStringArray()


func current_clip() -> String:
	return _clip


func reset_motion(clear_clip := true) -> void:
	# При переносе в другую точку не смешиваем новую позу с предыдущим кувырком.
	if clear_clip and _ready_ok:
		_anim.stop(true)
		_clip = ""
		_driven = false
	_travel.reset()
	_view_valid = false
	_slide_pose_weight = 0.0
	_motion_sampled = false
	_visual_offset = Vector3.ZERO
	_swan = Vector2.ZERO
	_hips = 0.0
	_ledge_eye_release = 1.0
	_state = -1
	if _holder != null:
		_holder.rotation.y = PI
		_holder.position = Vector3.ZERO
	if _mesh_root != null:
		_mesh_root.position = Vector3.ZERO


func set_first_person(on: bool) -> void:
	reset_motion(false)
	show_in_first_person = on
	if not _ready_ok:
		return
	# Здесь интерполяцию считаем сами. Встроенная добавляла ещё один тик к рукам и камере.
	_holder.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF if on else Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	if _camera != null:
		_camera.get_parent().physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF if on else _mount_interpolation
	for modifier in [_wall_palm, _wall_feet, _ledge_hands]:
		modifier.courier = courier
		modifier.enabled = on
	_apply_visibility()
	if not _clip.is_empty():
		var variant := _view_clip(_clip)
		if not variant.is_empty() and _anim.assigned_animation != variant:
			var length := _anim.current_animation_length
			var phase := _anim.current_animation_position / length if length > 0.0 else 0.0
			_anim.speed_scale = 1.0
			_anim.play(variant, 0.0, _clip_local_rate(_clip))
			_anim.seek(clampf(phase, 0.0, 1.0) * _anim.current_animation_length, true)


func _apply_visibility() -> void:
	if _parts.is_empty():
		return
	for part in _parts:
		part.model.mesh = part.pov if show_in_first_person and part.pov != null else part.full
		part.model.visible = not show_in_first_person or part.pov != null
		part.model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if show_in_first_person else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		part.shadow.visible = show_in_first_person
	if not show_in_first_person and _camera != null:
		var mount := _camera.get_parent() as Node3D
		mount.rotation = Vector3.ZERO
		if courier != null:
			mount.position = courier.get("head_base_position")
		_camera.position = Vector3.ZERO
		_camera.near = CityLook.near_for(_camera, _base_near)
		_camera.fov = _base_fov


func _physics_process(_delta: float) -> void:
	if not _ready_ok or courier == null or not show_in_first_person:
		return
	var position_now := courier.global_position
	var reset := not _motion_sampled or _motion_current.distance_to(position_now) > VISUAL_TELEPORT_DISTANCE
	_motion_previous = position_now if reset else _motion_current
	_motion_current = position_now
	_motion_sampled = true
	if reset:
		_view_valid = false
		_slide_pose_weight = 0.0
		_ledge_eye_release = 1.0


func _update_visual_offset() -> void:
	_visual_offset = Vector3.ZERO
	if _motion_sampled and courier.is_physics_processing() and _motion_current.is_equal_approx(courier.global_position):
		var t := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
		# Та же пара тиков, что и у фазы кувырка. Лишний тик задержки уводил стопы назад.
		_visual_offset = _motion_previous.lerp(_motion_current, t) - _motion_current
	# Тело и глаза получают один и тот же сдвиг между тиками. Коллизия остаётся на шаге мотора.
	_holder.position = global_basis.inverse() * _visual_offset


func _process(delta: float) -> void:
	if not _ready_ok:
		return
	var motor = courier.get("parkour") if courier != null else null
	if motor == null:
		_anim.advance(delta)
		return
	if show_in_first_person:
		_update_visual_offset()
	_update_clip(motor, delta)
	_anim.advance(delta)
	if show_in_first_person:
		_update_pov(delta, motor)


## Глаза и поправка вращения из faith_true_fp_pov.gd.
func _reference_eye_pose() -> Transform3D:
	var head_pose := _skeleton.get_bone_global_pose(_head_bone)
	var head_basis_ortho := head_pose.basis.orthonormalized()
	var local_eye := head_pose.origin + head_basis_ortho * REFERENCE_EYE_OFFSET
	var raw_euler := (_bind_head_basis.inverse() * head_basis_ortho).get_euler()
	# Preserve eye position and lateral sway. A forward lean in the running
	# clip must not tip the player's aim down at the start of every sprint.
	var angles := Vector3(
		0.0,
		clampf(raw_euler.y, -0.35, 0.35),
		-clampf(raw_euler.z, -0.25, 0.25)
	) * REFERENCE_HEAD_BOB
	return Transform3D(Basis.from_euler(angles), courier.to_local(_skeleton.to_global(local_eye) - _visual_offset))


func _damp_track(value: Vector3, velocity: Vector3, target: Vector3, rate: float, delta: float) -> Transform3D:
	var error := value - target
	var step := velocity + error * rate
	var decay := exp(-rate * delta)
	# Transform хранит две Vector3 без массива на каждом кадре.
	return Transform3D(step * decay - (error + step * delta) * (rate * decay), Vector3.ZERO, Vector3.ZERO,
		target + (error + step * delta) * decay)


## Единственная запись итоговой позы FPS-камеры, после анимации и шага физики.
func _update_pov(delta: float, motor) -> void:
	if _camera == null:
		return
	_holder.rotation.y = PI + _travel.body_offset_yaw
	var st := int(motor.state)
	var pitch := _camera.rotation.x
	var down_deg := maxf(0.0, -rad_to_deg(pitch))
	var wall: bool = st == motor.S.WALLRUN
	var rolling: bool = st == motor.S.ROLL
	var roll_angle := -TAU * smoothstep(0.0, 1.0, _travel.roll_phase(motor)) if rolling else 0.0
	var sliding: bool = st == motor.S.SLIDE
	_slide_pose_weight = move_toward(_slide_pose_weight, 1.0 if sliding else 0.0,
		delta / (SLIDE_POSE_IN if sliding else SLIDE_POSE_OUT))
	# SetHipsOffset
	var target := HIPS_BACK_MAX * clampf((down_deg - 20.0) / 65.0, 0.0, 1.0) + float(HIPS_BACK_BY_STATE.get(st, 0.0))
	_hips = move_toward(_hips, target, (HIPS_BACK_MAX + 0.25) * (delta / 0.15))
	var base_eye: Vector3 = courier.get("head_base_position")
	var use_bone := _head_bone >= 0 and not wall and not rolling
	if use_bone:
		# The capsule follows the outside of the cylinder. Let the shoulders reach in,
		# not the camera, collider or player's look yaw. No offset during locomotion.
		var body_z := lerpf(-_hips, 0.045, _travel.pipe_reach)
		if st == motor.S.LEDGE_HANG:
			body_z = lerpf(body_z, 0.032, smoothstep(0.0, 0.80, motor.walls.catch_progress))
		elif st in [motor.S.LEDGE_PULLUP, motor.S.LEDGE_DESCEND]:
			var mantling: float = motor.walls.descend_pose() if st == motor.S.LEDGE_DESCEND else motor.walls.pullup_progress
			body_z = lerpf(0.032, body_z, smoothstep(0.54, 0.87, mantling))
		elif st == motor.S.LEDGE_LEAP:
			body_z = 0.032
		_mesh_root.position = _mesh_root.position.lerp(Vector3(0.0, 0.0, body_z), 1.0 - exp(-PIN_RATE * delta))
	elif not rolling:
		_pin_body(courier.to_global(base_eye) + _visual_offset, delta)
	# TdSwanNeck
	var want := Vector2.ZERO
	if down_deg > SWAN_START_DEG and not rolling:
		var t := clampf((down_deg - SWAN_START_DEG) / (SWAN_MAX_DEG - SWAN_START_DEG), 0.0, 1.0)
		want = Vector2(SWAN_FORWARD * t * cos(t * PI * 0.25), SWAN_DOWN * t * sin(t * PI * 0.25))
	var a := minf(1.0, delta / SWAN_SMOOTH)
	_swan.x += minf((want.x - _swan.x) * a, SWAN_FORWARD)
	_swan.y += minf((want.y - _swan.y) * a, SWAN_DOWN)
	var reference_pose := _reference_eye_pose() if use_bone else Transform3D(Basis.IDENTITY, base_eye)
	var floor_roll := rolling and _grounded_roll and _anim.assigned_animation == "travel/RollTuck" and _head_bone >= 0
	if floor_roll:
		var skull_y := _skeleton.get_bone_global_pose(_head_bone).origin.y
		var eye_offset := Basis(Vector3.RIGHT, roll_angle) * Vector3(0.0, 0.085, -0.185)
		reference_pose.origin.y = clampf(skull_y + eye_offset.y, 0.22, 1.72)
	var angles := reference_pose.basis.get_euler()
	if use_bone and _slide_pose_weight > 0.0:
		# В Slide кость головы уходит назад за таз. Опираемся на плавную
		# высоту глаз мотора, пока модель не выйдет из низкой позы.
		var w := smoothstep(0.0, 1.0, _slide_pose_weight)
		var slide_eye := base_eye + Vector3(0.0, -0.08, -0.10)
		reference_pose.origin = reference_pose.origin.lerp(slide_eye, w)
		angles *= 1.0 - w
	var fx: ParkourCameraFx = courier.get("camera_fx")
	if wall and fx != null:
		angles.z = fx.current_roll
	if not _view_valid:
		_view_eye = reference_pose.origin
		_view_angles = angles
		_view_eye_velocity = Vector3.ZERO
		_view_angle_velocity = Vector3.ZERO
		_view_valid = true
	else:
		var eye := _damp_track(_view_eye, _view_eye_velocity, reference_pose.origin, EYE_TRACK_RATE, delta)
		_view_eye = eye.origin
		_view_eye_velocity = eye.basis.x
		var angular := _damp_track(_view_angles, _view_angle_velocity, angles, ANGLE_TRACK_RATE, delta)
		_view_angles = angular.origin
		_view_angle_velocity = angular.basis.x
	var yaw := courier.global_rotation.y
	var view_basis := Basis.from_euler(Vector3(clampf(pitch, deg_to_rad(-89.0), deg_to_rad(85.0)),
		yaw + _view_angles.y, _view_angles.z))
	if rolling:
		view_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, roll_angle) * Basis(Vector3.UP, -yaw) * view_basis
	var mount := _camera.get_parent() as Node3D
	var eye_world := courier.to_global(_view_eye + Vector3(0.0, -_swan.y, -_swan.x)) + _visual_offset
	var visual_root := courier.global_position + _visual_offset
	if st == motor.S.LEDGE_HANG and _head_bone >= 0:
		# При повороте глаза следуют за взглядом вокруг головы, а не остаются
		# на стороне стены. Хват и капсула сохраняют свои координаты.
		var facing := _holder.global_basis.z # +Z модели смотрит к уступу.
		var look := -Basis(Vector3.UP, yaw).z
		var turn := 1.0 - smoothstep(0.10, 0.90, look.dot(facing))
		var head_world := _skeleton.to_global(_skeleton.get_bone_global_pose(_head_bone).origin)
		var turn_eye := head_world + look * (0.16 + _swan.x) + Vector3.UP * (0.10 - _swan.y)
		eye_world = eye_world.lerp(turn_eye, turn)
		_ledge_eye_from = eye_world - visual_root
		_ledge_eye_release = 0.0 if turn > 0.001 else 1.0
	elif rolling:
		_ledge_eye_release = 1.0
	elif _ledge_eye_release < 1.0:
		# На первом кадре отскока сохраняем последнюю позу глаз относительно
		# того же интерполированного корня, а затем плавно возвращаем обычную.
		eye_world = (visual_root + _ledge_eye_from).lerp(eye_world, smoothstep(0.0, 1.0, _ledge_eye_release))
		_ledge_eye_release = minf(1.0, _ledge_eye_release + delta / LEDGE_EYE_RELEASE_TIME)
	if rolling and _head_bone >= 0:
		# The roll rotates around the existing gameplay eyes. Align the animated skull
		# BEHIND them in the tumbling frame, rather than pinning in world XZ through the chest.
		# Manual mouse pitch is not a body pose. Never write to the collision root here.
		var body_roll := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, roll_angle)
		var skull_goal := eye_world + body_roll * Vector3(0.0, -0.085, 0.185)
		var skull := _skeleton.to_global(_skeleton.get_bone_global_pose(_head_bone).origin)
		var correction := _holder.global_basis.inverse() * (skull_goal - skull)
		var offset := _mesh_root.position + correction
		if floor_roll:
			offset.y = 0.0
		_mesh_root.position = offset.limit_length(.85)
	mount.global_transform = Transform3D(view_basis * _camera.basis.inverse(), eye_world)
	_camera.position = Vector3.ZERO
	var fov_target := WALL_FOV if wall else REFERENCE_FOV
	if st in [motor.S.GROUND, motor.S.AIR, motor.S.SLIDE]:
		# Keep the running perspective through takeoff without reacting to jump boost.
		fov_target += SPRINT_FOV_GAIN * float(motor.sprint_energy)
	var fov := lerpf(_camera.fov, fov_target, 1.0 - exp(-12.0 * delta))
	_camera.fov = fov_target if absf(fov - fov_target) < 0.01 else fov
	_camera.near = CityLook.near_for(_camera, NEAR_POV)


## Для стены и кувырка кость головы держится позади опорной точки камеры.
func _pin_body(base_eye_world: Vector3, delta: float) -> void:
	if _camera == null or _head_bone < 0 or courier == null:
		return
	var fwd := -courier.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var want := base_eye_world - fwd * (EYE_BACK + _hips)
	var head_w := _skeleton.global_transform * _skeleton.get_bone_global_pose(_head_bone).origin
	var d := want - head_w
	d.y = 0.0
	var local := (_mesh_root.get_parent() as Node3D).global_basis.inverse() * d
	var p := _mesh_root.position + Vector3(local.x, 0.0, local.z)
	p.y = 0.0
	var k := 1.0 - exp(-PIN_RATE * delta)
	_mesh_root.position = _mesh_root.position.lerp(p.limit_length(PIN_MAX), k)


## Клип по состоянию мотора и скорости (как в CourierPOV._update_clip).
func parkour_cue(event_name: StringName, payload: Dictionary, motor: ParkourMotor) -> void:
	if motor != null and _ready_ok:
		_travel.on_move(event_name, payload, motor)
		if event_name == &"ledge_kick_back" and _ledge_hands != null:
			_ledge_hands.begin_kick(payload.get("direction", Vector3.ZERO))


func _ground_clip(speed: float, crouched: bool) -> String:
	var moving := speed > (0.25 if _clip in ["Walk", "Jog_Fwd", "Sprint", "Crouch_Fwd"] else 0.4)
	if crouched:
		return "Crouch_Fwd" if moving else "Crouch_Idle"
	# Переход по длине шага без изменения скорости движения игрока.
	var walk_limit := WALK_MAX
	var jog_limit := JOG_MAX
	if _expedition_fixed:
		var walk := _gait("Walk")
		var jog := _gait("Jog_Fwd")
		if walk != null and not _view_clip("Jog_Fwd").is_empty():
			walk_limit = minf(WALK_MAX, float(walk.get_meta(&"cycle_distance_m")) * MAX_STRIDE_HZ)
		if jog != null and not _view_clip("Sprint").is_empty():
			jog_limit = clampf(float(jog.get_meta(&"cycle_distance_m")) * MAX_STRIDE_HZ, walk_limit + GAIT_MARGIN, JOG_MAX)
	if speed > jog_limit - (GAIT_MARGIN if _clip == "Sprint" else 0.0):
		return "Sprint"
	if speed > walk_limit - (GAIT_MARGIN if _clip in ["Jog_Fwd", "Sprint"] else 0.0):
		return "Jog_Fwd"
	return "Walk" if moving else IDLE_CLIP


func _base_clip(motor: ParkourMotor, speed: float) -> String:
	match motor.state:
		S.GROUND:
			return _ground_clip(speed, bool(courier.get("crouching")))
		S.AIR, S.DODGE:
			return "Jump_Start" if motor.body.velocity.y > 1.5 and _state_age < 0.25 else "Jump"
		S.SLIDE:
			return "pov/Slide_Start" if motor.slide_elapsed < SLIDE_ENTER_TIME else "pov/Slide"
		S.WALLRUN:
			return "pov/WallRun_L" if motor.walls.wall_side < 0 else "pov/WallRun_R"
		S.WALLCLIMB, S.LEDGE_HANG, S.LEDGE_PULLUP, S.LEDGE_DESCEND:
			return CLIMB_CLIP
		S.VAULT, S.LEDGE_LEAP:
			return "Jump_Start"
		S.ROLL:
			return "Roll"
		S.HARD_LANDING:
			return "Jump_Land"
	return IDLE_CLIP


func _update_clip(motor: ParkourMotor, delta: float = -1.0) -> void:
	if delta < 0.0:
		delta = get_process_delta_time()
	if motor.state != _state:
		_state = motor.state
		_state_age = 0.0
	_state_age += delta
	var speed := motor.hspeed()
	if show_in_first_person and motor.state == S.GROUND and _motion_sampled and courier.is_physics_processing():
		# Шаг относительно опоры. При упоре в стену и на неподвижных ногах в лифте — Idle.
		var motion := (_motion_current - _motion_previous) / get_physics_process_delta_time()
		speed = (motion - courier.get_platform_velocity()).slide(Vector3.UP).length()
	var want := _base_clip(motor, speed)
	var action := _travel.choose(courier, motor, delta, _visual_offset.y)
	var phase := _travel.phase
	var rate := _travel.rate
	if bool(courier.get("spectator_mode")) or bool(courier.get("_recovering")):
		want = IDLE_CLIP
	elif courier.has_method("is_courier_striking") and courier.call("is_courier_striking") and not _view_clip(STRIKE.CLIP).is_empty():
		want = STRIKE.CLIP
		phase = -1.0
		rate = STRIKE.RATE
	elif not action.is_empty():
		if not _view_clip(action).is_empty():
			want = action
		else:
			# Не переносим фазу отсутствующего действия на походку или прошлый клип.
			phase = -1.0
			rate = 1.0
	elif want == "pov/Slide_Start":
		phase = motor.slide_elapsed / SLIDE_ENTER_TIME
	if _view_clip(want).is_empty():
		phase = -1.0
		rate = 1.0
		if motor.state == S.GROUND:
			want = "Walk" if speed > 0.4 and not _view_clip("Walk").is_empty() else IDLE_CLIP
		else:
			want = "Jump" if not _view_clip("Jump").is_empty() else IDLE_CLIP
	if want != _clip or _driven != (phase >= 0.0):
		_play(want, phase >= 0.0)
	if _driven:
		_anim.speed_scale = 1.0
		_anim.seek(clampf(phase, 0.0, 0.99999) * _anim.current_animation_length)
	elif _gait(want) != null:
		# Общий множитель сохраняет пройденное расстояние обоих шагов в переходе.
		_anim.speed_scale = speed / GAIT_REFERENCE_SPEED
	elif want == "Walk":
		_anim.speed_scale = clampf(speed / 2.0, 0.7, 1.4)
	elif want == "Jog_Fwd":
		_anim.speed_scale = clampf(speed / 4.2, 0.8, 1.3)
	elif want == "Sprint":
		_anim.speed_scale = clampf(speed / 6.5, 0.9, 1.25)
	else:
		_anim.speed_scale = rate


func play_clip(clip_name: String) -> void:
	_play(clip_name, false)


func _play(clip_name: String, driven: bool) -> void:
	if _anim == null or clip_name.is_empty():
		return
	var variant := _view_clip(clip_name)
	if variant.is_empty():
		return
	var gait_phase := -1.0
	var previous := _gait(_clip)
	var next := _gait(clip_name)
	if previous != null and next != null and _anim.current_animation_length > 0.0:
		gait_phase = _gait_transition_phase(previous, next, _anim.current_animation_position / _anim.current_animation_length)
	var blend := BLEND_DEFAULT
	if clip_name.begins_with("Crouch") != _clip.begins_with("Crouch"):
		blend = BLEND_CROUCH
	if variant.begins_with("travel/") or variant.begins_with("pov/WallRun_Jump"):
		blend = 0.07 if variant in ["travel/Catch", "travel/Heave", "travel/Step", "travel/PipeCatch", "travel/SoftLand"] else 0.105
	if variant == "travel/Hook":
		blend = 0.045
	if clip_name == STRIKE.CLIP:
		blend = 0.075
	if show_in_first_person and clip_name in ["Jump_Start", "pov/Slide_Start", "pov/Slide", "pov/WallRun_L", "pov/WallRun_R", "travel/VaultOver", "travel/VaultOnto", "travel/VaultHigh"]:
		blend = 0.055
	if show_in_first_person and clip_name == "pov/Slide_Start" and _clip.begins_with("Crouch"):
		# Сброс нужен только после затянувшегося перехода в присед.
		_anim.stop(true)
		blend = 0.0
	_clip = clip_name
	_driven = driven
	_anim.speed_scale = 1.0
	_anim.play(variant, blend, _clip_local_rate(clip_name))
	if gait_phase >= 0.0:
		_anim.seek(gait_phase * _anim.current_animation_length)


func _gait(clip_name: String) -> Animation:
	if (not show_in_first_person and not _expedition_fixed) or clip_name not in ["Walk", "Jog_Fwd", "Sprint", "Crouch_Fwd"]:
		return null
	if not _gaits.has_animation(clip_name):
		return null
	var gait := _gaits.get_animation(clip_name)
	return gait if float(gait.get_meta(&"cycle_distance_m", 0.0)) > 0.001 else null


func _clip_local_rate(clip_name: String) -> float:
	# Фазой управляет мотор. Общие часы AnimationPlayer продолжают смешивать позы.
	if _driven:
		return 0.0
	var gait := _gait(clip_name)
	if gait != null:
		return GAIT_REFERENCE_SPEED * gait.length / float(gait.get_meta(&"cycle_distance_m"))
	return 1.0


func _gait_transition_phase(previous: Animation, next: Animation, phase: float) -> float:
	var step := fposmod(phase - float(previous.get_meta(&"touchdown_phase", 0.0)), 1.0)
	var side := 0.5 if step >= 0.5 else 0.0
	step -= side
	var old_stance := clampf(float(previous.get_meta(&"stance_fraction", 0.25)), 0.001, 0.499)
	var new_stance := clampf(float(next.get_meta(&"stance_fraction", 0.25)), 0.001, 0.499)
	if step <= old_stance:
		# В опоре выравниваем позицию стопы в метрах, а не проценты времени.
		var offset := (step - old_stance * 0.5) * float(previous.get_meta(&"cycle_distance_m"))
		step = clampf(new_stance * 0.5 + offset / float(next.get_meta(&"cycle_distance_m")), 0.0, new_stance)
	else:
		step = remap(step, old_stance, 0.5, new_stance, 0.5)
	return fposmod(float(next.get_meta(&"touchdown_phase", 0.0)) + side + step, 1.0)
