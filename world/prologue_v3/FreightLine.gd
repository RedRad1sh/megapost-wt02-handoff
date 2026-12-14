extends RefCounted
## A single cassette is tracked from the intake shutter to the upper transfer.
## All positions are in the quarter frame. The rig alone owns the load in transit.
const CASSETTE := preload("res://addons/megapost_carrier/FreightCassette.tscn")
const PORTER := "res://addons/megapost_carrier/Porter.glb"
const A := Vector3(9.5,-43.55,81.7)
const DOCK := Vector3(-3.406801,1.256168,0)
const RUN := 3 * 1.136
const FEED := -39.9
const DROP_Z := 74.6
const SCAN_Z := 63.0
const RISE := 22.0
enum Stage { FEEDING, LOWERING, ALIGNING, PICKING, CROSSING, RELEASING, DISPATCH, RESET }
var stage := Stage.FEEDING
var elapsed := 0.0
var clock := 0.0
var cycles := 0
var q: Node3D
var porter: Node3D
var cassette: Node3D
var lower: Node3D
var upper: Node3D
var scanner: Node3D
var stripe: Node3D
var lens: OmniLight3D
var shoe: Node3D
var origin: Basis
var native := false
var scanned := false
var sound := preload("res://world/prologue_v3/Sound.gd").new()

func build(room: Node3D, drone: Node3D, use_model := true) -> void:
	q = room
	scanner = drone
	# Local -X faces the line. Give the carrier a proper world rotation even
	# when the city planner has reflected the whole quarter.
	origin = Basis(Vector3.LEFT,Vector3.UP,Vector3.BACK if q.mirrored else Vector3.FORWARD)
	native = use_model and ResourceLoader.exists(PORTER)
	if native:
		# This is a single close-up rig. No dependency on the city's baked LODs.
		porter = load("res://addons/megapost_carrier/Carrier.gd").new()
		var rig := (load(PORTER) as PackedScene).instantiate()
		rig.name = "Rig"
		porter.add_child(rig)
		porter.playback_rate = 1.7
		porter.motion_finished.connect(_finished)
	else:
		porter = Node3D.new()
	porter.name = "TransferCarrier"
	porter.transform = Transform3D(origin,A)
	q.group.add_child(porter)
	# Advance the rig on the same pausable clock as the conveyors.
	porter.set_physics_process(false)
	if not native:
		_build_backup()
	cassette = CASSETTE.instantiate()
	cassette.transform = Transform3D(origin,A+DOCK)
	q.group.add_child(cassette)
	lower = _table("FeedLift",5.06,DROP_Z,FEED)
	upper = _table("DispatchLift",5.06-RUN,A.z,A.y)
	# The horizontal beam is above eye level. Fold it down the sides of
	# the six-metre case so a courier below can see the code pass the reader.
	stripe = q.box("OpticalSweep",Vector3.ZERO,Vector3(2.12,0.038,0.06),"cold",false)
	var station: Node3D = q.group
	q.group = stripe
	for side in [-1,1]:
		q.box("ReadLine",Vector3(side*1.06,-0.929,0),Vector3(0.032,1.87,0.056),"cold",false)
	q.group = station
	lens = OmniLight3D.new()
	lens.light_color = Color("bde6ef")
	lens.omni_range = 2.4
	q.group.add_child(lens)
	advance(0.0)

func _table(id: String,x: float,z: float,y: float) -> Node3D:
	var parent: Node3D = q.group
	var table := Node3D.new()
	table.name = id
	table.position = Vector3(x,y,z)
	parent.add_child(table)
	q.group = table
	q.box("Platen",Vector3(0,-0.23,0),Vector3(2.45,0.46,6.91),"iron",false)
	for s in [-1,1]:
		q.box("Sill",Vector3(s*1.17,-0.4,0),Vector3(0.2,0.67,6.9),"dark",false)
		q.box("Lip",Vector3(0,-0.21,s*3.455),Vector3(2.47,0.18,0.048),"pale",false)
		q.box("RunningLight",Vector3(0,-0.21,s*3.49),Vector3(1.52,0.063,0.035),"cold",false)
	q.group = parent
	return table

func _switch(next: Stage) -> void:
	stage = next
	elapsed = 0.0

func _finished(clip: StringName) -> void:
	match clip:
		&"Pickup":
			_switch(Stage.CROSSING)
			porter.walk_cycles(3,1)
		&"Carry":
			_switch(Stage.RELEASING)
			porter.set_down()
		&"SetDown":
			_switch(Stage.DISPATCH)
			porter.walk_cycles(3,-1)

