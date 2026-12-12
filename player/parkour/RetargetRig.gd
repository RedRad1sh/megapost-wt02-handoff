class_name RetargetRig
extends RefCounted
## RetargetRig — перенос позы со скелета-источника (UE-манекен UAL2) на скелет персонажа
## (Mixamo), у которых разные rest-позы и разные имена костей.
##
## Зачем свой код: встроенный RetargetModifier3D в 4.7.2 позу на наш скелет не переносит
## (проверено минимальной сценой — поворот кости источника не меняет цель вообще).
##
## Как переносим: для каждой пары костей (источник → цель) считаем ДЕЛЬТУ поворота
## относительно rest источника и накладываем её на rest цели. Длины костей и пропорции
## персонажа остаются его собственными, поэтому перенос не «растягивает» тело.

## Пары «кость профиля → (кость персонажа, кость UAL2)».
var pairs: Array = []
var root_offset: Vector3 = Vector3.ZERO

var src: Skeleton3D
var dst: Skeleton3D
var _src_idx: Array[int] = []
var _dst_idx: Array[int] = []
var _src_rest_inv: Array[Quaternion] = []


## Привязка по картам имён: profile_name -> bone_name.
static func bind(source: Skeleton3D, target: Skeleton3D,
		source_map: Dictionary, target_map: Dictionary) -> RetargetRig:
	var rig := RetargetRig.new()
	rig.src = source
	rig.dst = target
	for profile_name in target_map.keys():
		if not source_map.has(profile_name):
			continue
		var s: int = source.find_bone(source_map[profile_name])
		var d: int = target.find_bone(target_map[profile_name])
		if s < 0 or d < 0:
			continue
		rig._src_idx.append(s)
		rig._dst_idx.append(d)
		# Обратный rest источника: дельта = rest_src⁻¹ * pose_src
		rig._src_rest_inv.append(source.get_bone_rest(s).basis.get_rotation_quaternion().inverse())
	return rig


func is_valid() -> bool:
	return is_instance_valid(src) and is_instance_valid(dst) and _src_idx.size() >= 8


func bone_count() -> int:
	return _src_idx.size()


## Один кадр переноса: читаем позу источника, пишем в цель.
func apply() -> void:
	if not is_valid():
		return
	for i in range(_src_idx.size()):
		var s: int = _src_idx[i]
		var d: int = _dst_idx[i]
		var pose_q: Quaternion = src.get_bone_pose_rotation(s)
		# Дельта относительно rest источника: где кость сейчас, а не где она родилась.
		var delta: Quaternion = _src_rest_inv[i] * pose_q
		var dst_rest_q: Quaternion = dst.get_bone_rest(d).basis.get_rotation_quaternion()
		dst.set_bone_pose_rotation(d, (dst_rest_q * delta).normalized())
	dst.force_update_all_bone_transforms()


## Сбросить цель в rest-позу (когда анимации нет).
func reset() -> void:
	if not is_instance_valid(dst):
		return
	for d in _dst_idx:
		dst.reset_bone_pose(d)
	dst.force_update_all_bone_transforms()
