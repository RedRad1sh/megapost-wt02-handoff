extends SceneTree
## Фактические коробки нескольких детерминированных ячеек для офлайн-поиска наложений.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var builder = load("res://world/gen/CellBuilder.gd")
	var grid = load("res://world/gen/WorldGrid.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	var cases: Array[Vector3i] = [Vector3i.ZERO, Vector3i(1,0,1), Vector3i(-4,0,-4), Vector3i(0,0,-12), Vector3i(4,0,4), Vector3i(-4,3,-4), Vector3i(8,0,8), Vector3i(1,1,1)]
	var report: Array = []
	for cell: Vector3i in cases:
		var node := Node3D.new()
		root.add_child(node)
		var batch = batch_script.new()
		var ladders: Array = []
		var elevators: Array = []
		if grid.is_backbone(cell):
			builder._build_backbone(node, batch, cell, ladders, elevators)
		else:
			builder._build_local(node, batch, cell, ladders)
		var boxes: Array = []
		var shape_keys := {}
		for item: Array in batch._shapes:
			shape_keys[var_to_str(item)] = true
		var m := 0
		for material: Material in batch._boxes:
			var details := ""
			if material is BaseMaterial3D:
				var base := material as BaseMaterial3D
				details = base.albedo_texture.resource_path if base.albedo_texture != null else "flat:" + str(base.albedo_color)
			for item: Array in batch._boxes[material]:
				var xf: Transform3D = item[0]
				var size: Vector3 = item[1]
				boxes.append({"c": [xf.origin.x, xf.origin.y, xf.origin.z], "s": [size.x,size.y,size.z], "b": [xf.basis.x.x,xf.basis.x.y,xf.basis.x.z,xf.basis.y.x,xf.basis.y.y,xf.basis.y.z,xf.basis.z.x,xf.basis.z.y,xf.basis.z.z], "mat":m,"material":details,"collision":shape_keys.has(var_to_str(item))})
			m += 1
		report.append({"cell": [cell.x,cell.y,cell.z],"district":grid.district(cell),"boxes":boxes,"shapes":batch._shapes.size(),"model_groups":batch._instances.size()})
		print("GEOMETRY AUDIT CELL ", cell, " district=", grid.district(cell), " boxes=", boxes.size(), " shapes=",batch._shapes.size(), " model_groups=",batch._instances.size())
		node.queue_free()
		await process_frame
		await physics_frame
	var path := "user://geometry_box_audit.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or report.size() != cases.size():
		printerr("GEOMETRY AUDIT FAIL: incomplete output")
		quit(1)
		return
	file.store_string(JSON.stringify(report))
	file.close()
	print("GEOMETRY AUDIT DATA ", ProjectSettings.globalize_path(path))
	print("GEOMETRY AUDIT PASS: ", report.size(), " cells")
	quit(0)
