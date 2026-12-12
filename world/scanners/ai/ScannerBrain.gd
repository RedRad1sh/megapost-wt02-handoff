extends Node
## Состояния сменяются только здесь, с фиксированной частотой наблюдения.
## Доступ к одному курьеру делят все сканеры. Во время паузы контакт снимается.
const EVASION := preload("res://world/scanners/ai/ScannerEvasion.gd")
const CONTACT_OWNER := &"megapost_scanner_inspector"
const THINK := 0.08
const DETECT := 40.0
const BREAK_DISTANCE := 57.0
const SHOT_RANGE := 23.5
const SCAN_SECONDS := 5.8
const LOCK_AFTER := 0.46
const WARN_SECONDS := 1.1
const FORGIVE_STOP := 0.42

var unit: Node3D
var has_sight := false
var evasion := EVASION.new()
var scan_time := 0.0
var cause := ""
var _elapsed := 0.0
var _unseen := 0.0
var _contact_time := 0.0
var _sample := Vector3.INF
var _locked := Vector3.INF
var _awake := true
var _attacked := false
var _had_inspection := false

func configure(actor: Node3D) -> void:
	unit = actor

func _exit_tree() -> void:
	_release_contact()

func _owner_for(player: Node) -> Node:
	if not player.has_meta(CONTACT_OWNER):
		return null
	var holder := player.get_meta(CONTACT_OWNER) as WeakRef
	return holder.get_ref() as Node if holder else null

func _release_contact() -> void:
	if not is_instance_valid(unit):
		return
	var player: Node = unit.get("target")
	if is_instance_valid(player) and _owner_for(player) == self:
		player.remove_meta(CONTACT_OWNER)

func _reset() -> void:
	_locked = Vector3.INF
	_unseen = 0.0
	_contact_time = 0.0
	_had_inspection = false
	_attacked = false
	scan_time = 0.0
	cause = ""
	evasion.reset()

func set_awake(on: bool) -> void:
	_awake = on
	_elapsed = 0.0
	_sample = Vector3.INF
	has_sight = false
	if not on:
		_release_contact()
		_reset()
		unit.call("set_intent", "PATROL")

func notify_attacked() -> void:
	# Вызов может прийти вне шага физики. Проверка видимости будет в step().
	if _awake and unit.get("state") != "DISCHARGE":
		_attacked = true

func _finish(result: String) -> void:
	_release_contact()
	unit.set("scan_cooldown", 120.0 if result == "cleared" else (75.0 if result == "spent" else 30.0))
	if result != "spent":
		unit.call("scanner_notice", result)
	unit.call("set_intent", "LEAVE")
	_reset()

func gaze_point() -> Vector3:
	if _locked.is_finite():
		return _locked
	return unit.call("player_aim_point") as Vector3

func _charge(aim: Vector3, reason: String) -> void:
	cause = reason
	_locked = aim
	unit.call("set_intent", "CHARGE")

func _acquire(player: Node3D, provoked: bool) -> void:
	_reset()
	player.set_meta(CONTACT_OWNER, weakref(self))
	unit.call("begin_contact")
	cause = "attack" if provoked else ""
	unit.call("set_intent", "INTERCEPT" if provoked else "OBSERVE")

func step(dt: float) -> void:
	if not _awake:
		return
	_elapsed += dt
	if _elapsed < THINK and not _attacked:
		return
	var elapsed := _elapsed
	_elapsed = 0.0
	var player: Node3D = unit.get("target")
	if not is_instance_valid(player):
		return
	var state: String = unit.get("state")
	var age: float = unit.get("state_time")
	var feet := player.global_position
	var step_delta := feet - _sample if _sample.is_finite() else Vector3.ZERO
	_sample = feet
	var warped := step_delta.length() > maxf(2.6, elapsed * 24.0)
	var aim: Vector3 = unit.call("player_aim_point")
	var start: Vector3 = unit.call("muzzle_position")
	var dist := start.distance_to(aim)
	var own := _owner_for(player)
	var available := own == null or own == self
	var provoked := _attacked
	_attacked = false
	if state == "DISCHARGE":
		if age >= 0.60:
			_finish("spent")
		return
	if state == "LEAVE" and not provoked:
		if age >= 14.0 or (age >= 1.4 and unit.global_position.distance_to(unit.get("patrol_origin")) < 3.8):
			unit.call("set_intent", "PATROL")
		return
	if state in ["PATROL", "LEAVE"]:
		has_sight = false
		if not available or warped or (not provoked and float(unit.get("scan_cooldown")) > 0.0):
			return
		if dist > (BREAK_DISTANCE if provoked else DETECT):
			return
		has_sight = unit.call("clear_view", start, aim)
		if has_sight:
			_acquire(player, provoked)
			if provoked and dist <= SHOT_RANGE:
				_charge(aim, "attack")
		return
	has_sight = dist <= BREAK_DISTANCE and bool(unit.call("clear_view", start, aim))
	_contact_time += elapsed
	_unseen = 0.0 if has_sight else _unseen + elapsed
	if not available or warped or dist > BREAK_DISTANCE or _unseen > 1.30 or _contact_time >= 29.0:
		_finish("lost")
		return
	if not has_sight:
		evasion.break_run()
		if state == "CHARGE":
			_finish("lost")
		return
	if provoked:
		cause = "attack"
	if cause == "attack" and state != "CHARGE":
		if dist <= SHOT_RANGE:
			_charge(aim, "attack")
		elif state != "INTERCEPT":
			unit.call("set_intent", "INTERCEPT")
		return
	if state == "OBSERVE":
		if age >= 1.80:
			unit.call("set_intent", "INTERCEPT")
		return
	var old_count := evasion.attempts
	evasion.sample(step_delta, feet - unit.global_position, elapsed)
	if state == "CHARGE":
		if dist > SHOT_RANGE:
			_finish("lost")
		elif cause == "escape" and evasion.calm >= FORGIVE_STOP:
			_locked = Vector3.INF
			cause = ""
			evasion.reset()
			unit.call("set_intent", "INTERCEPT")
			unit.call("feedback", "Сканер • Остановка принята. Продолжаю осмотр.")
		elif age < LOCK_AFTER:
			_locked = aim
		elif age >= WARN_SECONDS and _locked.is_finite():
			unit.call("set_intent", "DISCHARGE")
			unit.call("fire_locked_shot", _locked)
		return
	if evasion.is_persistent() and dist <= SHOT_RANGE:
		_charge(aim, "escape")
		return
	if evasion.attempts > old_count:
		unit.call("set_intent", "WARNING")
		unit.call("warn_escape", evasion.attempts)
		return
	if state == "WARNING":
		if age >= 1.2:
			unit.call("set_intent", "INTERCEPT")
		return
	if state == "INTERCEPT":
		if bool(unit.call("at_scan_station")) and not evasion.running:
			unit.call("set_intent", "SCAN")
			if not _had_inspection:
				unit.call("scanner_notice", "scanning")
				_had_inspection = true
		elif age > 16.0:
			_finish("lost")
		return
	if state == "SCAN":
		if dist > 13.0:
			unit.call("set_intent", "INTERCEPT")
		elif not evasion.running:
			scan_time += elapsed
			if scan_time >= SCAN_SECONDS:
				_finish("cleared")
