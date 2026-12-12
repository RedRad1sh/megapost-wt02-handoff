extends SceneTree
## Run with or without --headless; checks scene readiness, not texture residency on the GPU.
const Grid := preload("res://world/gen/WorldGrid.gd")
const DT := 1.0 / 60.0
var failures: Array[String] = []
var Streamer: GDScript

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, reason: String) -> void:
	if not ok:
		failures.append(reason)

func test_policy() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var s = Streamer.new()
	s.player = CharacterBody3D.new()
	host.add_child(s.player)
	s._cells_root = host
	var a := Vector3i(1, 0, 1)
	var b := Vector3i(-1, 0, 1)
	s.player.position = Vector3(0, 1, 24)
	s._center = s.cell_for_position(s.player.position)
	s._look_ahead = Vector3.RIGHT * 17.4
	s._queue.assign([b, a])
	s._prioritize_cells()
	check(s._queue[0] == a, "same-distance cells ignore direction of travel")
	check(not s._advance_cell(a, Time.get_ticks_usec()), "zero-deadline job finished unexpectedly")
	var early: Dictionary = s.built_cells[a]
	var partial: Node3D = early["node"]
	check(is_instance_valid(partial) and not early.get("complete", true), "no temporary cell root")
	s._look_ahead = Vector3.LEFT * 17.4
	s._prioritize_cells()
	check(s._queue[0] == a and is_instance_valid(partial), "turning abandoned the in-flight job")
	s._center = Vector3i(20, 0, 20)
	s._refresh_queues()
	check(not s.built_cells.has(a) and not is_instance_valid(partial), "cancel left a stale root or registry entry")
	s._look_ahead = Vector3.ZERO
	s.low_graphics = false
	s.player.position = Vector3(-120, -24, 24)
	var wall := Node3D.new()
	host.add_child(wall)
	wall.position.y = -24
	check(not s._cell_micro_detail(a), "high profile kept far lower-tier cell at full detail")
	check(not s._macro_micro_detail(Vector3i.ZERO), "high profile kept far lower-tier macro at full detail")
	check(not s._wall_micro_detail(wall, Vector2(72, 48)), "high profile kept far lower-tier wall at full detail")
	s._ensure_cell(a)
	var far_stats: Dictionary = s.built_cells[a]["stats"]
	s.built_cells[a]["node"].free()
	s.built_cells.erase(a)
	s.player.position = Vector3(24, -20, 24)
	check(s._cell_micro_detail(a), "near lower-tier cell lost detail")
	check(s._wall_micro_detail(wall, Vector2(72, 48)), "near lower-tier wall lost detail")
	s._ensure_cell(a)
	var near_stats: Dictionary = s.built_cells[a]["stats"]
	check(far_stats["boxes"] < near_stats["boxes"] and far_stats["shapes"] == near_stats["shapes"], "distance LOD did not reduce meshes while preserving shapes")
	s.player.position.y = 10.0
	check(s._cell_micro_detail(b), "above the lower tiers high profile changed")
	print("SPRINT LOD boxes_far=%d boxes_near=%d shapes=%d/%d" % [far_stats["boxes"], near_stats["boxes"], far_stats["shapes"], near_stats["shapes"]])
	s.free()
	host.free()

func run() -> void:
	Streamer = load("res://world/WorldStreamer.gd")
	if Streamer == null or not Streamer.can_instantiate():
		printerr("SPRINT FAIL WorldStreamer does not compile")
		quit(1)
		return
	test_policy()
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var s := game.get_node("WorldStreamer")
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var spawn_deadline := Time.get_ticks_msec() + 15000
	while not s.stream_ready and Time.get_ticks_msec() < spawn_deadline:
		await process_frame
		# --fixed-fps can execute idle headless frames much faster than disk I/O.
		OS.delay_msec(1)
	if not s.stream_ready:
		printerr("SPRINT FAIL spawn timed out")
		quit(1)
		return
	courier.set_physics_process(false)
	var speed: float = courier.SPRINT_SPEED
	var gaps := 0
	var missing_owner := 0
	var first_macro := 0 if s.built_macros.has(Vector3i.ZERO) else -1
	var first_macro_cells: int = s._queue.size() if first_macro >= 0 else 0
	var first_corridor_detail := -1
	var lowest := INF
	var slow: Array[float] = []
	var start := courier.global_position
	for i in 1200:
		courier.velocity = Vector3.FORWARD * speed
		courier.global_position = start + courier.velocity * DT * i
		var ts := Time.get_ticks_usec()
		await process_frame
		slow.append((Time.get_ticks_usec() - ts) / 1000.0)
		var cell: Vector3i = s.cell_for_position(courier.global_position)
		var owner: Vector3i = Grid.snap_backbone(cell)
		var entry: Dictionary = s.built_cells.get(owner, {})
		if not is_instance_valid(entry.get("node")):
			gaps += 1
		elif not entry.get("complete", true):
			missing_owner += 1
		if first_macro == -1 and s.built_macros.has(Vector3i.ZERO):
			first_macro = i
			first_macro_cells = s._queue.size()
		var target: Dictionary = s.built_cells.get(Vector3i(0, 0, -4), {})
		if first_corridor_detail == -1 and target.get("complete", false) and target.get("micro_detail", false):
			first_corridor_detail = i
			lowest = courier.global_position.distance_to(Grid.node_pos(Vector3i(0, 0, -4)))
	check(gaps == 0 and missing_owner == 0, "sprint entered a corridor without a completed owner: %d missing, %d partial" % [gaps, missing_owner])
	check(first_macro >= 0 and first_macro_cells > 0, "macro shell waited for the entire cell queue")
	check(first_corridor_detail >= 0 and lowest > 24.0, "first corridor detail was not ready at least one cell ahead")
	slow.sort()
	print("SPRINT ROUTE meters=%.1f missing=%d partial=%d first_macro_frame=%d cells_pending=%d detail_frame=%d detail_distance=%.1f frame_p95_ms=%.2f max_ms=%.2f" % [start.distance_to(courier.global_position), gaps, missing_owner, first_macro, first_macro_cells, first_corridor_detail, lowest, slow[1139], slow.back()])
	s.set_process(false)
	game.queue_free()
	await process_frame
	await physics_frame
	await process_frame
	print("SPRINT STREAM PASS" if failures.is_empty() else "SPRINT FAIL: " + "; ".join(failures))
	quit(0 if failures.is_empty() else 1)
