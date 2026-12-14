extends "res://world/prologue_v3/Quarter.gd"
## Moving elements live on the same rigid frame as the services they belong to.
const WORKER := "res://assets/models/interior_staff/"
const WARDEN := "res://addons/megapost_warden/Unit781.glb"
const SCANNER := "res://assets/models/scanner/service/scanner_service.gltf"
const COURIER := "res://assets/models/courier/Expedition_GameRig_Fixed.glb"
const PORTER := "res://addons/megapost_carrier/Porter.glb"
var carriage: Node3D
var boxes := []
var cables: Array[MeshInstance3D] = []
var wheel: Node3D
var mug: Node3D
var clerk_look: Node3D
var mechanic_look: Node3D
var runner: Node3D
var run_time := -1.0
var warden: Node3D
var head: Skeleton3D
var head_idx := -1
var rest: Quaternion
var watch_time := -1.0
var scanner: Node3D
var drive: Node3D
var freight: Node3D
var trip := -1
var rng := RandomNumberGenerator.new()

func build(site: Dictionary) -> void:
	super.build(site)
	rng.seed = hash(site.id)
	_window()
	_laundry()
	_machinery()
	_far_span()
	_pump()
	preload("res://world/prologue_v3/Fixtures.gd").new().install(self)

func _actor(id: String, model: String, p: Vector3, yaw: float, clip := "") -> Node3D:
	var actor: Node3D
	if ResourceLoader.exists(model):
		var scene := load(model) as PackedScene
		if scene:
			actor = scene.instantiate()
	if actor == null:
		actor = Node3D.new()
		var room := group
		group = actor
		if id=="Scanner":
			pipe(Vector3(0,-0.18,0),Vector3(0,0.18,0),0.47,"iron")
			box("Lens",Vector3(0,-0.19,0.15),Vector3(0.3,0.06,0.16),"cold",false)
		elif id=="Porter":
			box("Chassis",Vector3(0,2.1,0),Vector3(2.8,1.6,2.3),"iron",false)
			for side in [-1,1]:
				pipe(Vector3(0,2,side),Vector3(-0.55,0.08,side),0.42,"dark")
				pipe(Vector3(0,2.4,side),Vector3(2.5,1.7,side),0.23,"oxide")
		elif id in ["Cornelius","Galya"]:
			preload("res://world/prologue_v3/WindowStaff.gd").new().build(self,actor,id=="Cornelius")
			if id=="Cornelius":
				clerk_look = actor.get_node("Look")
			else:
				mechanic_look = actor.get_node("Look")
		else:
			var tint := "pale" if id=="781" else "cloth"
			pipe(Vector3(0,0.73,0),Vector3(0,1.43,0),0.23,tint)
			pipe(Vector3(0,1.38,0),Vector3(0,1.65,0),0.135,"skin" if id!="781" else "pale")
			for side in [-1,1]:
				pipe(Vector3(0.105*side,0,0),Vector3(0.13*side,0.81,0),0.1,"dark")
				pipe(Vector3(0.22*side,1.35,0),Vector3(0.31*side,0.85,0.13),0.076,tint)
			if id=="781":
				actor.scale = Vector3.ONE * 1.3
		group = room
	actor.name = id
	actor.position = p
	actor.rotation.y = yaw
	group.add_child(actor)
	var mixers := actor.find_children("*","AnimationPlayer",true,false)
	if not mixers.is_empty():
		var mixer: AnimationPlayer = mixers[0]
		if mixer.has_animation(clip):
			mixer.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			mixer.play(clip)
	return actor

