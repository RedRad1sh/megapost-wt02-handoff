extends Node3D
## Two travelling winches suspended inside the open upper station. Both LODs
## solve the same pose from the station's district, even across a zone seam.
const Metal := preload("res://world/events/MachineMetal.gd")
const Parts := preload("res://world/city/CityParts.gd")
const Cycle := preload("res://world/events/DistrictCycle.gd")
const U := Vector3.UP
var track:Dictionary
var reach:float
var carriage:Node3D
var load_bay:Node3D
var ropes:MeshInstance3D
var _world:Node

static func attach(parent:Node3D, origin:Vector3, site:Dictionary, near:bool) -> void:
	var lift := new()
	lift.name = "RingHoistA" if site.side>0 else "RingHoistB"
	lift.track = site
	lift.transform = Transform3D(Basis(site.axis,U,site.axis.cross(U)),site.rail-origin)
	# Keep the outer sheave and cables inside the smallest flange of the bore.
	var bore:float = site.bore
	lift.reach = sqrt((bore-5.0)**2-(0.72*bore+2.0)**2)-6.5
	lift._assemble(near)
	parent.add_child(lift)

func _assembly(label:String, near:bool, size:Vector3, center:Vector3) -> Node3D:
	var part:Node3D = AnimatableBody3D.new() if near else Node3D.new()
	part.name = label
	if near:
		var shape := BoxShape3D.new()
		shape.size = size
		var hit := CollisionShape3D.new()
		hit.shape = shape
		hit.position = center
		part.add_child(hit)
	add_child(part)
	return part

func _assemble(near:bool) -> void:
	var mat := Parts.material()
	carriage = _assembly("Trolley",near,Vector3(13,3.35,4),-U*3.175)
	load_bay = _assembly("Freight",near,Vector3(16,12.8,9.6),-U*0.4)
	Metal.part(&"RingDrive",_drive,carriage,mat)
	Metal.part(&"RingHopper",_hopper,load_bay,mat)
	ropes = Metal.part(&"RingCables",_lines,self,mat)
	var lamps := Parts.new()
	lamps.moving = true
	lamps.box(-U*6.96,Vector3(12.8,0.48,1.5),Color("#bfdada"),Parts.LAMP)
	for s:float in [-1,1]:
		lamps.box(Vector3(0,3.6,s*4.88),Vector3(9.3,0.83,0.28),Color("#b1cdcf"),Parts.LAMP)
	lamps.commit(load_bay,Vector3.ZERO)
	place(0.0)

static func _drive(m:Metal) -> void:
	m.panel(-U*2.28,Vector3(13,1.56,4),Metal.IRON,0.18)
	for s:float in [-1,1]:
		m.rod(Vector3(s*5.2,-3.8,-2),Vector3(s*5.2,-3.8,2),1.05,Metal.PLATE)
		for z:float in [-1,1]:
			m.rod(Vector3(s*5.2,-3.8,z*2),Vector3(s*5.2,-3.8,z*2.15),0.64,Metal.INK)
	m.panel(-U*3.6,Vector3(6.8,1.63,3.55),Metal.INK,0.21)

static func _lines(m:Metal) -> void:
	for x:float in [-5.2,5.2]:
		for z:float in [-1.58,1.58]:
			m.rod(Vector3(x,0,z),Vector3(x,-1,z),0.23,Metal.INK,10)

static func _hopper(m:Metal) -> void:
	m.panel(-U*0.26,Vector3(15.25,11.3,9.58),Metal.ENAMEL,0.75)
	m.panel(U*5.38,Vector3(16,1.24,9.6),Metal.PLATE,0.2)
	m.panel(-U*5.93,Vector3(16,1.74,9.6),Metal.INK,0.33)
	for s:float in [-1,1]:
		m.panel(Vector3(0,-0.9,s*4.8),Vector3(10.2,6.2,0.31),Metal.IRON,0.08)
		for i in 7:
			m.panel(Vector3(0,1.25-i*0.72,s*5.04),Vector3(9.26,0.36,0.33),Metal.SEAL,0.06)
		for x:float in [-6.1,6.1]:
			m.panel(Vector3(x,0,s*4.71),Vector3(1.04,10.4,0.84),Metal.PALE,0.12)
		m.turned(Vector3(s*7.48,0,0),Vector3.RIGHT*s,[[0,3.2],[0.34,3.2],[0.46,2.9],[0.6,2.9]],Metal.IRON)
		m.rod(Vector3(s*8,0,0),Vector3(s*8.3,0,0),1.82,Metal.INK)

func _enter_tree() -> void:
	_world = get_parent()
	while _world!=null and not _world.is_in_group(&"world_streamer"):
		_world = _world.get_parent()
	set_physics_process(_world!=null)
	if _world!=null: place(_world.district.seconds)

func _physics_process(_dt:float) -> void:
	if is_instance_valid(_world) and _world.stream_ready: place(_world.district.seconds)

func place(clock:float) -> void:
	var side:float = track.side
	var period := 45.0 if side>0 else 60.0
	var t := fposmod(Cycle.phase(track.center,clock)+(0.0 if side>0 else 11.0),period)/period
	# Lift, cross the throat, pay out, wait. The return reverses the sequence.
	var leg := t if t<0.5 else 1.0-t
	var x := side*reach*(2.0*smoothstep(0.13,0.37,leg)-1.0)
	var drop := 59.0-24.0*(smoothstep(0.015,0.13,leg)-smoothstep(0.37,0.485,leg))
	carriage.position = Vector3(x,0,0)
	load_bay.position = Vector3(x,-drop,0)
	# Near bodies apply at physics sync. Match their actual pose for the lines.
	ropes.position = Vector3(carriage.position.x,-3.8,0)
	ropes.scale.y = -load_bay.position.y-6.0-3.8
