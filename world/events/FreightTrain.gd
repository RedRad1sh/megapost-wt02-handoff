extends Node3D
## Owned by the streamer, never by the departing WALK chunk. Each coach
## follows the very same curve that was swept to make the guideway.
const Cycle:=preload("res://world/events/DistrictCycle.gd")
const Stock:=preload("res://world/events/FreightStock.gd")
const Line:=Stock.Line
const Plan:=Line.Plan
const Parts:=Line.Parts
const DWELL:=14.0
const CORNER_SPEED:=16.0
const BEND:=Plan.ARC+80.0
const ACCEL:=5.0
var q:Dictionary
var deck:AnimatableBody3D
var coaches:Array[AnimatableBody3D]=[]
var _skins:Array[Node3D]=[]
var _previous:Array[Transform3D]=[]
var _current:Array[Transform3D]=[]
var signals:Array[Node3D]=[]
var boards:Array[Label3D]=[]
var cabin:=Label3D.new()
var motors:Array[AudioStreamPlayer3D]=[]
var _world:Node
static var _drive:AudioStreamWAV
static var _bell:AudioStreamWAV
var bell:=AudioStreamPlayer3D.new()
var _last:=0.0
var _second:=-1

static func attach(parent:Node3D,route:Dictionary):
	var train:=new()
	train.q=route
	var key:Vector2i=route.terminals[0].a
	train.name="Freight_%d_%d"%[key.x,key.y]
	train.position=route.origin
	train._assemble()
	parent.add_child(train)
	return train

func _assemble() -> void:
	Line.track(self,q)
	var half:=int(q.cars)>>1
	for i in range(-half,half+1):
		var car:=AnimatableBody3D.new()
		car.name="Coach%d"%i
		var lamps:=Parts.new()
		var skin:=Node3D.new()
		skin.name="Livery"
		car.add_child(skin)
		_skins.append(skin)
		Stock.coach(car,q,lamps,i,Vector3.ZERO,skin)
		lamps.moving=true
		lamps.commit(skin,Vector3.ZERO)
		# Allow a capsule to overlap the last few centimetres of the sill.
		var half_width:=Line.WIDTH*0.5+0.27
		car.set_meta(&"coach_bounds",AABB(Vector3(-7.06,0.16,-half_width),Vector3(14.12,10,2*half_width)))
		coaches.append(car)
		add_child(car)
	deck=coaches[half]
	cabin.rotation.y=PI
	cabin.position=Vector3(0,4.58,2.354)
	cabin.font_size=64
	cabin.pixel_size=0.005
	cabin.modulate=Stock.WHITE
	cabin.outline_size=0
	cabin.visibility_range_end=45.0
	_skins[half].add_child(cabin)
	for i in 2:
		var stop:Dictionary=q.terminals[i]
		var light:=Node3D.new()
		light.basis=Basis(stop.x,Vector3.UP,stop.z)
		light.position=stop.origin-q.origin
		add_child(light)
		signals.append(light)
		var bars:=Parts.new()
		for side:float in [-1,1]:
			bars.box(Vector3(side*4.67,3.182,2.768),Vector3(0.69,0.238,0.124),Stock.WHITE,Parts.LAMP)
			bars.box(Vector3(side*4.67,3.187,4.391),Vector3(0.71,0.262,0.154),Stock.WHITE,Parts.LAMP)
		bars.commit(light,Vector3.ZERO)
		var signboard:=Label3D.new()
		var out:=Vector3(stop.side.x,0,stop.side.y)
		signboard.position=stop.entry-q.origin+Vector3.UP*5.15+out*2.29
		signboard.basis=Basis.looking_at(out,Vector3.UP)
		signboard.font_size=64
		signboard.pixel_size=0.009
		signboard.modulate=Stock.WHITE
		signboard.outline_size=0
		signboard.visibility_range_end=110.0
		boards.append(signboard)
		add_child(signboard)
		var motor:=AudioStreamPlayer3D.new()
		motor.position=Vector3.UP*4
		motor.bus=&"Ambience"
		motor.unit_size=19.0
		motor.max_distance=185.0
		coaches[i*half*2].add_child(motor)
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
	if _world.is_in_group(&"world_streamer"):
		_apply(_world.district.seconds,Vector3.INF,true)
	else: _world=null
	set_physics_process(_world!=null)
	set_process(_world!=null and not get_tree().physics_interpolation)
	_previous.clear()
	_current.clear()
	for car in coaches:
		_previous.append(car.transform)
		_current.append(car.transform)

func _physics_process(_dt:float) -> void:
	if is_instance_valid(_world) and _world.stream_ready and is_instance_valid(_world.player):
		# AnimatableBody3D commits the last requested pose at physics sync.
		# Sample that pose, on the same ticks as CourierAvatar, not the next target.
		for i in coaches.size():
			_previous[i]=_current[i]
			_current[i]=coaches[i].transform
		_apply(_world.district.seconds,_world.player.global_position,false)

func _process(_dt:float) -> void:
	var alpha:=clampf(Engine.get_physics_interpolation_fraction(),0.0,1.0)
	# The fallback camera without a loaded first-person rig uses tick poses.
	if is_instance_valid(_world.player) and _world.player.has_method(&"pov_motion_fraction"):
		alpha=_world.player.pov_motion_fraction()
	_present(alpha)

func _present(alpha:float) -> void:
	# Only the skin, lighting strips and destination board move between ticks.
	# Collision shapes and the motor always see the exact fixed-step pose.
	for i in coaches.size():
		var pose:=_current[i]
		_skins[i].transform=pose.inverse()*_previous[i].interpolate_with(pose,alpha)

