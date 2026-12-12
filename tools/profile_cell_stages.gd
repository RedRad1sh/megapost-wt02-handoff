extends SceneTree
## Сравнимые замеры генерации и commit на одних ячейках, без ограничения FPS.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var builder = load("res://world/gen/CellBuilder.gd")
	var grid = load("res://world/gen/WorldGrid.gd")
	var batch_script = load("res://core/WorldBatch.gd")
	var holder := Node3D.new()
	root.add_child(holder)
	for repeat in 6:
		for cell: Vector3i in [Vector3i.ZERO, Vector3i(-4, 0, -4), Vector3i(1, 0, 1), Vector3i(0, 0, -12)]:
			var node := Node3D.new()
			holder.add_child(node)
			var batch = batch_script.new()
			batch.batch_detail = true
			var ladders: Array = []
			var elevators: Array = []
			var start := Time.get_ticks_usec()
			if grid.is_backbone(cell):
				builder._build_backbone(node, batch, cell, ladders, elevators)
			else:
				builder._build_local(node, batch, cell, ladders)
			var generated := Time.get_ticks_usec()
			var boxes := 0
			for list in batch._boxes.values():
				boxes += list.size()
			var stats: Dictionary = batch.commit(node)
			var committed := Time.get_ticks_usec()
			print("CELL STAGES repeat=%d cell=%s generate_ms=%.3f commit_ms=%.3f boxes=%d shapes=%d instances=%d" % [repeat, cell, (generated - start) / 1000.0, (committed - generated) / 1000.0, boxes, stats.shapes, stats.instances])
			node.queue_free()
			await process_frame
			await physics_frame
	holder.queue_free()
	await process_frame
	await physics_frame
	quit(0)