func _read_head() -> void:
	var reading := stage==Stage.FEEDING and absf(cassette.position.z-SCAN_Z)<2.78
	stripe.visible = reading
	stripe.position = Vector3(5.06,FEED+2.205,SCAN_Z)
	lens.position = stripe.position+Vector3.UP*0.49
	lens.visible = reading
	if reading and not scanned:
		scanned = true
		sound.play(q,stripe.position,"scan",-5,21)
	if stage==Stage.FEEDING:
		scanner.position.z = clampf(cassette.position.z,61.5,64.5)
	var direction: Vector3 = Vector3(5.06,FEED+2.06,SCAN_Z)-scanner.position
	scanner.basis = Basis.looking_at(direction,Vector3.UP,true)

func update_for_courier(p: Vector3,dt: float) -> void:
	# Cue the first load at the vestibule. After that it runs independently,
	# even when the courier backtracks or explores the observation deck.
	if clock==0 and (p.y > -36 or p.z<52.6 or p.z>94 or p.x < -17 or p.x>22):
		return
	advance(dt)

func advance(dt: float) -> void:
	clock += dt
	elapsed += dt
	if native:
		porter._physics_process(dt)
	var at := A+DOCK
	match stage:
		Stage.FEEDING:
			cassette.position = Vector3(at.x,FEED+DOCK.y,lerpf(49.8,DROP_Z,minf(1,elapsed/8.0)))
			if elapsed>=8.0:
				_switch(Stage.LOWERING)
		Stage.LOWERING:
			lower.position.y = lerpf(FEED,A.y,smoothstep(0.0,2.1,elapsed))
			cassette.position.y = lower.position.y+DOCK.y
			if elapsed>=2.1:
				_switch(Stage.ALIGNING)
		Stage.ALIGNING:
			cassette.position.z = lerpf(DROP_Z,A.z,smoothstep(0.0,2.5,elapsed))
			if elapsed>=2.5:
				if not native or porter.pick_up(cassette):
					_switch(Stage.PICKING)
		Stage.PICKING,Stage.CROSSING,Stage.RELEASING:
			lower.position.y = move_toward(lower.position.y,FEED,dt*1.6)
			if not native:
				_backup_transfer()
		Stage.DISPATCH:
			var u := smoothstep(0.0,7.5,elapsed)
			upper.position.y = A.y+RISE*u
			cassette.position.y = upper.position.y+DOCK.y
			if not native:
				porter.position.x = A.x-RUN*(1.0-u)
			if u>=1 and (not native or porter.motion==&"Idle"):
				# The ceiling shutter conceals the load before it is recycled.
				cassette.hide()
				cycles += 1
				_switch(Stage.RESET)
		Stage.RESET:
			upper.position.y = A.y+RISE*(1.0-smoothstep(0.0,6.5,elapsed))
			if elapsed>=6.5:
				porter.position = A
				cassette.transform = Transform3D(origin,Vector3(at.x,FEED+DOCK.y,49.8))
				cassette.show()
				scanned = false
				_switch(Stage.FEEDING)
	scanner.position.y = -35.95+0.12*sin(clock*1.9)
	if stage!=Stage.FEEDING:
		scanner.position.z = move_toward(scanner.position.z,61.5,dt*1.45)
	_read_head()

# Asset-free projects use a transfer trolley with the same reach and stations.
func _build_backup() -> void:
	var parent: Node3D = q.group
	q.group = porter
	q.box("Bogie",Vector3(0,0.61,0),Vector3(3.9,1.22,5.6),"dark",false)
	q.box("Cab",Vector3(0,3.8,0),Vector3(3.22,2.9,4.94),"iron",false)
	q.box("Clerestory",Vector3(0,4.12,0),Vector3(3.26,0.69,5.02),"glass",false)
	for s in [-1,1]:
		q.box("Post",Vector3(0,2.6,s*2.52),Vector3(1.1,5.2,0.56),"pale",false)
	shoe = Node3D.new()
	porter.add_child(shoe)
	q.group = shoe
	for s in [-1,1]:
		q.box("Yoke",Vector3(2.15,1.45,s*2.62),Vector3(2.12,0.48,0.46),"iron",false)
		q.box("Magnet",Vector3(3.15,1.25,s*2.62),Vector3(0.5,1.2,0.51),"dark",false)
	q.group = parent

func _backup_transfer() -> void:
	var f := smoothstep(0.0,2.0,elapsed)
	if stage==Stage.CROSSING:
		porter.position.x = A.x-RUN*smoothstep(0,7.5,elapsed)
		if elapsed>=7.5:
			_switch(Stage.RELEASING)
	elif stage==Stage.PICKING:
		shoe.position.y = f*1.55
		if f>=1:
			_switch(Stage.CROSSING)
	else:
		shoe.position.y = (1.0-f)*1.55
		if f>=1:
			_switch(Stage.DISPATCH)
	cassette.position = porter.position + DOCK + Vector3.UP*shoe.position.y