func _window() -> void:
	section("NightWindow")
	for side in [-1,1]:
		for i in 7:
			box("Louvre",Vector3(13+side*1.142,1.72+i*0.1,5),Vector3(0.068,0.052,1.265),"pale",false,
				Vector3(0.11 if i==3 else 0,0,0.16*side))
	# Close the booth on all sides. Leave a real opening at eye height
	# between the exchange shelf and transom, with the duct visible behind.
	for z in [2.26,7.66]:
		box("Return",Vector3(11.13,2.325,z),Vector3(1.74,4.65,0.18),"wall")
	box("Fascia",Vector3(11.55,3.905,4.96),Vector3(0.9,1.49,5.22),"wall")
	for z in [3.37,6.615]:
		var glass := box("Glass",Vector3(11.11,2.105,z),Vector3(0.055,2.11,2.075 if z<5 else 1.97),"glass")
		glass.get_child(1).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	box("Transom",Vector3(11.1,2.63,5.02),Vector3(0.09,1.06,1.24),"iron")
	box("Shelf",Vector3(11.18,1.232,5.02),Vector3(0.26,0.364,1.24),"iron")
	_actor("Cornelius",WORKER+"postal_courier.glb",Vector3(11.65,0,5.15),-PI/2,"ShiftIdle")
	_actor("Galya",WORKER+"shift_mechanic.glb",Vector3(10.3,0,8.25),-PI/2,"ShiftIdle")
	var mechanic := StaticBody3D.new()
	mechanic.name = "Mechanic"
	mechanic.position = Vector3(10.3,0.8,8.25)
	if mirrored:
		mechanic.basis = Basis.FLIP_X
	var torso := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.height = 1.6
	shape.radius = 0.243
	torso.shape = shape
	mechanic.add_child(torso)
	group.add_child(mechanic)
	box("Cart",Vector3(9.3,0.64,8.3),Vector3(0.74,0.78,1.43),"iron")
	for i in 3:
		box("Sack",Vector3(9.3,1.16,7.89+i*0.41),Vector3(0.65,0.27,0.395),"paper")
	box("ToolChest",Vector3(9.92,0.38,7.16),Vector3(0.52,0.72,0.75),"dark")
	for x in [8.98,9.62]:
		for z in [7.84,8.8]:
			if x<9 and z<8:
				continue # the skewed caster turns separately
			pipe(Vector3(x-0.074,0.175,z),Vector3(x+0.074,0.175,z),0.17,"rubber")
			pipe(Vector3(x-0.098,0.175,z),Vector3(x+0.098,0.175,z),0.053,"iron")
	var window := group
	wheel = Node3D.new()
	wheel.name = "BentCaster"
	window.add_child(wheel)
	wheel.position = Vector3(8.98,0.175,7.84)
	group = wheel
	pipe(Vector3(-0.074,0,0),Vector3(0.074,0,0),0.17,"rubber")
	pipe(Vector3(-0.094,0,0),Vector3(0.098,0,0),0.047,"pale")
	for i in 3:
		var tip := Vector3(0,0.137,0).rotated(Vector3.RIGHT,i*TAU/3)
		pipe(Vector3(-0.08,0,0),Vector3(-0.08,0,0)+tip,0.012,"iron")
	mug = Node3D.new()
	mug.name = "EnamelCup"
	window.add_child(mug)
	mug.position = Vector3(10.82,1.05,5.32)
	group = mug
	pipe(Vector3.ZERO,Vector3(0,0.125,0),0.061,"pale")
	pipe(Vector3(0,0.125,0),Vector3(0,0.126,0),0.054,"dark")
	for y in [0.032,0.102]:
		pipe(Vector3(0,y,0.053),Vector3(0,y,0.099),0.009,"pale")
	pipe(Vector3(0,0.032,0.099),Vector3(0,0.102,0.099),0.009,"pale")
	group = window
	box("Radiator",Vector3(6,0.47,0.3),Vector3(2.7,0.76,0.52),"iron")
	for i in 21:
		box("Fin",Vector3(4.78+i*0.12,0.47,0.6),Vector3(0.07,0.75,0.13),"pale",false)
	# A flared shade and a recessed warm diffuser. Light the parcel from
	# the side, keeping the clerk's face clear of the service lamp.
	var shade := pipe(Vector3(10.61,1.709,4.08),Vector3(10.68,1.89,3.995),0.209,"enamel")
	var bell := shade.mesh as CylinderMesh
	bell.top_radius = 0.078
	bell.radial_segments = 32
	pipe(Vector3(10.607,1.7,4.084),Vector3(10.61,1.708,4.08),0.185,"lamp")
	lamp(Vector3(10.54,1.55,4.2),Color("ffcf93"),1.42,3.25)
	lamp(Vector3(5.76,2.18,0.92),Color("ffe1b9"),1.08,5.8)
	lamp(Vector3(9.94,1.98,5.1),Color("ffe2bf"),0.64,2.55)
	lamp(Vector3(8.84,2.58,9.25),Color("b8d3e2"),1.15,6.1)
	lamp(Vector3(4.95,2.68,11.47),Color("d4e4ef"),1.18,6.4)

