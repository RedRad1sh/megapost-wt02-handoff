extends SceneTree
## Изоляция падения: фоновая загрузка всех GLB пака в оконном режиме (без города).
const Lib := preload("res://world/city/PropLib.gd")
var mode := ""


func _initialize() -> void:
	mode = OS.get_environment("PROPMODE")
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	if mode == "sync":
		for id in Lib.items():
			Lib.meshes(id)
			print("SYNC ", id)
	else:
		Lib.warm()
		while not Lib.ready():
			await process_frame
	print("PROPS ok mode=%s ms=%d" % [mode, Time.get_ticks_msec() - t0])
	var n := Node3D.new()
	root.add_child(n)
	var parts = load("res://world/city/CityParts.gd").new()
	for id in Lib.items():
		parts.prop(id, Transform3D(Basis.IDENTITY, Vector3(randf() * 20, 0, randf() * 20)))
	parts.commit(n, Vector3.ZERO)
	for i in 10:
		await process_frame
	print("PROPS commit ok children=", n.get_child_count())
	quit(0)
