class_name UniqueHorizonLOD
extends RefCounted

const _Skyline := preload("res://world/gen/PostalSkyline.gd")
const _Grid := preload("res://world/gen/WorldGrid.gd")


static func build(parent: Node3D, showcase: bool = false, playable_space: Array[Rect2] = [], clearance_radius: float = 0.0) -> Dictionary:
	return _Skyline.build(parent, _Grid.WORLD_SEED, showcase, playable_space, clearance_radius)


class HorizonJob extends RefCounted:
	var _parent: Node3D
	var _showcase: bool
	var _playable_space: Array[Rect2]
	var _clearance_radius: float
	var _done := false
	var stream: Node3D

	func _init(parent: Node3D, showcase: bool = false, playable_space: Array[Rect2] = [], clearance_radius: float = 0.0) -> void:
		_parent = parent
		_showcase = showcase
		_playable_space = playable_space
		_clearance_radius = clearance_radius

	func step(_deadline: int) -> bool:
		if _done:
			return true
		var result := UniqueHorizonLOD.build(_parent, _showcase, _playable_space, _clearance_radius)
		stream = result.get("stream") as Node3D
		_done = true
		return true