func _laundry() -> void:
	section("Residential")
	pipe(Vector3(3.18,3.23,16),Vector3(6.88,3.05,16),0.018,"rubber")
	for i in 4:
		var height := rng.randf_range(0.33,0.74)
		box("Drying",Vector3(3.5+i*0.48,3.2-height/2-0.025*i,16),Vector3(0.39,height,0.047),
			"cloth" if i%2 else "pale",false,Vector3(0,rng.randf_range(-0.2,0.2),-0.05))
	for z in [15.5,19.5,22.5]:
		box("Transom",Vector3(3.14,2.42,z),Vector3(0.1,0.27,0.77),"lamp",false)
		box("Handle",Vector3(3.19,1.04,z+0.31),Vector3(0.115,0.06,0.18),"pale",false)
		for i in 5:
			box("Slot",Vector3(3.135,0.22+i*0.055,z),Vector3(0.016,0.031,0.55),"dark",false)
	for i in 4:
		box("Boot",Vector3(3.47,0.14,16.45+i*0.21),Vector3(0.22,0.28,0.145),"rubber",false)
	pipe(Vector3(-11,3.48,26),Vector3(6.6,3.48,26),0.24,"iron")
	pipe(Vector3(-11,3.48,26),Vector3(-11,3.48,39.8),0.24,"iron")
	pipe(Vector3(24.28,2.64,12),Vector3(24.28,2.64,58),0.24,"iron")
	for i in 6:
		box("OldEntrance",Vector3(-10,-4-i*6,45.95),Vector3(2.2,3.72,0.075),"dark",false)
		box("Lintel",Vector3(-10,-2.1-i*6,45.93),Vector3(3.8,0.1,0.12),"pale",false)
		box("Guide",Vector3(-7.1,-3-i*6,44),Vector3(0.06,0.22,1.48),"cold",false)

func _machinery() -> void:
	section("SortingLine")
	for j in 7:
		var bank := get_node("Sorting/FileBank%d" % j) as Node3D
		for i in 6:
			var at := bank.position + Vector3(-0.827,i*0.46-1.18,0)
			box("Drawer",at,Vector3(0.054,0.39,2.1),"dark",false)
			box("Tag",at-Vector3.RIGHT*0.04,Vector3(0.025,0.115,0.26),"pale",false)
	box("Conveyor",Vector3(3.05,-39.89,68.4),Vector3(1.6,0.08,12.8),"dark",false)
	for i in 5:
		boxes.append(box("Freight",Vector3(3.05,-39.64,64+i*2),Vector3(0.78,0.42,0.65),"paper",false))
	scanner = _actor("Scanner",SCANNER,Vector3(4.7,-37.1,68.1),-PI/2,"Drone_Hover_Scan")
	# Use the carrier's real pickup/set-down cycle when the shipping rig is installed.
	if ResourceLoader.exists(PORTER):
		var base: Node3D = load("res://addons/megapost_carrier/Carrier.tscn").instantiate()
		if base:
			freight = base
			freight.position = Vector3(15.7,-42,58)
			if mirrored:
				freight.basis = Basis.FLIP_Z
			group.add_child(freight)
			var cargo: Node3D = load("res://addons/megapost_carrier/FreightCassette.tscn").instantiate()
			group.add_child(cargo)
			cargo.global_transform = freight.dock_transform()
			freight.motion_finished.connect(_next_load.bind(cargo))
			freight.pick_up(cargo)
	else:
		_actor("Porter",PORTER,Vector3(16,-42,58),0)
	box("Plinth",Vector3(18.5,-41.78,62.8),Vector3(6,0.44,0.79),"iron")
	drive = box("Sleeve",Vector3(31,-40.85,70.88),Vector3(0.78,0.25,0.16),"rubber",false)
	pipe(Vector3(24,-40.85,70.95),Vector3(42,-40.85,70.95),0.092,"iron")

