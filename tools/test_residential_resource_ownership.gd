extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var script = load("res://world/interactables/ResidentialDoor.gd")
	var host := Node3D.new()
	root.add_child(host)
	var doors: Array = []
	for seed in [1, 0]:
		var door = script.new()
		door.configure({"left": -3.8, "right": 2.65, "height": 3.25, "seed": seed}, Color.DARK_GREEN, "01")
		host.add_child(door)
		door.interact_with_courier()
		doors.append(door)
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if doors[0]._builder != null and doors[1]._builder != null:
			break
	var errors: Array[String] = []
	if doors[0]._builder == null or doors[1]._builder == null:
		errors.append("concurrent resources not ready")
	var chair_owned := false
	for resource in doors[0]._resources:
		chair_owned = chair_owned or resource.resource_path.ends_with("armchair.glb")
	if not chair_owned:
		errors.append("armchair room lacks requested asset")
	for resource in doors[1]._resources:
		if resource.resource_path.ends_with("armchair.glb"):
			errors.append("unrelated apartment retains armchair from shared batch")
	host.free()
	await process_frame
	print("RESIDENTIAL RESOURCE OWNERSHIP PASS" if errors.is_empty() else "RESIDENTIAL RESOURCE OWNERSHIP FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
