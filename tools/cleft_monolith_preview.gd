extends SceneTree
## Захват действующей модели: стенд использует тот же генератор, что и игровой горизонт.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var model := load("res://world/gen/CleftMegastructure.gd").new() as Node3D
	root.add_child(model)
	model.build_scene(true)
	var bounds := AABB()
	var initialized := false
	var vertices := 0
	for child in model.world.get_children():
		if child is MeshInstance3D:
			var mesh := child as MeshInstance3D
			var box: AABB = mesh.transform * mesh.mesh.get_aabb()
			bounds = bounds.merge(box) if initialized else box
			initialized = true
			for surface in mesh.mesh.get_surface_count():
				vertices += mesh.mesh.surface_get_array_len(surface)
	print("CLEFT MODEL bounds=", bounds, " vertices=", vertices)
	await capture()
	quit()

func capture() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://cleft_monolith"
	DirAccess.make_dir_recursive_absolute(out)
	var cam := Camera3D.new()
	cam.near = 0.1
	cam.far = 5000
	root.add_child(cam)
	cam.current = true
	var shots := [
		["01_avenue", Vector3(2, 1.72, 79), Vector3(0, 240, -235), 79.0],
		["02_throat", Vector3(0, 1.72, -92), Vector3(0, 290, -240), 78.0],
		["03_wings", Vector3(-190, 104, 30), Vector3(0, 380, -235), 76.0],
		["04_overview", Vector3(790, 370, 760), Vector3(0, 300, -235), 69.0],
		["05_jaw_detail", Vector3(-12, 159, -129), Vector3(-29, 178, -184), 64.0],
		["06_crown", Vector3(175, 665, -30), Vector3(0, 690, -250), 72.0],
	]
	for i in 8:
		await process_frame
	for shot in shots:
		if args.size() > 1 and args[1] != str(shot[0]):
			continue
		cam.position = shot[1]
		cam.look_at(shot[2], Vector3.UP)
		cam.fov = shot[3]
		for j in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := out.path_join(str(shot[0]) + ".png")
		var result := root.get_texture().get_image().save_png(path)
		if result != OK:
			push_error("capture failed: " + path)
			quit(1)
			return
		print("SHOT ", path)
	print("CLEFT MONOLITH CAPTURE DONE")
