extends SceneTree
## Где створки дверей относительно проёма: для первой двери ряда — позиция створки (MultiMesh) и узла двери,
## луч из центра проёма наружу -> внутрь: во что упирается.
const R := preload("res://world/city/CityResidential.gd")
const P := preload("res://world/city/CityPlan.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	root.add_child(game)
	var ws = game.get_node("WorldStreamer")
	var t0 := Time.get_ticks_msec()
	while not ws.stream_ready and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	for i in 30:
		await process_frame
	var shown := 0
	for key in ws.mass.current:
		var node: Node3D = ws.mass.current[key].node
		if not node.has_meta("home_doors") or shown >= 2:
			continue
		var lv := node.get_node_or_null("DoorLeaves") as MultiMeshInstance3D
		var specs: Array = node.get_meta("home_doors")
		print("LEAF chunk=%s specs=%d leaves=%d vis=%s" % [node.name, specs.size(), lv.multimesh.instance_count if lv else -1, lv.is_visible_in_tree() if lv else false])
		for i in mini(4, specs.size()):
			var sp: Array = specs[i]
			var dxf: Transform3D = sp[0]
			var lxf: Transform3D = lv.global_transform * lv.multimesh.get_instance_transform(int(sp[4]))
			print("  door %s at=%s fwd(+z)=%s leaf_at=%s leaf_scale=%s col=%s" % [sp[3], dxf.origin.snapped(Vector3.ONE * 0.01), dxf.basis.z.snapped(Vector3.ONE * 0.01), lxf.origin.snapped(Vector3.ONE * 0.01), lxf.basis.get_scale().snapped(Vector3.ONE * 0.01), lv.multimesh.get_instance_color(int(sp[4]))])
		shown += 1
	quit(0)
