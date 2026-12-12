extends SceneTree
## Headless test for simple delivery (Task 5): ParcelData by cell, GameManager assign/deliver,
## ReceivingCell + DeliveryDropZone, source scan for removed hazard/timer/streak mechanics.
## Run: Godot --headless --path <project> --script res://tools/test_delivery.gd
## Prints "DELIVERY PASS" (exit 0) or "DELIVERY FAIL <reasons>" (exit 1).
## Классы проекта по имени не упоминаются: скрипт компилируется до автозагрузок.

const FORBIDDEN := ["HazardClass", "hazard_class", "time_limit", "streak", "trigger_failure"]
const SCAN_SKIP := ["res://.godot", "res://tools", "res://docs", "res://assets", "res://image_to_3d_refs", "res://reference_concepts"]

var _fails: Array[String] = []
var _targets: Array = []
var _status: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)


func _finish() -> void:
	if _fails.is_empty():
		print("DELIVERY PASS")
		quit(0)
	else:
		print("DELIVERY FAIL (%d) " % _fails.size(), "; ".join(_fails.slice(0, 30)))
		quit(1)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await physics_frame


func _run() -> void:
	_source_scan()
	var gm := root.get_node("GameManager")
	var Grid = load("res://world/gen/WorldGrid.gd")
	for m in ["assign_parcel", "deliver_parcel"]:
		_check(gm.has_method(m), "GameManager missing %s()" % m)
	_check(gm.has_signal("target_changed"), "GameManager missing signal target_changed")
	var cell_script = load("res://world/interactables/ReceivingCell.gd")
	var cell_scene = load("res://world/interactables/ReceivingCell.tscn")
	_check(cell_script != null and cell_scene != null, "ReceivingCell.gd/.tscn missing")
	if not _fails.is_empty():
		_finish()
		return
	if gm.get("is_dialogue_open"):
		gm.call("close_dialogue")
	gm.connect("target_changed", func(c, a): _targets.append([c, a]))
	gm.connect("status_message", func(msg): _status.append(str(msg)))

	# --- API: неверная ячейка не принимает и не штрафует, верная — принимает.
	var a := Vector3i(8, 0, -4)
	var b := Vector3i(9, 0, -4)
	var p = gm.call("assign_parcel", "T-001", a)
	_check(p != null and p.get("target_cell") == a, "assign_parcel did not set target_cell")
	_check(p != null and p.get("target_address") == Grid.address(a), "target_address != WorldGrid.address(cell)")
	_check(gm.get("active_parcel") == p, "assign_parcel did not set active_parcel")
	_check(_targets.size() == 1 and _targets[0][0] == a and _targets[0][1] == Grid.address(a), "target_changed not emitted with (cell, address)")
	var before: int = int(gm.get("deliveries_total"))
	_check(gm.call("deliver_parcel", p, b) == false, "delivery to wrong cell returned true")
	_check(gm.get("active_parcel") == p, "wrong-cell delivery cleared the active parcel")
	_check(_status.size() > 0 and _status[-1].contains(Grid.address(a)), "wrong-cell message does not name the correct address")
	_check(gm.call("deliver_parcel", p, a) == true, "delivery to correct cell returned false")
	_check(gm.get("active_parcel") == null, "correct delivery did not clear the active parcel")
	_check(int(gm.get("deliveries_total")) == before + 1, "deliveries_total not incremented")

	# --- Физика: посылка, упавшая в зону ReceivingCell.
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(40, 1, 40)
	cs.shape = shape
	floor_body.add_child(cs)
	floor_body.position = Vector3(0, -0.5, 0)
	world.add_child(floor_body)
	var streamer := Node3D.new()
	streamer.set_script(load("res://world/WorldStreamer.gd"))
	streamer.set_process(false)
	world.add_child(streamer)

	var good: Node3D = cell_scene.instantiate()
	world.add_child(good)
	good.call("configure", a)
	good.global_position = Vector3(0, 0, 0)
	var bad: Node3D = cell_scene.instantiate()
	world.add_child(bad)
	bad.call("configure", b)
	bad.global_position = Vector3(12, 0, 0)
	_check(good.has_method("get_prompt_text") and good.has_method("interact_with_courier"), "ReceivingCell missing prompt/interact")
	_check((streamer.get("protected_cells") as Dictionary).has(a), "ReceivingCell.configure did not register with WorldStreamer")
	var zone := good.find_children("*", "Area3D", true, false)
	_check(zone.size() >= 1, "ReceivingCell has no drop zone Area3D")
	var labels := good.find_children("*", "MeshInstance3D", true, false)
	var label_ok := false
	for l: MeshInstance3D in labels:
		if l.mesh is TextMesh and l.mesh.text.contains(Grid.address(a).replace("БП-", "MP-")):
			label_ok = true
	_check(label_ok, "ReceivingCell has no label with its address")
	var pallet_ok := false
	for n in good.find_children("*", "", true, false):
		if str(n.name).to_lower().contains("pallet"):
			pallet_ok = true
	_check(pallet_ok, "ReceivingCell has no pallet")
	var term_ok := false
	for n in good.find_children("*", "", true, false):
		if str(n.name).to_lower().contains("terminal"):
			term_ok = true
	_check(term_ok, "ReceivingCell has no machine terminal")
	await _frames(4)

	var p2 = gm.call("assign_parcel", "T-002", a)
	var parcel_scene := load("res://world/interactables/PhysicalParcel.tscn") as PackedScene
	var wrong_drop := parcel_scene.instantiate()
	wrong_drop.set("parcel_data", p2)
	world.add_child(wrong_drop)
	(wrong_drop as Node3D).global_position = bad.global_position + Vector3(0, 1.2, 0)
	await _frames(60)
	_check(gm.get("active_parcel") == p2, "parcel dropped in the wrong cell was accepted")
	_check(not bool(wrong_drop.get("is_delivered_settled")), "wrong-cell drop marked as settled")
	(wrong_drop as Node3D).global_position = good.global_position + Vector3(0, 1.2, 0)
	(wrong_drop as RigidBody3D).linear_velocity = Vector3.ZERO
	await _frames(60)
	_check(gm.get("active_parcel") == null, "parcel dropped in the right cell was not accepted")
	_check(bool(wrong_drop.get("is_delivered_settled")), "right-cell drop not marked as settled")
	world.queue_free()
	await _frames(2)
	_finish()


## Нет следов старых механик (опасность/таймер/серии) в рабочих скриптах и сценах.
func _source_scan() -> void:
	var files: Array[String] = []
	_collect("res://", files)
	_check(files.size() > 10, "source scan found too few files (%d)" % files.size())
	for f in files:
		var text := FileAccess.get_file_as_string(f)
		for word in FORBIDDEN:
			if text.contains(word):
				_fails.append("source scan: '%s' in %s" % [word, f])


func _collect(dir_path: String, out: Array[String]) -> void:
	for skip in SCAN_SKIP:
		if dir_path.begins_with(skip):
			return
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for f in d.get_files():
		if f.ends_with(".gd") or f.ends_with(".tscn"):
			out.append(dir_path.path_join(f))
	for sub in d.get_directories():
		_collect(dir_path.path_join(sub), out)
