extends Node3D
## F6 scenario. _enter_tree runs before the streamer queues any mass/walk jobs.
const Plan := preload("res://world/prologue_v3/QuarterPlan.gd")
const Quarter := preload("res://world/prologue_v3/Shift.gd")
const Order := preload("res://world/prologue_v3/Order.gd")
const Receiver := preload("res://world/prologue_v3/receiver/receiver_6b.tscn")
const Recovery := preload("res://world/prologue_v3/recovery/PrologueRecovery.gd")
const Counter := preload("res://world/prologue_v3/Counter.gd")
const Direction := preload("res://world/prologue_v3/Direction.gd")
const POINTS := {
	"Start":[Plan.START,Vector3(1,0,-0.438)],
	"Landing":[Vector3(-10,-42,49),Vector3.BACK],
	"BeforeCowl":[Vector3(25,-42,68.5),Vector3.RIGHT],
	"BeforeSeam":[Vector3(53,-42,66.76),Vector3.RIGHT],
	"BeforeGrip":[Vector3(82,-35,84),Vector3.LEFT],
	"Pump":[Vector3(87,-30,68.25),Vector3.RIGHT],
	"BeforeWall":[Vector3(110.4,-24,61.5),Vector3.RIGHT],
	"BeforeUpperGap":[Vector3(67.8,-10.4,61.5),Vector3.LEFT],
	"Yard":[Vector3(72,-10.4,32),Vector3.LEFT],
	"Feed":[Vector3(70,-5.33,10.31),Vector3.LEFT],
	"Exchange":[Vector3(56.5,-5.33,9.37),Vector3.LEFT],
	"Gallery":[Vector3(40.5,-5.33,18.38),Vector3.LEFT],
	"Overlook":[Vector3(27,0,62),Vector3.FORWARD],
	"Receiver":[Vector3(16.5,0,5),Vector3.LEFT]
}
@export_range(0,12) var site_index := 0
@export var mirrored := false
@export var continue_shift := true
var slot := ""
var site: Dictionary
var q := Quarter.new()
var order := Order.new()
var recovery := Recovery.new()
var staging := Direction.new()
var receiver: Node3D
var parcel_display: Node3D
var parcel_hit: CollisionShape3D
var started := false
var on_city_network := false
var next_point := Vector3.INF
var last_pos: Vector3
var last_view: Vector3
var player: CharacterBody3D

func _restart() -> void:
	var fresh := (load(scene_file_path) as PackedScene).instantiate()
	fresh.site_index = site_index
	fresh.mirrored = mirrored
	fresh.continue_shift = false
	fresh.slot = slot
	if get_tree().change_scene_to_node(fresh) != OK:
		fresh.free()
		push_error("Не удалось перезапустить смену 884")


func _enter_tree() -> void:
	site = Plan.select_site(site_index, mirrored)
	if site.is_empty():
		push_error("V3: no clear long span for this layout")
		process_mode = Node.PROCESS_MODE_DISABLED
		return
	if slot.is_empty():
		slot = "user://prologue_v3_%d_%d_%d.save" % [site.seed, site_index, int(mirrored)]
	player = $PlayerCourier
	$PauseMenu.hidden_actions.assign(["grapple","regenerate_route","inspect_or_open"])
	$PauseMenu.scenario_address = order.address
	$PauseMenu.restart_scenario = _restart
	$WorldStreamer.scenario_dock = site
	$WorldStreamer.protected_cells[Vector3i(site.a.x,site.t,site.a.y)] = true
	player.transform = _anchor("Start")

func _anchor(id: String) -> Transform3D:
	var p: Array = POINTS[id]
	return Transform3D(Basis.looking_at(site.pose.basis * p[1]), site.pose * p[0] + Vector3.UP * 0.06)

func _ready() -> void:
	if site.is_empty():
		return
	GameSettings.apply_session(get_tree())
	order.name = "Order"
	add_child(order)
	var resume := continue_shift and not OS.get_cmdline_user_args().has("--new-shift")
	order.setup(player,site.id,slot,resume)
	if not resume:
		order.save()
	add_child(q)
	q.lower_landing = order.checkpoint != &"Start" and POINTS.has(order.checkpoint)
	q.build(site)
	q.lift.order = order
	_install_recovery()
	_install_service()
	add_child(staging)
	staging.setup(self)
	order.changed.connect(_reflect_state)
	_reflect_state()
	print("[V3] ",site.id," / ",order.checkpoint)

func _install_recovery() -> void:
	recovery.auto_setup = false
	add_child(recovery)
	recovery.bind_courier(player)
	for key: String in POINTS:
		recovery.register_anchor(key,POINTS.keys().find(key),_anchor(key))
	if not recovery.restore_checkpoint(order.checkpoint,false):
		recovery.restore_checkpoint(&"Start",false)
	site.spawn = recovery.recovery_target().origin
	player.transform = recovery.recovery_target()
	player.camera.rotation.x = -0.4 if order.checkpoint == &"Receiver" else -0.10
	if order.checkpoint==&"Start":
		player.camera.rotation.x = 0.42
	recovery.checkpoint_reached.connect(func(id: StringName):
		order.checkpoint = id
		order.save())

