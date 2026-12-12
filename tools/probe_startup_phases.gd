extends SceneTree
## Startup phase probe: when do coverage, landmark job, skyline ring and the gate finish?
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	var t0 := Time.get_ticks_msec()
	root.add_child(game)
	var s = game.get_node("WorldStreamer")
	var marks := {}
	var last := -1
	var worst := 0.0
	var prev := Time.get_ticks_usec()
	while not s.stream_ready and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, float(now - prev) / 1000.0)
		prev = now
		var t := Time.get_ticks_msec() - t0
		if s._coverage_queue.is_empty() and not marks.has("coverage"):
			marks["coverage"] = t
		if s._landmark_job == null and not marks.has("landmark"):
			marks["landmark"] = t
		var d = s._unique_root.get_node_or_null("PostalDistricts") if s._unique_root else null
		var pend: int = d.pending_sectors() if d != null else -1
		if d != null and d.is_settled() and not marks.has("skyline"):
			marks["skyline"] = t
		if t / 1000 != last:
			last = t / 1000
			print("PROBE t=%dms cover_q=%d landmark=%s sky_pending=%d detail=%d worst_frame=%.0fms" % [t, s._coverage_queue.size(), str(s._landmark_job == null), pend, s._startup_detail_built, worst])
	marks["gate"] = Time.get_ticks_msec() - t0
	print("PROBE MARKS ", marks)
	game.queue_free()
	await process_frame
	quit(0)
