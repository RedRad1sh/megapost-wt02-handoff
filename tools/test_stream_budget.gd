extends SceneTree
## Детерминированная проверка планировщика; цена работы задаётся тестовым исполнителем.

var Streamer: GDScript
var TimedStreamer: GDScript
const Grid := preload("res://world/gen/WorldGrid.gd")
var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Streamer = load("res://world/WorldStreamer.gd")
	TimedStreamer = load("res://tools/stream_budget_executor.gd")
	var queues = Streamer.new()
	queues.protected_cells[Vector3i.ZERO] = true
	var destination := Vector3i(-80, 0, 80)
	queues.register_receiving_cell(destination)
	for i in 24:
		queues._center = Vector3i(i * 20, 0, 0)
		queues._refresh_queues()
		var wanted: Dictionary = queues._wanted_cells(queues._center, queues.H_RADIUS, queues.V_RADIUS)
		check(queues._queue.size() <= wanted.size(), "queue accumulates abandoned regions at step %d" % i)
		check(queues._queue.has(destination), "protected destination disappeared")
		for cell in queues._queue:
			check(wanted.has(cell), "obsolete queued cell %s" % cell)
		check(queues._queue.has(Grid.snap_backbone(queues._center)), "current support missing")
	queues.free()

	for mode in [true, false]:
		for stage in ["wall", "macro"]:
			var s = TimedStreamer.new()
			root.add_child(s)
			s.set_process(false)
			s.low_graphics = mode
			s.stream_ready = true
			s.player = Node3D.new()
			s.add_child(s.player)
			s._queue.assign([Vector3i.ZERO, Vector3i(1, 0, 0)])
			if stage == "wall":
				s._wall_queue.append([s])
			else:
				s._macro_queue.append(Vector3i.ZERO)
			s._process(0.016)
			check(s.built_cells.size() <= 1, "second cell ran after budget in low=%s" % mode)
			if stage == "wall":
				check(s.walls_built == 0, "wall ran after cell exhausted budget in low=%s" % mode)
			else:
				check(s.macros_built >= 1, "macro did not get its reserved structural slice in low=%s" % mode)
			check(s._queue_work_ms >= 15.0, "exhausted-frame timing not recorded")
			s.free()
	if failures.is_empty():
		print("STREAM BUDGET PASS")
		quit(0)
	else:
		print("STREAM BUDGET FAIL count=%d: %s" % [failures.size(), "; ".join(failures.slice(0, 8))])
		quit(1)

