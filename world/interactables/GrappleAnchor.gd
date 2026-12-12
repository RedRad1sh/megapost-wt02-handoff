class_name GrappleAnchor
extends Node3D

@export var range := 90.0
@export var landing_offset := Vector3.ZERO
@export var quest_hint_id := ""
@export var revealed := true
@onready var _marker: MeshInstance3D = $Marker


func _ready() -> void:
	add_to_group("grapple_anchor")
	set_meta("quest_hint_id", quest_hint_id)
	_marker.visible = available()


func available() -> bool:
	return revealed or (not quest_hint_id.is_empty() and GameManager.revealed_grapple_hints.has(quest_hint_id))


func reveal(hint_id: String = "") -> void:
	if not hint_id.is_empty() and hint_id != quest_hint_id:
		return
	revealed = true
	if _marker != null:
		_marker.visible = true


func get_landing_position() -> Vector3:
	return global_position + global_transform.basis * landing_offset
