extends SceneTree

var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _cell(detail: bool, micro: bool) -> Dictionary:
	var builder = load("res://world/gen/CellBuilder.gd")
	var host := Node3D.new()
	root.add_child(host)
	var result: Dictionary = builder.build_cell(host, Vector3i(1, 0, 1), detail, {}, micro)
	var collisions: Array = []
	for body in (result["node"] as Node).find_children("*", "CollisionShape3D", true, false):
		collisions.append([body.transform, body.shape.get_class(), body.shape.size if body.shape is BoxShape3D else null])
	var stats: Dictionary = result["stats"]
	host.free()
	return {"boxes": stats["boxes"], "collisions": collisions}


func _run() -> void:
	var coarse := _cell(false, false)
	var readable := _cell(true, false)
	var full := _cell(true, true)
	_check(int(coarse["boxes"]) == 402, "coarse fixture changed; recheck the residential scene")
	_check(int(readable["boxes"]) > int(coarse["boxes"]) and int(readable["boxes"]) < int(full["boxes"]), "readable galleries are not between coarse and full")
	_check(readable["collisions"] == full["collisions"], "readable LOD moved or resized collision geometry")
	var kit = load("res://world/gen/FacadeDetailKit.gd")
	for variant in 4:
		var batch = load("res://core/WorldBatch.gd").new()
		batch.micro_detail = false
		var window: Dictionary = kit.window(batch, Vector3.ZERO, Vector3.BACK, 2.0, 2.4, variant)
		var boxes := 0
		for group: Array in batch._boxes.values():
			boxes += group.size()
		_check(boxes >= 8 and boxes < 20, "readable window lost its frame/mullions or kept full microgeometry: variant=%d boxes=%d" % [variant, boxes])
		_check(bool(window["has_glazing"]) == (variant != 2), "readable window changed glazing semantics for variant %d" % variant)
	print("READABLE DETAIL LOD COUNTS coarse=%d readable=%d full=%d" % [coarse["boxes"], readable["boxes"], full["boxes"]])
	print("READABLE DETAIL LOD PASS" if failures.is_empty() else "READABLE DETAIL LOD FAIL: " + "; ".join(failures))
	quit(0 if failures.is_empty() else 1)
