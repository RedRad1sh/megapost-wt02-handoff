extends SceneTree
## Run in an imported wt02 game, with the NightShift packs installed.
## godot --headless --fixed-fps 60 --path . -s tools/test_night_shift.gd
## Use one real mass/walk pair without scheduling the rest of the startup city.
const Job := preload("res://world/city/ChunkJob.gd")
const Layer := preload("res://world/city/ChunkLayer.gd")
const Sites := preload("res://world/warden/WardenSites.gd")
const Strike := preload("res://player/CourierStrike.gd")
const Agent := preload("res://world/warden/WardenManager.gd")
const Observers := preload("res://world/scanners/ScannerManager.gd")
var passed := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> bool:
	if ok:
		passed += 1
	else:
		failures += 1
	print("PASS " if ok else "FAIL ", what)
	return ok

func _build(kind: int) -> Node3D:
	var job := Job.new(kind, Vector3i.ZERO)
	while not job.step(Time.get_ticks_usec() + 180000):
		pass
	return job.finish()

func _run() -> void:
	var game := (load("res://world/MainGame.tscn") as PackedScene).instantiate()
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var courier := game.get_node("PlayerCourier") as CharacterBody3D
	var stream: Node = game.get_node("WorldStreamer")
	var wardens := game.get_node("WardenManager") as Agent
	var watchers := game.get_node("ScannerManager") as Observers
	_check(wardens.player == courier and wardens.streamer == stream and watchers.player == courier, "MainGame bindings")
	for node: Node3D in [courier, wardens, watchers]:
		node.owner = null
		game.remove_child(node)
		world.add_child(node)
		node.set_process(false)
		node.set_physics_process(false)
	var site := Sites.at(Vector2i(1,1),0)
	if _check(not site.is_empty(), "Trial platform exists in CityPlan"):
		await _exercise(world, stream, courier, wardens, watchers, site)
	world.free()
	game.free()
	await process_frame
	await process_frame
	print("NIGHTSHIFT  ", passed, " passed, ", failures, " failed")
	quit(1 if failures or passed != 16 else 0)

func _exercise(world: Node3D, stream: Node, courier: CharacterBody3D, wardens: Agent, watchers: Observers, site: Dictionary) -> void:
	stream.mass = Layer.new(world, "Mass", Callable())
	stream.walk = Layer.new(world, "Walk", Callable())
	stream.mass._install(Vector3i.ZERO, 1, _build(Job.Kind.MASS_NEAR))
	stream.walk._install(Vector3i.ZERO, 1, _build(Job.Kind.WALK))
	var along: Vector3 = site.axis
	courier.global_position = site.origin + along * 3.0 + Vector3.UP * 0.05
	watchers._streamer = stream
	watchers._process(1.0)
	_check(stream.streamed_warden_sites().is_empty() and watchers._active.is_empty(), "No NPCs before stream readiness")
	stream.stream_ready = true
	var sites: Array = stream.call("streamed_warden_sites")
	if not _check(sites.any(func(s): return s.id == Sites.TRIAL and s.origin == site.origin), "Walk chunk advertises the same post"):
		return
	root.get_node("GameManager").call("close_dialogue")
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline and (not is_instance_valid(wardens._actor) or not watchers.scanner_scene):
		wardens._process(1.0)
		watchers._process(1.0)
		await process_frame
		OS.delay_msec(2)
	if not _check(is_instance_valid(wardens._actor) and wardens._awake, "781 streamed and awake"):
		return
	var actor := wardens._actor
	if not _check(watchers.scanner_scene != null and not watchers._active.is_empty(), "MP-07 model loaded and sectors active"):
		return
	_check(wardens._brain.target == null and get_nodes_in_group("warden_781").size() == 1, "One neutral warden")
	var camera := courier.get_node("Head/Camera3D") as Camera3D
	courier.global_position = actor.global_position + along * 1.10
	camera.look_at(actor.global_position + Vector3.UP * 1.65, Vector3.UP)
	var barrier := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	(box.shape as BoxShape3D).size = Vector3(0.08, 2.3, 0.08)
	barrier.add_child(box)
	world.add_child(barrier)
	barrier.global_position = actor.global_position + along * 0.55 + Vector3.UP * 1.15
	await physics_frame
	var strike := Strike.new()
	strike.contact(courier, camera)
	_check(wardens._brain.target == null, "An obstacle blocks the courier contact")
	barrier.free()
	await physics_frame
	strike.contact(courier, camera)
	_check(wardens._brain.target == courier, "CourierStrike reaches 781 through its body")
	stream.walk._remove(Vector3i.ZERO)
	wardens._process(1.0)
	await process_frame
	_check(not is_instance_valid(actor) and wardens._site.is_empty(), "Warden leaves with the walk chunk")
	var drone := watchers._active.values()[0] as ScannerUnit
	if not _check(is_instance_valid(drone), "ScannerManager spawned MP-07"):
		return
	courier.global_position = drone.global_position + Vector3.BACK * 1.60 - Vector3.UP * 1.45
	for i in 40:
		await physics_frame
		if drone.brain: break
	if not _check(drone.brain != null and drone.model != null and drone._hit.is_in_group("scanner_contact"), "Scanner wakes with physical contact"):
		return
	drone.set_physics_process(false)
	courier.global_position = drone.global_position + Vector3.BACK * 1.60 - Vector3.UP * 1.45
	camera.look_at(drone._hit.global_position, Vector3.UP)
	await physics_frame
	_check(not drone.brain._attacked, "Proximity alone is neutral")
	strike.contact(courier, camera)
	_check(drone.brain._attacked, "CourierStrike reaches the scanner contact body")
	drone.brain.step(0.10)
	_check(drone.brain.cause == "attack", "Observer registers confirmed contact")
	courier.global_position += Vector3.RIGHT * 2400.0
	watchers._process(1.2)
	await process_frame
	_check(not is_instance_valid(drone) and not courier.has_meta("megapost_scanner_inspector"), "Sector unload clears inspector ownership")
