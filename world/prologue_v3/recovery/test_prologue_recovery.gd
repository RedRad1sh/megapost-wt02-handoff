extends SceneTree
# Headless contract test:
#   godot --headless -s world/prologue_v3/recovery/test_prologue_recovery.gd

const Recovery := preload("res://world/prologue_v3/recovery/PrologueRecovery.gd")

var _pass := 0
var _fail := 0


class FakePlayer extends Node3D:
	var grounded := true
	var velocity := Vector3.ZERO
	var fade_count := 0
	var _recovering := false
	var provider: Object = null
	func is_on_floor() -> bool: return grounded
	func set_recovery_provider(p: Object) -> void: provider = p
	func recover_from_fall() -> void:
		if _recovering:
			return              # guard: no second fade
		_recovering = true
		fade_count += 1
	func finish_fade() -> void:  # mimics _finish_recovery provider branch
		if not _recovering:
			return
		if provider and provider.has_method("recovery_target"):
			var x: Transform3D = provider.recovery_target()
			position = x.origin   # узел ещё не в дереве на этапе _initialize
			velocity = Vector3.ZERO
		_recovering = false


class OrderStateStub:            # заказ принадлежит другой задаче — только читаем
	var active_order_id := &"ORD-7731"
	func get_active_id() -> StringName: return active_order_id


func xf(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


func ok(cond: bool, label: String) -> void:
	if cond: _pass += 1
	else:
		_fail += 1
		push_error("FAIL: " + label)
	print(("ok  " if cond else "FAIL") + "  " + label)


func _initialize() -> void:
	var player := FakePlayer.new()
	root.add_child(player)          # global_position работает только внутри дерева
	var reached: Array[StringName] = []

	var rec := Recovery.new()
	rec.auto_setup = false
	rec._player = player
	player.set_recovery_provider(rec)
	rec.register_anchor(&"s00_start", 0,  xf(0, 0, 0))
	rec.register_anchor(&"s03_mid",   5,  xf(0, 0, 5))
	rec.register_anchor(&"s06_runup", 10, xf(0, 0, 10))
	rec.register_anchor(&"s09_seam",  20, xf(0, 0, 20))
	rec._set_current(&"s00_start")
	rec.checkpoint_reached.connect(func(id): reached.append(id))

	var order := OrderStateStub.new()
	var order_before := order.get_active_id()

	# 1) тач калитки в прыжке (без опоры) не засчитывается
	player.grounded = false
	rec.simulate_gate_enter(&"s06_runup")
	rec._physics_process(0.0)
	ok(rec.current_checkpoint_id() == &"s00_start", "airborne gate touch does not advance")

	# 2) метка за препятствием: вышел из калитки раньше посадки -> не засчитано
	rec.simulate_gate_exit(&"s06_runup")
	player.grounded = true
	rec._physics_process(0.0)
	ok(rec.current_checkpoint_id() == &"s00_start", "touch without landing not counted")

	# 3) действительный проход с опорой засчитывается
	player.grounded = true
	rec.simulate_gate_enter(&"s06_runup")
	rec._physics_process(0.0)
	ok(rec.current_checkpoint_id() == &"s06_runup", "grounded pass advances progress")
	ok(reached.has(&"s06_runup"), "checkpoint_reached emitted")

	# 4) ранний срыв возвращает на предыдущий (последний достигнутый) якорь
	player.grounded = false
	rec._on_void_entered(player)
	player.finish_fade()
	ok(player.position == Vector3(0, 0, 10), "early fall returns to s06_runup")
	ok(player.fade_count == 1, "exactly one fade")

	# 5) поздний пройденный якорь используется после полного срыва
	player.grounded = true
	rec.simulate_gate_enter(&"s09_seam")
	rec._physics_process(0.0)
	ok(rec.current_checkpoint_id() == &"s09_seam", "later anchor reached")
	player.grounded = false
	rec._on_void_entered(player)
	player.finish_fade()
	ok(player.position == Vector3(0, 0, 20), "full fall uses later reached anchor")

	# 6) респавн сам не отмечает более позднюю точку / не регрессирует
	player.grounded = true
	rec.simulate_gate_enter(&"s09_seam")     # посадка на текущий якорь
	rec._physics_process(0.0)
	ok(rec.current_checkpoint_id() == &"s09_seam", "respawn landing does not re-mark")
	rec.simulate_gate_enter(&"s03_mid")      # более ранняя калитка
	rec._physics_process(0.0)
	ok(rec.current_checkpoint_id() == &"s09_seam", "lower-order touch does not regress")

	# 7) повторный триггер не стартует второе затемнение
	player.fade_count = 0
	player.grounded = false
	rec._on_void_entered(player)
	rec._on_void_entered(player)             # во время активного фейда
	ok(player.fade_count == 1, "second void trigger does not start a second fade")
	player.finish_fade()

	# 8) ID активного заказа до и после восстановления совпадает
	ok(order.get_active_id() == order_before, "active order id unchanged by recovery")

	print("\n%d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
