extends Node3D
## Entire consist rides on one AnimatableBody3D. Its phase belongs to the
## district, including when this WALK chunk isn't resident.
const Cycle:=preload("res://world/events/DistrictCycle.gd")
const Stock:=preload("res://world/events/FreightStock.gd")
const Line:=Stock.Line
const Parts:=Line.Parts
var q:Dictionary
var deck:=AnimatableBody3D.new()
var signals:Array[Node3D]=[]
var motors:Array[AudioStreamPlayer3D]=[]
var _world:Node
static var _drive:AudioStreamWAV
static var _bell:AudioStreamWAV
var bell:=AudioStreamPlayer3D.new()
var _last:=0.0

static func attach(parent:Node3D,origin:Vector3,route:Dictionary) -> void:
	var train:=new()
	train.q=route
	train.name="Freight_%d_%d_%d_%d"%[route.a.x,route.a.y,route.t,route.side.x]
	train.position=route.origin-origin
	train._assemble()
	parent.add_child(train)

func _assemble() -> void:
	deck.name="SuspendedCars"
	deck.basis=Basis(Vector3.UP.cross(q.z),Vector3.UP,q.z)
	add_child(deck)
	var lamps:=Parts.new()
	Stock.assemble(deck,q,lamps)
	lamps.commit(deck,Vector3.ZERO)
	for i in 2:
		var light:=Node3D.new()
		light.basis=deck.basis
		light.position=q.x*q.stops[i]
		add_child(light)
		signals.append(light)
		var bars:=Parts.new()
		for side:float in [-1,1]:
			bars.box(Vector3(side*4.67,3.182,2.768),Vector3(0.69,0.238,0.124),Stock.WHITE,Parts.LAMP)
			bars.box(Vector3(side*4.67,3.187,4.391),Vector3(0.71,0.262,0.154),Stock.WHITE,Parts.LAMP)
		bars.commit(light,Vector3.ZERO)
		var motor:=AudioStreamPlayer3D.new()
		motor.position=Vector3((2*i-1)*(q.cars>>1)*Line.PITCH,4,0)
		motor.bus=&"Ambience"
		motor.unit_size=19.0
		motor.max_distance=185.0
		deck.add_child(motor)
		motors.append(motor)
	bell.bus=&"Ambience"
	bell.unit_size=12.0
	bell.max_distance=70.0
	bell.volume_db=-10
	deck.add_child(bell)
	bell.position.y=4.96
	_apply(0,Vector3.INF,true)

func _enter_tree() -> void:
	_world=get_parent()
	while _world and not _world.is_in_group(&"world_streamer"): _world=_world.get_parent()
	if _world: _apply(_world.district.seconds,Vector3.INF,true)
	set_physics_process(_world!=null)

func _physics_process(_dt:float) -> void:
	if is_instance_valid(_world) and _world.stream_ready and is_instance_valid(_world.player):
		_apply(_world.district.seconds,_world.player.global_position,false)

static func period(plan:Dictionary) -> float:
	return 60.0 if plan.cars==9 else 45.0

static func phase(plan:Dictionary,clock:float) -> float:
	# A whole number of trips in 180 s. Nearby spans do not all depart together.
	return fposmod(Cycle.phase(plan.centre,clock)+float(plan.roll%10)*6.0,period(plan))

# x = distance on rail, y = signed speed, z = time remaining at this stop.
static func schedule(plan:Dictionary,t:float) -> Vector3:
	var leg:=period(plan)*0.5
	var t0:=fposmod(t,leg)
	var returning:=t>=leg
	var from:float=plan.stops[1 if returning else 0]
	var to:float=plan.stops[0 if returning else 1]
	var dwell:=10.5
	var ramp:=2.0
	var run:=leg-dwell
	var dt:=maxf(t0-dwell,0)
	var a:=minf(dt,ramp)
	var b:=maxf(0,dt-run+ramp)
	var v:=(to-from)/(run-ramp)
	var x:=from+v*((a*a-b*b)/(2.0*ramp)+maxf(dt-ramp,0))
	return Vector3(x,v*(a-b)/ramp,dwell-t0)

func _apply(clock:float,player:Vector3,initial:bool) -> void:
	var t:=phase(q,clock)
	var frame:=schedule(q,t)
	deck.position=q.x*frame.x+q.z*Line.AXLE
	var berth:=int(t>=period(q)*0.5)
	# The two posts are steady for boarding, then flash twice and go dark.
	var left:=frame.z
	for i in 2:
		signals[i].visible=i==berth and (left>2.6 or (left<2.28 and left>1.94) or (left<1.63 and left>1.29))
	var warn:=not initial and left<=2.6 and _last>2.6
	_last=left
	if initial: return
	var here:=to_local(player)-deck.position
	if warn and here.length_squared()<70*70:
		if not _bell: _bell=_sample(true)
		bell.stream=_bell
		bell.play()
	var speed:=absf(frame.y)
	# Traction energises before departure. Fade the looping beds independently
	# at the two ends so a passing head is followed by a quieter tail.
	var gain:=maxf(smoothstep(0,4.2,speed),0.34*(1.0-smoothstep(0,2.4,absf(left))))
	for i in 2:
		var motor:=motors[i]
		var delta:=here-deck.basis*motor.position
		if gain<=0.001 or delta.length_squared()>185*185:
			if motor.playing: motor.stop()
			continue
		motor.volume_db=linear_to_db(gain)-7.5-(2.8 if i==berth else 0.0)
		motor.pitch_scale=0.69+minf(0.6,speed*0.033)+0.05*delta.normalized().dot(q.x)*signf(frame.y)
		if not motor.playing:
			if not _drive: _drive=_sample(false)
			motor.stream=_drive
			motor.play(fposmod(clock+i*0.35,2.0))

static func _sample(signal_only:bool) -> AudioStreamWAV:
	const RATE:=12000
	var data:=PackedByteArray()
	data.resize(4*RATE)
	var rng:=RandomNumberGenerator.new()
	rng.seed=11622
	var low:=0.0
	for i in 2*RATE:
		var t:=i/float(RATE)
		var w:=TAU*t
		low=0.91*low+0.09*rng.randf_range(-1,1)
		var value:float
		if signal_only:
			var u:=t if t<0.65 else t-0.65
			var env:=smoothstep(0.0,0.014,u)*exp(-4.8*u)
			value=env*(0.47*sin(226*w)+0.19*sin(343*w)+0.07*sin(678*w))
		else:
			var joint:=fposmod(t,0.5)
			var clack:=exp(-33*joint)+0.71*exp(-44*absf(joint-0.087))
			var rumble:=0.29*sin(41*w)+0.14*sin(83*w)+0.09*sin(167*w+sin(2*w))
			value=(0.75+0.16*sin(1.5*w))*rumble+low*(0.57+1.55*clack)
		data.encode_s16(i*2,roundi(31000*clampf(value,-1,1)))
	var wave:=AudioStreamWAV.new()
	wave.format=AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate=RATE
	wave.data=data
	if not signal_only:
		wave.loop_mode=AudioStreamWAV.LOOP_FORWARD
		wave.loop_end=2*RATE
	return wave
