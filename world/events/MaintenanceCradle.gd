extends Node3D
## Hanging service cradle in the existing lift cut. In local space +Z points
## into the wall at 3 m. The gallery ends at -2.6 m. No floor under the car.
const Parts := preload("res://world/city/CityParts.gd")
const METAL := Parts.METAL
const STEEL := Color("#4d5a60")
const BLACK := Color("#273036")
const RIM := Color("#798482")
const LIGHT := Color("#b4d6d9")
const HOLD := 5.6
const RAMP := 1.4
const SPEED := 8.0
const HEAD := 4.54
const EYE := 1.68
const CABLE_X := 3.1
const CABLE_Z := [-0.51,1.69]

var travel:float
var leg:float
var offset:float
var car:=AnimatableBody3D.new()
var lines:=Node3D.new()
var _world:Node
var _local_clock:=0.0

static func build(parent:Node3D,info:Dictionary,roll:int):
	var rig:=new()
	rig.position=info.origin
	rig.basis=Basis(Vector3.UP.cross(info.inward),Vector3.UP,info.inward)
	rig.travel=info.travel
	rig.leg=HOLD+RAMP+rig.travel/SPEED
	rig.offset=(roll%10007)/10007.0*rig.leg*2.0
	rig._assemble()
	parent.add_child(rig)
	return rig

func _assemble() -> void:
	var head:=Parts.new()
	var deck:=Parts.new()
	var wire:=Parts.new()
	_header(head)
	_basket(deck,wire)
	head.commit(self,Vector3.ZERO)
	car.name="Cradle"
	add_child(car)
	deck.commit(car,Vector3.ZERO)
	lines.name="Suspension"
	add_child(lines)
	wire.moving=true
	wire.commit(lines,Vector3.ZERO)
	_move(0.0)

func _header(m:Parts) -> void:
	var h:=travel+HEAD
	# Wall shoes, two cantilever hoists with exposed capstans and return braces.
	for s:float in [-1,1]:
		var x:=s*CABLE_X
		m.box(Vector3(x,h-0.56,2.79),Vector3(1.22,2.52,0.42),BLACK,METAL)
		m.box(Vector3(x,h+0.25,0.68),Vector3(0.78,0.5,3.8),STEEL,METAL)
		m.box(Vector3(x,h+0.56,0.7),Vector3(0.91,0.12,3.62),RIM,METAL)
		m.beam(Vector3(x,h-1.52,2.66),Vector3(x,h+0.09,0.14),0.32,0.34,STEEL,METAL)
		for z:float in CABLE_Z:
			var hub:=Vector3(x,h+0.07,z)
			m.tube(hub-Vector3.RIGHT*0.53,hub+Vector3.RIGHT*0.53,0.435,BLACK)
			for face:float in [-1,1]:
				var end:=hub+Vector3.RIGHT*0.53*face
				m.tube(end,end+Vector3.RIGHT*face*0.13,0.32,RIM)
				m.tube(end+Vector3.RIGHT*face*0.13,end+Vector3.RIGHT*face*0.26,0.14,BLACK)
		# Short fixed ribs along the guide, no moving gate across a jump.
		m.box(Vector3(s*3.81,travel*0.5+1.15,2.8),Vector3(0.25,travel+3.9,0.38),STEEL,METAL)
		for level:float in [0,travel]:
			m.box(Vector3(s*3.83,level+0.93,-2.29),Vector3(0.44,1.86,0.52),BLACK,METAL)
			for j in 3:
				m.box(Vector3(s*3.83,level+1.32+j*0.17,-2.58),Vector3(0.29,0.069,0.06),LIGHT,Parts.LAMP)
	m.box(Vector3(0,h+0.29,-0.91),Vector3(5.42,0.35,0.32),BLACK,METAL)
	m.box(Vector3(0,h+0.23,-1.11),Vector3(2.93,0.117,0.08),LIGHT,Parts.LAMP)

