extends SceneTree
## Rebuild the whole map across saves. Force missed jumps only in this test.
var scene: Node
var slot := "user://test_resume_v3_%d.save" % OS.get_process_id()
var failures := 0
var scene_file: PackedScene

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ",label)

func boot() -> void:
	scene = scene_file.instantiate()
	scene.slot = slot
	root.add_child(scene)
	for i in 2200:
		await physics_frame
		if scene.started: break
	check(scene.started,"stream ready")
	scene.get_node("WorldStreamer").set_process(false)
	for i in 8: await physics_frame

func unload() -> void:
	scene.queue_free()
	await process_frame
	await process_frame

func run() -> void:
	scene_file = load("res://world/prologue_v3/PrologueV3.tscn")
	var game := root.get_node("GameManager")
	var book := root.get_node("JournalManager")
	var before: int = book.visited_cells.size()
	var deliveries: int = book.deliveries_total
	await boot()
	var site = scene.site.id
	scene.order.take()
	scene.order.checkpoint = &"BeforeSeam"
	await unload()
	await boot()
	var player: CharacterBody3D = scene.player
	var point: Vector3 = scene.recovery.recovery_target().origin
	var parcel = player.held_parcel_data
	check(player.is_on_floor() and player.position.distance_to(point)<0.1 and scene.site.id==site and parcel!=null,"same cowl run-up with parcel")
	check(scene.q.lift.at_bottom and absf(scene.q.lift.cabin.position.y+42)<0.1,"lower lift restored")
	player.global_position = scene.q.to_global(Vector3(59,-49,86))
	for i in 105: await physics_frame
	check(player.is_on_floor() and player.position.distance_to(point)<0.1 and not player._recovering and player.held_parcel_data==parcel,"void fade to supported run-up without duplication")
	# A physical fall through the new expansion joint and off the mail
	# casing must not leave the courier on the lower maintenance galleries.
	var drops := {
		"BeforeUpperGap":Vector3(62,-10.41,61.5),
		"Yard":Vector3(62,-10.41,31),
		"Feed":Vector3(62,-5.34,9.37),
		"Exchange":Vector3(41,-5.34,14.18),
		"Gallery":Vector3(41,-5.34,14.18),
		"Overlook":Vector3(34.19,0.8,22.94)
	}
	for key in drops:
		var at: Vector3 = scene.POINTS[key][0]
		player.global_position = scene.q.to_global(at+Vector3.UP*0.06)
		for i in 24: await physics_frame
		check(str(scene.recovery.current_checkpoint_id())==key,"confirmed "+key)
		if key=="Overlook":
			# The old void below the duct is now the return ramp. Check
			# the ramp first, then miss its north end over the open shaft.
			player.global_position = scene.q.to_global(Vector3(34,3,33))
			for i in 65: await physics_frame
			var landing: Vector3 = scene.q.to_local(player.global_position)
			check(player.is_on_floor() and absf(landing.x-34)<0.2 and absf(landing.y-1.4)<0.15,"return ramp catches old fall")
		var miss: Vector3 = drops[key]
		player.global_position = scene.q.to_global(miss)
		for i in 165: await physics_frame
		check(player.is_on_floor() and player.position.distance_to(scene.q.to_global(at))<0.11 and player.held_parcel_data==parcel,"fall and same parcel at "+key)
	scene.order.place_at_receiver(&"6-B")
	scene.order.tick(5.0)
	await unload()
	await boot()
	var visual: Node = scene.receiver.get_node("Visual")
	check(scene.order.elapsed>=5.0 and scene.order.elapsed<5.5 and visual.get_node("Box").visible and not scene.player.is_holding_something and not scene.parcel_display.visible,"reload in intake")
	check(scene.player.is_on_floor() and scene.recovery.current_checkpoint_id()==&"Receiver" and not scene.q.shutter.visible,"receiver and open exit")
	for i in 265: await physics_frame
	check(scene.order.state=="done" and not visual.get_node("Box").visible and not scene.order.take(),"completion after restart")
	var stream=scene.get_node("WorldStreamer")
	check(stream.get_delivery_cell()==scene.site.courier_route.dest and scene.next_point.is_finite(),"next address after restart")
	check(not game.is_modal_open() and game.active_parcel==null and before==book.visited_cells.size() and deliveries==book.deliveries_total,"main journal, order and dialogue remain separate")
	await unload()
	DirAccess.remove_absolute(slot)
	quit(1 if failures else 0)
