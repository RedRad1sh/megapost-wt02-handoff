class_name PrologueRecovery
extends Node

## Opt-in recovery for the "За стенкой" prologue (V3).
## A full fall (VoidLimit) is sent back to the last *reached* RecoveryAnchor
## instead of WorldStreamer.nearest_safe_node(). It does NOT replace the
## standard recover_from_fall() fade, and it never touches the courier order.

signal checkpoint_reached(id: StringName)

@export var player_path: NodePath
@export var void_limit_path: NodePath
@export var anchors_group: StringName = &"prologue_recovery_anchor"
@export var start_anchor_id: StringName = &"s00_start"
@export var auto_setup: bool = true

var _player: Node3D = null
var _void_limit: Area3D = null

# ordered anchor records: { "id": StringName, "order": int, "xform": Transform3D }
var _anchors: Array[Dictionary] = []
var _by_id: Dictionary = {}

var _current_id: StringName = &""
var _current_xform: Transform3D = Transform3D.IDENTITY

var _pending: Dictionary = {}     # id -> true : gate touched, support not yet confirmed
var _confirmed: Dictionary = {}   # id -> true : real pass + support confirmed


func _ready() -> void:
	if not auto_setup:
		return
	if player_path != NodePath():
		_player = get_node_or_null(player_path)
	if void_limit_path != NodePath():
		_void_limit = get_node_or_null(void_limit_path)
	_collect_anchors()
	_select_start()
	_bind_player()
	_bind_void_limit()


func _physics_process(_delta: float) -> void:
	# A gate hit becomes a checkpoint only once the courier actually stands.
	if _pending.is_empty():
		return
	if not _player_supported():
		return
	for id in _pending.keys():
		_confirm(id)
	_pending.clear()


# --- provider API (read by PlayerCourier._finish_recovery) --------------------

func recovery_target() -> Transform3D:
	return _current_xform


func current_checkpoint_id() -> StringName:
	return _current_id


# --- loader hook: called AFTER collision is ready -----------------------------

func restore_checkpoint(id: StringName, teleport: bool = true) -> bool:
	if not _by_id.has(id):
		return false
	_confirmed[id] = true
	_set_current(id)
	if teleport and _player:
		_player.global_transform = _current_xform
		if "velocity" in _player:
			_player.velocity = Vector3.ZERO
	return true


# --- setup --------------------------------------------------------------------

## Programmatic quarters use local walkable volumes instead of Area3D markers.
func bind_courier(actor: CharacterBody3D) -> void:
	_player = actor
	_bind_player()


func confirm_support(id: StringName) -> void:
	if _player_supported():
		_confirm(id)


func register_anchor(id: StringName, order: int, xform: Transform3D) -> void:
	var rec := {"id": id, "order": order, "xform": xform}
	_by_id[id] = rec
	_anchors.append(rec)
	_anchors.sort_custom(func(a, b): return a["order"] < b["order"])


func _collect_anchors() -> void:
	for n in get_tree().get_nodes_in_group(anchors_group):
		if n is Node3D and n.has_meta("id"):
			var id := StringName(n.get_meta("id"))
			register_anchor(id, int(n.get_meta("order", 0)), _safe_xform(n))
			var gate := _find_gate(n)
			if gate:
				gate.body_entered.connect(_on_gate_entered.bind(id))
				gate.body_exited.connect(_on_gate_exited.bind(id))


func _find_gate(marker: Node) -> Area3D:
	for c in marker.get_children():
		if c is Area3D:
			return c
	return null


func _select_start() -> void:
	if _by_id.has(start_anchor_id):
		_set_current(start_anchor_id)
	elif not _anchors.is_empty():
		_set_current(_anchors[0]["id"])


func _bind_player() -> void:
	if _player and _player.has_method("set_recovery_provider"):
		_player.set_recovery_provider(self)


func _bind_void_limit() -> void:
	if _void_limit and not _void_limit.body_entered.is_connected(_on_void_entered):
		_void_limit.body_entered.connect(_on_void_entered)


# --- events -------------------------------------------------------------------

func _on_void_entered(body: Node) -> void:
	if _player != null and body != _player:
		return
	# Standard fade + standard cleanup; re-entry is guarded by _recovering.
	if _player and _player.has_method("recover_from_fall"):
		_player.recover_from_fall()


func _on_gate_entered(body: Node, id: StringName) -> void:
	if _player != null and body != _player:
		return
	if _confirmed.has(id):
		return
	_pending[id] = true


func _on_gate_exited(body: Node, id: StringName) -> void:
	if _player != null and body != _player:
		return
	# Left the gate before touching down -> not a real pass.
	_pending.erase(id)


# --- core ---------------------------------------------------------------------

func _confirm(id: StringName) -> void:
	if _confirmed.has(id):
		return
	var rec = _by_id.get(id)
	if rec == null:
		return
	_confirmed[id] = true
	var cur = _by_id.get(_current_id)
	# Advance forward only: never regress, and a respawn (which lands on the
	# current anchor) can never mark a later point.
	if cur != null and rec["order"] <= cur["order"]:
		return
	_set_current(id)
	checkpoint_reached.emit(id)


func _set_current(id: StringName) -> void:
	var rec = _by_id.get(id)
	if rec == null:
		return
	_current_id = id
	_current_xform = rec["xform"]


func _safe_xform(marker: Node3D) -> Transform3D:
	# Upright, yaw-only orientation at the marker position.
	var yaw := marker.global_rotation.y
	return Transform3D(Basis(Vector3.UP, yaw), marker.global_position)


func _player_supported() -> bool:
	if _player == null:
		return false
	if _player.has_method("is_on_floor"):
		return _player.is_on_floor()
	return true


# --- test hooks (also usable from custom gate scripts) ------------------------

func simulate_gate_enter(id: StringName) -> void:
	_on_gate_entered(_player, id)


func simulate_gate_exit(id: StringName) -> void:
	_on_gate_exited(_player, id)