func _basket(m:Parts,wire:Parts) -> void:
	# 1.8 m gap at the shoulders. A central tongue keeps both landings
	# accessible on foot. Its seam touches the main floor at z=-0.8 only.
	_solid(m,Vector3(0,-0.16,0.7),Vector3(6.75,0.32,3.0),RIM,Parts.DECK)
	_solid(m,Vector3(0,-0.14,-1.64),Vector3(1.6,0.28,1.68),STEEL,Parts.DECK)
	m.box(Vector3(0,-0.14,-2.51),Vector3(1.46,0.086,0.06),LIGHT,Parts.LAMP)
	m.box(Vector3(0,-0.49,0.66),Vector3(6.47,0.34,2.76),BLACK,METAL)
	for s:float in [-1,1]:
		m.beam(Vector3(0.64*s,-0.25,-2.37),Vector3(0.64*s,-0.61,-0.54),0.15,0.16,BLACK,METAL)
		m.box(Vector3(s*1.91,-0.172,-0.84),Vector3(1.74,0.084,0.08),LIGHT,Parts.LAMP)
		_solid(m,Vector3(CABLE_X*s,0.32,0.68),Vector3(0.54,0.64,2.89),STEEL)
		for z:float in CABLE_Z:
			var socket:=Vector3(s*CABLE_X,0.64,z)
			m.tube(socket,socket+Vector3.UP*0.81,0.165,BLACK)
			m.tube(socket+Vector3.UP*0.81,socket+Vector3.UP*1.04,0.218,RIM)
			wire.tube(Vector3(socket.x,0,z),Vector3(socket.x,1,z),0.047,BLACK)
		m.tube(Vector3(CABLE_X*s,1.17,-0.49),Vector3(CABLE_X*s,1.17,1.67),0.064,STEEL)
		m.box(Vector3(CABLE_X*s,0.31,-0.806),Vector3(0.41,0.142,0.082),LIGHT,Parts.LAMP)
		for j in 5:
			m.box(Vector3(2.795*s,0.33,-0.35+j*0.46),Vector3(0.07,0.42,0.16),BLACK,METAL)
	# The backboard is low enough to see past while riding down.
	_solid(m,Vector3(0,0.46,2.06),Vector3(5.64,0.92,0.24),BLACK)
	m.tube(Vector3(-2.82,0.96,2.06),Vector3(2.82,0.96,2.06),0.073,RIM)
	for j in 7:
		m.box(Vector3((j-3)*0.79,0.466,1.91),Vector3(0.71,0.63,0.06),STEEL,METAL)

func _solid(m:Parts,at:Vector3,size:Vector3,tint:Color,kind:=METAL) -> void:
	m.box(at,size,tint,kind)
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=size
	shape.position=at
	car.add_child(shape)

func _enter_tree() -> void:
	_world=get_parent()
	while _world!=null and not _world.is_in_group("world_streamer"):
		_world=_world.get_parent()
	if _world!=null: _move(_world.district.seconds)

func _physics_process(delta:float) -> void:
	if is_instance_valid(_world):
		if _world.stream_ready: _move(_world.district.seconds)
	else:
		_local_clock+=delta
		_move(_local_clock)

# Integral of a trapezoidal velocity curve. Re-entry at a different time
# restores the cable payout and the rigid support from one clock sample.
func height_at(clock:float) -> float:
	var phase:=fposmod(clock+offset,leg*2.0)
	var t:=clampf(fposmod(phase,leg)-HOLD,0.0,leg-HOLD)
	var up:=minf(t,RAMP)
	var brake:=maxf(0.0,t-travel/SPEED)
	var rise:=SPEED*((up*up-brake*brake)/(2.0*RAMP)+maxf(0,t-RAMP))
	return rise if phase<leg else travel-rise

func _move(clock:float) -> void:
	var y:=height_at(clock)
	car.position.y=y
	lines.position.y=y+EYE
	lines.scale.y=travel+HEAD-lines.position.y
