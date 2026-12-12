extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var batch = load("res://core/WorldBatch.gd").new()
	load("res://world/gen/CellBuilder.gd")._build_residential_cluster(host, batch, Vector3(24, 0, 24))
	var references := 0
	for door in host.find_children("HomeDoor*", "Node3D", true, false):
		if door.room.get("interior_set", "") == "reference":
			references += 1
	var errors: Array[String] = []
	if references != 1:
		errors.append("trial cluster must select exactly one reference apartment")
	if host.find_children("ReferenceGallery", "Node3D", true, false).size() != 1:
		errors.append("trial apartment has no matching exterior gallery dressing")
	if ResourceLoader.has_cached("res://assets/models/apartment_kit/old_bed_frame.glb"):
		errors.append("closed reference apartment eagerly loads its bed")
	if ResourceLoader.has_cached("res://assets/models/apartment_kit/binder_notebook.glb"):
		errors.append("closed reference apartment eagerly loads its notebook")
	host.free()
	await process_frame
	print("REFERENCE APARTMENT PASS" if errors.is_empty() else "REFERENCE APARTMENT FAIL: " + "; ".join(errors))
	quit(0 if errors.is_empty() else 1)
