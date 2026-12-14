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
	stage.advance(Vector3(8.15,0,5),4.0)
	check(not scene.order.events.has("vitka"),"desk does not count as heater")
	stage.advance(Vector3(9.8,0,9.8),1.0)
	stage.advance(Vector3(5,0,11),1.0)
	check(not scene.order.events.has("boots"),"cart and doorway are inside")
	var radiator := Vector3(6,0,1.7)
	stage.advance(radiator,0.4)
	stage.advance(window,0.1)
	stage.advance(radiator,0.4)
	check(not scene.order.events.has("vitka"),"separate visits do not accumulate")
	stage.advance(radiator,0.4)
	check(stage.caption.text.contains("Витькины"),"optional line by radiator")
	stage.advance(radiator,3.0)
	check(stage.caption.text.contains("Под лавкой"),"reply after pause")
	stage.advance(radiator,8.0)
	check(stage.caption.text.is_empty(),"no repeating exchange")
	stage.advance(Vector3(5,0,12.6),0.3)
	check(stage.caption.text.contains("переобуемся"),"departure")
	stage.advance(window,5.0)
	stage.advance(Vector3(5,0,12.6),0.1)
	check(stage.caption.text.is_empty(),"only one departure call")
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
		var opening: Node = fresh.staging
		opening.advance(Vector3(5,0,11),0.8)
		check(opening.hint.text.contains("12-С"),"leaving empty-handed gives a local reminder")
		opening.advance(window,3.5)
		var second: String = opening.caption.text
		opening.advance(window,4.9)
		check(second.contains("верёвочка") and opening.caption.text==second,"next cue waits for full previous sentence")
		for i in 400:
			opening.advance(window,0.1)
		check(opening.next_window_line==opening.WINDOW.size(),"all opening lines delivered")
		fresh.order.take()
		opening.advance(window,0.1)
		check(opening.caption.text.is_empty() and opening.title.text=="6-Б · Приёмная","no second address on late pickup")
	else:
		check(false,"replay loaded")
	if current_scene: current_scene.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(slot)
	print("DIRECTION failures=",failures)
	quit(int(failures>0))
