extends SceneTree
# Запуск: godot --headless -s res://world/prologue_v3/receiver/test_intake.gd
# Проверяет контракт заказа и детерминированную позу. Рендер не нужен.

const IntakeVisual := preload("res://world/prologue_v3/receiver/intake_visual.gd")
const Adapter := preload("res://world/prologue_v3/receiver/prologue_order_adapter.gd")
const Stub := preload("res://world/prologue_v3/receiver/prologue_order_stub.gd")

var _fail := 0


func _ok(cond: bool, msg: String) -> void:
	if cond:
		print("  ok  ", msg)
	else:
		_fail += 1
		printerr("  FAIL ", msg)


func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_t_pose()
	_t_visual()
	_t_contract()
	_t_resume()
	if _fail == 0:
		print("ALL PASS")
	else:
		printerr(_fail, " FAILED")
	quit(1 if _fail > 0 else 0)


# 1. Детерминированная поза: одно и то же t => одна и та же поза; после 8 с нет коробки.
func _t_pose() -> void:
	print("[pose]")
	var a := IntakeVisual.compute_pose(4.0)
	var b := IntakeVisual.compute_pose(4.0)
	_ok(a == b, "compute_pose детерминирована при t=4.0")
	_ok(IntakeVisual.compute_pose(0.5)["phase"] == "settle", "0.5s -> settle")
	_ok(IntakeVisual.compute_pose(2.0)["phase"] == "tab", "2.0s -> tab")
	_ok(IntakeVisual.compute_pose(4.0)["phase"] == "tape", "4.0s -> tape")
	_ok(IntakeVisual.compute_pose(6.0)["phase"] == "pull", "6.0s -> pull")
	_ok(IntakeVisual.compute_pose(7.9)["box_visible"] == true, "7.9s коробка видна")
	_ok(IntakeVisual.compute_pose(8.1)["box_visible"] == false, "8.1s коробки снаружи нет")
	_ok(IntakeVisual.compute_pose(9.0)["glue_visible"] == true, "9.0s полоска клея есть")
	_ok(IntakeVisual.compute_pose(10.0)["glue_alpha"] <= 0.001, "10.0s клей исчез")
	# вид сбоку не выдаёт подмену: box_scale меняется только в фазе pull (внутри горловины)
	_ok(IntakeVisual.compute_pose(4.9)["box_scale"] == Vector3.ONE, "<5s форма не подменена")


# 2. Контракт лотка: неверный заказ и повторное E не создают коробку.
func _t_contract() -> void:
	print("[contract]")
	# неверный заказ
	var bad := Stub.new(); bad.order_valid = false; bad.start_state = "ready"
	bad._ready()
	var ad_bad := Adapter.new(); ad_bad.use_autoload = false
	ad_bad._cached = bad
	_ok(ad_bad.place_at_receiver(&"6-B") == false, "неверный заказ -> коробки нет")
	_ok(String(ad_bad.snapshot()["state"]) == "ready", "состояние осталось ready")

	# верный заказ, повторное E
	var good := Stub.new(); good._ready()
	var ad := Adapter.new(); ad.use_autoload = false; ad._cached = good
	_ok(ad.place_at_receiver(&"6-B") == true, "первое E -> приёмка началась")
	var e0 := float(ad.snapshot()["intake_elapsed_s"])
	good.tick(2.0)
	_ok(ad.place_at_receiver(&"6-B") == false, "повторное E -> второй коробки нет")
	_ok(abs(float(ad.snapshot()["intake_elapsed_s"]) - 2.0) < 1e-5, "повторное E не сбросило время")
	if e0 != 0.0:
		_fail += 1
		printerr("  FAIL стартовое время intake не 0")

	# неверный id приёмника
	var g2 := Stub.new(); g2._ready()
	var ad2 := Adapter.new(); ad2.use_autoload = false; ad2._cached = g2
	_ok(ad2.place_at_receiver(&"9-Z") == false, "чужой id -> коробки нет")

	for n in [ad_bad,bad,ad,good,ad2,g2]: n.free()

# 3. Уход/возврат на 2, 5, 9 с восстанавливают нужную фазу (тик — на контроллере).
func _t_resume() -> void:
	print("[resume]")
	for probe in [2.0, 5.0, 9.0]:
		var o := Stub.new(); o._ready()
		var ad := Adapter.new(); ad.use_autoload = false; ad._cached = o
		ad.place_at_receiver(&"6-B")
		# контроллер тикает, пока приёмник "выгружен"
		_tick_to(ad, probe)
		var t := float(ad.snapshot()["intake_elapsed_s"])
		# возврат в комнату: поза берётся только из snapshot(), без рестарта Tween
		var pose := IntakeVisual.compute_pose(t)
		var want := _phase_at(probe)
		_ok(pose["phase"] == want, "возврат на %.0fs -> фаза %s" % [probe, want])
		ad.free()
		o.free()
	# после done время не растёт
	var od := Stub.new(); od._ready()
	var add := Adapter.new(); add.use_autoload = false; add._cached = od
	add.place_at_receiver(&"6-B")
	_tick_to(add, 12.0)
	_ok(String(add.snapshot()["state"]) == "done", "после 10s -> done")
	_ok(float(add.snapshot()["intake_elapsed_s"]) <= 10.0 + 1e-5, "elapsed не больше 10s")

	add.free()
	od.free()

func _tick_to(ad: Adapter, target: float) -> void:
	# фиксированный шаг, как у контроллера уровня
	var step := 1.0 / 60.0
	var acc := 0.0
	while acc < target:
		ad.tick(step)
		acc += step


func _phase_at(t: float) -> String:
	return String(IntakeVisual.compute_pose(t)["phase"])


func _t_visual() -> void:
	var scene := load("res://world/prologue_v3/receiver/receiver_6b.tscn") as PackedScene
	var receiver := scene.instantiate()
	root.add_child(receiver)
	var visual := receiver.get_node("Visual") as IntakeVisual
	_ok(not visual._box.visible and visual._strands[0].visible, "в пустой горловине видны жгуты")
	var valid := true
	var closed: PackedVector3Array
	var folded: PackedVector3Array
	for i in 601:
		var t := float(i)/60.0
		var pose := IntakeVisual.compute_pose(t)
		visual._apply(pose,t)
		for chain in visual._cords:
			for link in chain:
				valid = valid and link.transform.is_finite() and link.transform.basis.determinant()>0
		if i==0: closed = visual._box.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		if i==390: folded = visual._box.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_ok(valid, "601 поза без вырожденных звеньев")
	_ok(closed.size()>0 and folded.size()==closed.size() and closed!=folded,"дальний край сминается отдельно")
	_ok(not visual._box.visible and not visual._tape.visible and visual._cords[0][0].visible,"горловина после сдачи")
	receiver.free()