# Speed, duration and distance of the first acceleration and the final
# deceleration are symmetric in time on the inbound journey.
static func _timing(length:float) -> Vector3:
	var v:=minf(38.0,sqrt(length*ACCEL))
	var coast:=(length-(v*v-0.5*CORNER_SPEED*CORNER_SPEED)/ACCEL)/v
	return Vector3(v,coast,coast+(2*v-CORNER_SPEED)/ACCEL)

static func period(plan:Dictionary) -> float:
	return 2*(DWELL+_timing(plan.turn-40).z+BEND/CORNER_SPEED+_timing(plan.length-plan.turn-Plan.ARC-40).z)

static func phase(plan:Dictionary,clock:float) -> float:
	var cell:=Cycle.zone(plan.origin)
	# Use one clock origin even when crossing sectors. Local cycles wrap at 180 s.
	return fposmod(clock-Cycle.LEAD+cell.x*37+cell.y*71+plan.roll%41,period(plan))

static func _straight(length:float,seg:Vector3,t:float) -> Vector2:
	if t<seg.x/ACCEL: return Vector2(t*t*ACCEL*0.5,t*ACCEL)
	if t<seg.x/ACCEL+seg.y: return Vector2((t-0.5*seg.x/ACCEL)*seg.x,seg.x)
	var dt:=seg.z-t
	return Vector2(length-dt*(CORNER_SPEED+0.5*ACCEL*dt),CORNER_SPEED+ACCEL*dt)

# x = horizontal chainage, y = signed speed, z = time left for boarding.
static func schedule(plan:Dictionary,t:float) -> Vector3:
	var leg:=period(plan)*0.5
	var t0:=fposmod(t,leg)
	var back:=t>=leg
	var left:=DWELL-t0
	if left>=0: return Vector3(plan.length if back else 0.0,0,left)
	var at:=leg-t0 if back else -left
	var a:float=plan.turn-40
	var b:float=plan.length-a-BEND
	var start:=_timing(a)
	var end:=_timing(b)
	var state:Vector2
	if at<start.z: state=_straight(a,start,at)
	elif at<start.z+BEND/CORNER_SPEED: state=Vector2(a+CORNER_SPEED*(at-start.z),CORNER_SPEED)
	else:
		state=_straight(b,end,leg-DWELL-at)
		state.x=plan.length-state.x
	return Vector3(state.x,-state.y if back else state.y,left)

func _apply(clock:float,player:Vector3,initial:bool) -> void:
	var t:=phase(q,clock)
	var frame:=schedule(q,t)
	for i in coaches.size():
		var d:=frame.x+(i-(coaches.size()>>1))*Line.PITCH
		var xf:=Plan.frame(q,d)
		# Pitch about the running shoes, so they stay on the overhead flange.
		xf.origin+=(Vector3.UP-xf.basis.y)*Line.RAIL
		coaches[i].transform=xf
	var berth:=int(t>=period(q)*0.5)
	var left:=frame.z
	for i in 2:
		signals[i].visible=i==berth and (left>2.6 or (left<2.28 and left>1.94) or (left<1.63 and left>1.29))
	# Show the destination tier, not absolute world Y interpreted as a climb.
	var countdown:=ceili(left if left>0 else left+period(q)*0.5-DWELL)
	if initial or _second!=countdown or signf(left)!=signf(_last):
		_second=countdown
		for i in 2:
			var dest:Dictionary=q.terminals[1-i]
			var open:=i==berth and left>0
			var wait:=ceili(left if open else fposmod(i*period(q)*0.5-t,period(q)))
			boards[i].text="М%02d   /   ЯРУС %+d   /   %.1f км\n%s   %d:%02d"%[q.roll%100,dest.t,q.length/1000.0,
				"ОТПРАВЛЕНИЕ" if open else "ПРИБЫТИЕ",wait/60,wait%60]
		var target:Dictionary=q.terminals[1-berth]
		var tier:int=q.terminals[berth].t if left>0 else target.t
		cabin.text="М%02d    /    ЯРУС %+d\n%s   %d:%02d"%[q.roll%100,tier,
			"СТОЯНКА" if left>0 else "ПРИБЫТИЕ",countdown/60,countdown%60]
	var warn:=not initial and left<=2.6 and _last>2.6
	_last=left
	if initial: return
	if warn and player.distance_squared_to(deck.global_position)<70*70:
		if not _bell: _bell=_sample(true)
		bell.stream=_bell
		bell.play()
	var speed:=absf(frame.y)
	var gain:=maxf(smoothstep(0,4.2,speed),0.34*(1.0-smoothstep(0,2.4,absf(left))))
	for i in 2:
		var motor:=motors[i]
		var delta:=player-motor.global_position
		if gain<=0.001 or delta.length_squared()>185*185:
			if motor.playing: motor.stop()
			continue
		motor.volume_db=linear_to_db(gain)-7.5-(2.8 if i==berth else 0.0)
		motor.pitch_scale=0.69+minf(0.6,speed*0.018)+0.05*delta.normalized().dot(motor.global_basis.x)*signf(frame.y)
		if not motor.playing:
			if not _drive: _drive=_sample(false)
			motor.stream=_drive
			motor.play(fposmod(clock+i*0.35,2.0))

# Precompute both samples before the player is released. The lazy paths above
# are still used by isolated scenes and the model export needs neither.
static func prepare_audio() -> void:
	if not _bell: _bell=_sample(true)
	if not _drive: _drive=_sample(false)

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