func _next_load(motion: StringName, cargo: Node3D) -> void:
	match motion:
		&"Pickup": freight.walk_cycles(1,trip)
		&"Carry": freight.set_down()
		&"SetDown":
			cargo.global_transform = freight.dock_transform()
			trip = -trip
			freight.pick_up(cargo)

func _far_span() -> void:
	group = $FreightBridge
	for i in 12:
		var x := 8.8 + i*7.47
		box("Web",Vector3(x,-34.6,117),Vector3(8.94,0.34,0.44),"pale",true,Vector3(0,0,0.58 if i%2 else -0.58))
		box("Access",Vector3(x,-35.87,116.52),Vector3(0.9,2.21,0.16),"iron",false)
		box("Lamp",Vector3(x,-34.67,116.49),Vector3(0.76,0.08,0.14),"cold",false)
	carriage = box("Cabin",Vector3(46,-35.715,114.55),Vector3(4,2.55,2.6),"pale",false)
	group = carriage
	box("Door",Vector3(-0.35,-0.29,-1.34),Vector3(1.06,1.96,0.065),"iron",false)
	box("Transom",Vector3(-0.35,0.5,-1.39),Vector3(0.94,0.23,0.045),"lamp",false)
	box("Window",Vector3(0.96,0.28,-1.31),Vector3(1.12,0.94,0.06),"lamp",false)
	section("SuspendedStreet")
	for layer in 2:
		var y := -18.0 + layer*26
		box("Mass",Vector3(47,y,124),Vector3(129,2.4,11),"wall")
		pipe(Vector3(-16,y-3,120),Vector3(111,y-3,120),1.56,"iron")
		for j in 13:
			var x := -11.0 + j*10
			box("Cell",Vector3(x,y+3.2,123),Vector3(9.7,4,7.5),"iron",false)
			box("Slot",Vector3(x,y+3.4,119.2),Vector3(7.8,1.43,0.2),"dark",false)
			if rng.randf()<0.45:
				box("Light",Vector3(x,y+3.85,119.07),Vector3(3.24,0.12,0.088),"lamp",false)
	# Bearing and lower cable trays connect the rib cluster to the cantilever.
	box("Keel",Vector3(13,-46,12),Vector3(9,92,19),"wall")
	box("Trunk",Vector3(13,-50,60),Vector3(10,13,117),"wall")
	box("Collector",Vector3(52,-90,115),Vector3(118,6,14),"dark")
	box("UpperSlab",Vector3(49,19,87),Vector3(134,5,86),"wall")
	for x in [1.2,95.3]:
		pipe(Vector3(x,-88,110),Vector3(x,18,110),1.18,"iron")
		for i in 9:
			box("Bracket",Vector3(x,-82+i*11,112),Vector3(2.75,1.1,6.7),"pale",false)

