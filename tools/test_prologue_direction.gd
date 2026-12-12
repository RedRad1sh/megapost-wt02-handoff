extends SceneTree
## Story timing and replay from the pause menu. Only use a temporary order slot.
var failures := 0
var slot := "user://v3_direction_%d.save" % OS.get_process_id()

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	print("PASS " if ok else "FAIL ",msg)
	if not ok: failures += 1

func wait_ready(scene: Node) -> void:
	for i in 2200:
		await physics_frame
		if scene.started: return
	check(false,"stream ready")

func run() -> void:
	var level := load("res://world/prologue_v3/PrologueV3.tscn") as PackedScene
	var scene := level.instantiate()
	scene.slot = slot
	scene.site_index = 1
	scene.mirrored = true
	root.add_child(scene)
	current_scene = scene
	await wait_ready(scene)
	var stage: Node = scene.staging
	var window := Vector3(8.5,0,5)
	stage.advance(window,0.9)
	var greeting: String = stage.caption.text
	scene.order.take()
	check(greeting.contains("Галя") and stage.caption.text==greeting,"pickup keeps the line being spoken")
	stage.advance(window,4.0)
	check(stage.caption.text.contains("подклеил"),"early pickup gets the short address")
	stage.advance(Vector3(5,0,11),4.0)
	check(stage.caption.text.contains("переобуемся"),"departure")
	scene.order.place_at_receiver(&"6-B")
	scene.order.tick(0.8)
	await physics_frame
	check(scene.q.shutter.visible and scene.q.shutter.position.y>1.7,"physical shutter rising")
	var pause_menu := scene.get_node("PauseMenu")
	pause_menu.open()
	var before: float = scene.order.elapsed
	for i in 6: await process_frame
	check(paused and scene.order.elapsed==before,"pause holds the tray and exit")
	pause_menu._restart.pressed.emit()
	pause_menu.close()
	pause_menu.open()
	check(not pause_menu._restart_pending and scene.order.state=="intake","cancelling replay keeps the parcel")
	var site: String = scene.site.id
	pause_menu._restart.pressed.emit()
	pause_menu._restart.pressed.emit()
	for i in 8:
		await process_frame
		if current_scene != null and current_scene != scene: break
	var fresh := current_scene
	if fresh != null and fresh != scene:
		await wait_ready(fresh)
		check(not paused and fresh.slot==slot and fresh.site.id==site,"replay preserves site and save slot")
		check(fresh.order.state=="counter" and fresh.order.events.is_empty() and fresh.q.shutter.visible and not fresh.player.is_holding_something,"single parcel back at window")
		check(fresh.order.address().contains("12-С") and not fresh.player.has_grapple(),"clean address, no hook")
	else:
		check(false,"replay loaded")
	if current_scene: current_scene.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(slot)
	print("DIRECTION failures=",failures)
	quit(int(failures>0))
