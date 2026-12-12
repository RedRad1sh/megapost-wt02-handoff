extends SceneTree
## How expensive is one canyon section build (with/without collision)?
const Canyon := preload("res://world/districts/maintenance_canyon/PostalCanyon.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	for collide in [true, false]:
		var times: Array[float] = []
		for i in 6:
			var t := Time.get_ticks_usec()
			var s: Dictionary = Canyon.build_section(host, 418273, i, Transform3D.IDENTITY, collide)
			times.append(float(Time.get_ticks_usec() - t) / 1000.0)
			s.node.queue_free()
		await process_frame
		times.sort()
		print("CANYON BUILD collision=%s median=%.1f ms max=%.1f ms" % [str(collide), times[3], times[5]])
	var tp := Time.get_ticks_usec()
	for i in 6:
		Canyon.plan(418273, i)
	print("CANYON PLAN x6 %.2f ms" % (float(Time.get_ticks_usec() - tp) / 1000.0))
	quit(0)