func _pump() -> void:
	section("Pump")
	pipe(Vector3(96.8,-28,55),Vector3(96.8,-16,55),0.84,"oxide")
	for i in 4:
		var x := 99.0+i*0.35
		cables.append(pipe(Vector3(x,-28,55),Vector3(x,-17,55),0.113,"rubber"))
	cables.append(pipe(Vector3(100.7,-28,55),Vector3(100.7,-17,55),0.103,"rubber"))
	box("Guard",Vector3(100,-23,54.45),Vector3(3,8,0.1),"glass",false)
	box("Plinth",Vector3(106,-26.05,54.9),Vector3(3,0.9,3),"iron")
	box("Pier",Vector3(104.98,-24.4,54.5),Vector3(1.16,8,1.35),"wall")
	warden = _actor("781",WARDEN,Vector3(106,-25.6,54.9),PI)
	var skeletons := warden.find_children("*","Skeleton3D",true,false)
	if not skeletons.is_empty():
		head = skeletons[0]
		head_idx = head.find_bone("Head")
		var mixer := warden.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
		mixer.play("Idle")
		mixer.advance(0.4)
		mixer.pause()
		if head_idx>=0:
			rest = head.get_bone_pose_rotation(head_idx)
	box("Shortcut",Vector3(72,-37,98),Vector3(28,0.35,1.3),"iron")
	for x in [58.5,85.5]:
		box("Pylon",Vector3(x,-42.5,98.2),Vector3(2,33,2.6),"wall")
	if ResourceLoader.exists(COURIER):
		runner = load("res://player/CourierAvatar.gd").new()
		group.add_child(runner)
		runner.rotation.y = -PI/2
		runner.play_clip("Sprint")
	else:
		runner = _actor("Courier",COURIER,Vector3.ZERO,PI/2)
	runner.hide()

func animate_quarter(p: Vector3, t: float, dt: float, order: Node) -> void:
	carriage.position.x = 48+35*sin(t*0.12)
	for i in boxes.size():
		boxes[i].position.z = 62.8+fposmod(i*2.3+t*1.23,11.5)
	scanner.position.y = -37.1+0.21*sin(t*1.6)
	drive.position.x = 25+fposmod(t*1.4,16)
	var repair := smoothstep(8.05,8.47,order.elapsed)
	wheel.rotation.y = -0.39*(1.0-repair)
	wheel.rotation.x = 1.12*smoothstep(0.54,1.24,t)+2.75*smoothstep(7.72,8.42,t)+TAU*repair
	mug.position.z = 5.32+0.45*smoothstep(15.27,15.81,t)
	if clerk_look and p.distance_squared_to(Vector3(11,1,5))<225:
		var turn := smoothstep(13.45,15.7,t) if order.state=="counter" else 1.0
		var focus := clampf(atan2(p.z-5.15,maxf(11.45-p.x,0.1)),-0.65,0.65)
		clerk_look.rotation = Vector3(0.06+0.034*sin(t*2.7),lerpf(0.53,focus,turn),-0.058)
		mechanic_look.rotation = Vector3(0.29+0.042*sin(2.2*t),-0.19-0.38*sin(t*0.52),0.027)
	# Four leads on one drive. The fifth still contracts after it stops.
	var cycle := fposmod(t,6.5)
	var pulse := smoothstep(0,0.35,cycle)*(1.0-smoothstep(3.12,3.4,cycle))
	for i in 4:
		cables[i].position.x = 99.0+i*0.35+0.023*sin(t*17)*pulse
	var twitch := smoothstep(3.77,3.93,cycle)*(1.0-smoothstep(3.93,4.26,cycle))
	cables[4].position.x = 100.7+0.041*sin(t*17-1.55)*pulse-0.12*twitch
	if p.x>57 and p.x<80 and p.z>65 and p.y<-36 and order.mark("runner"):
		run_time = 0.0
	if run_time>=0:
		run_time += dt
		runner.visible = run_time<3.7
		runner.position = Vector3(58.75+run_time*7.18,-36.825,98)
		if not runner.visible:
			run_time = -1
	if p.x>97 and p.x<113 and p.z<53 and p.z>47 and p.y<-22 and order.mark("watch"):
		watch_time = 0.0
	if watch_time>=0:
		watch_time += dt
	if order.events.has("watch"):
		var u := watch_time if watch_time>=0 else 12.0
		var yaw := -0.23*smoothstep(0,1.65,u) + 0.42*smoothstep(4.5,6,u)
		var pitch := -0.34*smoothstep(4.5,6,u)
		if head_idx>=0:
			head.set_bone_pose_rotation(head_idx,rest*Quaternion.from_euler(Vector3(pitch,yaw,0)))