func _install_service() -> void:
	q.section("Dispatch")
	q.box("Counter",Vector3(10.9,0.525,4.9),Vector3(1.2,1.05,5.6),"iron")
	# The desk stays solid after pickup. Centre the selectable volume in the
	# room frame, never in the counter's mirror-corrected physics frame.
	var parcel := Counter.new()
	parcel.name = "Pickup"
	parcel.order = order
	parcel.position = Vector3(10.7,1.19,5)
	if mirrored:
		parcel.basis = Basis.FLIP_X
	q.group.add_child(parcel)
	parcel_hit = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.42,0.3,0.44)
	parcel_hit.shape = shape
	parcel_hit.position.y = 0.01
	parcel.add_child(parcel_hit)
	parcel_display = q.box("Order884",parcel.position,Vector3(0.38,0.28,0.38),"paper",false)
	q.group = parcel_display
	q.box("Tape",Vector3(0,0.142,0.101),Vector3(0.388,0.006,0.048),"tape",false)
	q.box("Fold",Vector3(-0.192,0,0.101),Vector3(0.006,0.28,0.048),"tape",false)
	q.box("Tab",Vector3(-0.215,0.149,0.101),Vector3(0.049,0.006,0.048),"tape",false,Vector3(0,0,-0.25))
	q.box("DispatchTicket",Vector3(-0.192,0.01,-0.041),Vector3(0.004,0.113,0.181),"ticket",false)
	var ticket := q.sign_at("6-Б",Vector3(-0.197,0.019,-0.041),-PI/2,0.00125)
	ticket.modulate = Color("262825")
	q.box("Postmark",Vector3(-0.195,-0.028,-0.041),Vector3(0.002,0.004,0.137),"dark",false)
	q.section("Intake")
	receiver = Receiver.instantiate()
	receiver.position = Vector3(14.71,0.86,5)
	receiver.rotation.y = PI / 2
	if mirrored:
		receiver.basis = receiver.basis * Basis.FLIP_X
	var adapter := receiver.get_node("OrderAdapter")
	adapter.use_autoload = false
	q.group.add_child(receiver)
	adapter.injected_order = adapter.get_path_to(order)
	q.group = receiver
	q.box("SteelTray",Vector3(0,-0.433,-0.13),Vector3(1.76,0.86,1.15),"iron")
	q.box("Lip",Vector3(0,0,-0.095),Vector3(1.58,0.018,1.09),"pale",false)
	q.box("Mouth",Vector3(0,0.26,-0.61),Vector3(1.66,0.53,0.16),"rubber")
	q.box("Baffle",Vector3(0,0.49,-0.39),Vector3(1.62,0.08,0.52),"dark")
	for side in [-1,1]:
		q.box("Cheek",Vector3(side*0.75,0.23,-0.39),Vector3(0.11,0.44,0.5),"dark")
	q.group = q
	receiver.get_node("Tray/TrayCol").disabled = true

func _reflect_state() -> void:
	parcel_display.visible = order.state == "counter"
	parcel_hit.set_deferred("disabled",not parcel_display.visible)
	if order.state in ["intake","done"]:
		q.open_exit(order.elapsed)
		recovery.restore_checkpoint(&"Receiver",false)

func _physics_process(dt: float) -> void:
	if not $WorldStreamer.stream_ready or site.is_empty():
		return
	if not started:
		player._reset_after_warp()
		last_pos = player.position
		last_view = player.camera.global_basis.z
		started = true
	if player.spectator_mode or GameManager.is_modal_open():
		return
	var p := q.to_local(player.global_position)
	order.tick(dt)
	# Resolve on the first live tick after acceptance (including restored
	# saves). The next address is a place, not a second copy of the parcel.
	if order.state == "done" and next_point == Vector3.INF:
		next_point = $WorldStreamer.ensure_destination(site.courier_route.dest)
	if order.state == "intake" and q.shutter.visible:
		q.open_exit(order.elapsed)
	if not last_pos.is_equal_approx(player.position) or not last_view.is_equal_approx(player.camera.global_basis.z):
		order.active_seconds += dt
	last_pos = player.position
	last_view = player.camera.global_basis.z
	staging.advance(p,dt)
	if player._recovering:
		return
	# Stepping onto the streamed bridge ends the scenario's height limit.
	# Once outside, falling uses the city's own nearest safe node.
	if on_city_network:
		if player.global_position.y < Plan.C.TOWER_BOTTOM:
			player.recover_from_fall()
		return
	if order.state in ["intake","done"] and p.z < -4 and player.is_on_floor():
		on_city_network = true
		player.set_recovery_provider(null)
		return
	if player.is_on_floor() and order.state == "ready":
		for key: String in POINTS:
			var offset: Vector3 = p - POINTS[key][0]
			var nearby := Vector2(offset.x,offset.z).length()<2.85
			if key=="BeforeWall":
				nearby = p.x>=109 and p.x<=115 and p.z>=55 and p.z<=65
			elif key=="Yard":
				nearby = p.x>=64 and p.x<87 and p.z>=15 and p.z<=41
			elif key=="Feed":
				nearby = p.x>=64 and p.x<75 and p.z>=7.5 and p.z<=19.9
			elif key=="Gallery":
				nearby = p.x>=37 and p.x<46 and p.z>=16.84 and p.z<=19.88
			if absf(offset.y)<0.34 and nearby:
				recovery.confirm_support(key)
	var current := recovery.current_checkpoint_id()
	# The drain is a playable retry. Later, recover before the courier can
	# land on one of the remote service galleries underneath a failed jump.
	var floor_limit := -48.0
	match current:
		&"BeforeGrip": floor_limit = -40.0
		&"Pump": floor_limit = -35.0
		&"BeforeWall": floor_limit = -28.0
		&"BeforeUpperGap", &"Yard", &"Feed", &"Exchange", &"Gallery": floor_limit = -15.0
		&"Overlook", &"Receiver": floor_limit = -4.5
	if p.y < floor_limit:
		player.recover_from_fall()
