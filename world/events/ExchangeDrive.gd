extends Node3D
## Two opposing pairs of sliding decks. An apron must first drop below
## the lintel of its pocket before the rack is allowed to translate.
const Site:=preload("res://world/events/ExchangeSite.gd")
const Parts:=Site.Parts
const Cycle:=preload("res://world/events/DistrictCycle.gd")
const Metal:=preload("res://world/events/MachineMetal.gd")
const LEG:=45.0
const MOVE:=9.0
const WARNING:=5.0
const START:=LEG-MOVE
const WARN:=START-WARNING
const DROP:=0.78
var q:Dictionary
var decks:Array[AnimatableBody3D]=[]
var drums:Array[MeshInstance3D]=[]
var weights:Array[MeshInstance3D]=[]
var shoes:Array[MeshInstance3D]=[]
var lights:Array[Node3D]=[]
var drive:=AudioStreamPlayer3D.new()
var callout:=AudioStreamPlayer3D.new()
var _world:Node
var cursor:=0.0
var held:=false
var _offset:=false
var _last:=0.0
static var _motor:AudioStreamWAV
static var _signal:AudioStreamWAV

static func attach(parent:Node3D,origin:Vector3,site:Dictionary) -> void:
	var link:=new()
	link.name="Exchange_%d_%d_%d_%d"%[site.a.x,site.a.y,site.t,site.s.x]
	link.q=site
	link.transform=Transform3D(Basis(site.x,Vector3.UP,site.z),site.origin-origin)
	link.assemble()
	parent.add_child(link)

func assemble() -> void:
	for lane in 2:
		var bars:=Parts.new()
		var lamp:=Node3D.new()
		add_child(lamp)
		lights.append(lamp)
		for s:float in [-1,1]:
			_leaf(lane,s)
			_indicators(bars,lane,s)
		bars.commit(lamp,Vector3.ZERO)
	_mechanism()
	if not _signal: _signal=_sound(true)
	if not _motor: _motor=_sound(false)
	for player in [drive,callout]:
		player.bus=&"Ambience"
		player.position=Vector3(0,1.6,15)
		player.unit_size=21
		player.max_distance=125
		player.volume_db=-8
		add_child(player)
	drive.stream=_motor
	callout.stream=_signal
	_pose(0)

func leaf_parts(lane:int,s:float) -> Parts:
	var r:float=q.reach
	var span:=r-(Site.GAP if lane else 0.015)
	var width:=4.38 if lane else 5.88
	var skin:=Parts.new()
	var length:=span-0.015
	var x:=s*(span+0.015)*0.5
	skin.box(Vector3(x,-0.31,0),Vector3(length,0.62,width),Site.STEEL,Parts.DECK)
	skin.box(Vector3(x,-0.84,0),Vector3(length-0.14,0.44,width-0.32),Site.DARK,Parts.METAL)
	# Two steel tails remain in the slide bearings even with the outer gaps.
	for d:float in [-1,1]:
		var v:=d*(width/2-0.61)
		skin.box(Vector3(s*(r+2.61)*0.5,-1.49,v),Vector3(r+2.15,0.86,0.85),Site.STEEL,Parts.METAL)
		skin.box(Vector3(x,-0.36,d*(width/2+0.053)),Vector3(length-0.24,0.29,0.106),Site.RIM,Parts.METAL)
		for i in 3:
			skin.box(Vector3(s*(0.38+i*0.34),-0.088,v),Vector3(0.14,0.23,0.53),Site.COLD,Parts.LAMP)
		for i in int(floorf((span-1.6)/2.1)):
			var a:=s*(1.65+2.1*i)
			skin.box(Vector3(a,-0.055,v),Vector3(1.98,0.134,0.26),Site.RIM,Parts.METAL)
			skin.box(Vector3(a,-1.22,0),Vector3(0.34,0.32,width-2.07),Site.DARK,Parts.METAL)
	return skin

func _leaf(lane:int,s:float) -> void:
	var body:=AnimatableBody3D.new()
	var skin:=leaf_parts(lane,s)
	var top:=Parts.draw_transform(skin.boxes.front())
	var size:=top.basis.get_scale()
	skin.commit(body,Vector3.ZERO)
	var hit:=CollisionShape3D.new()
	var slab:=BoxShape3D.new()
	slab.size=Vector3(size.x,1.06,size.z)
	hit.shape=slab
	hit.position=Vector3(top.origin.x,-0.53,0)
	body.add_child(hit)
	decks.append(body)
	add_child(body)

func _indicators(bars:Parts,lane:int,s:float) -> void:
	var r:float=q.reach
	var z:=Site.UPPER if lane else Site.LOWER
	var y:=lane*Site.RISE
	var half:=2.0 if lane else 2.72
	for d:float in [-1,1]:
		for i in 4:
			bars.box(Vector3(s*(r+0.44+i*0.73),y+0.014,z+d*half),Vector3(0.46,0.028,0.11),Site.COLD,Parts.LAMP)
	# Visible from the branch point before the player commits to the stairs.
	var at:=2*r+7.6
	bars.box(Vector3(s*at,0.016,z),Vector3(0.2,0.032,2.76),Site.COLD,Parts.LAMP)
	bars.box(Vector3(s*(r-0.027),y-0.23,z),Vector3(0.054,0.14,half*1.87),Site.COLD,Parts.LAMP)
	var head:=2*r+4.0
	if lane:
		# Ascending steps on the marker echo the lit stair string.
		for i in 4:
			bars.box(Vector3(s*(head+0.31),2.49+0.37*i,14.99+0.33*i),Vector3(0.10,0.32,0.235),Site.COLD,Parts.LAMP)
		for i in 9:
			var u:=(i+0.5)/9.0
			bars.box(Vector3(s*(head+7.2*u),4.46-4*u,16.543),Vector3(0.37,0.107,0.066),Site.COLD,Parts.LAMP)
	else:
		bars.box(Vector3(s*(head+0.31),1.67,15.43),Vector3(0.1,0.19,1.16),Site.COLD,Parts.LAMP)
		for i in 4:
			bars.box(Vector3(s*(head+3.2+i*1.34),0.015,z-2.41),Vector3(0.85,0.03,0.117),Site.COLD,Parts.LAMP)

func phase(clock:float) -> float:
	return fposmod(Cycle.phase(q.origin,clock)+9*(q.roll%5),2*LEG)

# Fraction of stroke in the sleeve and fraction of vertical lowering.
static func stroke(t:float,lane:int) -> Vector2:
	var dt:=fposmod(t-lane*LEG,2*LEG)
	if dt<=START: return Vector2.ZERO
	if dt>=LEG and dt<=LEG+START: return Vector2.ONE
	var u:=dt-START if dt<LEG else 2*LEG-dt
	return Vector2(smoothstep(1.25,MOVE,u),smoothstep(0,1.25,u))

func _pose(t:float) -> void:
	for lane in 2:
		var state:=stroke(t,lane)
		var travel:float=state.x*(q.reach+0.16)
		weights[lane].position.y=0.15+6.18*state.x
		for i in 2:
			var s:=2*i-1
			decks[lane*2+i].position=Vector3(s*travel,lane*Site.RISE-DROP*state.y,Site.UPPER if lane else Site.LOWER)
			drums[lane*2+i].rotation.z=s*travel/1.08
			for side in 2:
				shoes[lane*4+i*2+side].position.y=lane*Site.RISE-DROP*state.y
		var local:=fposmod(t-lane*LEG,2*LEG)
		lights[lane].visible=local<WARN or (local<START and fposmod(local-WARN,1.0)<0.42)

func _enter_tree() -> void:
	_world=get_parent()
	while _world and not _world.is_in_group(&"world_streamer"): _world=_world.get_parent()
	set_physics_process(_world!=null)
	if not _world: return
	_last=_world.district.seconds
	cursor=phase(_last)
	held=false
	_offset=false
	# If a save or a streaming boundary restores a courier on the span,
	# restore the supporting pair before the first physics tick.
	if is_instance_valid(_world.player):
		var p:=to_local(_world.player.global_position)
		for lane in 2:
			if absf(p.x)<q.reach and _near(p,lane):
				cursor=lane*LEG+WARN
				held=true
				_offset=true
	_pose(cursor)

func _near(p:Vector3,lane:int) -> bool:
	var z:=Site.UPPER if lane else Site.LOWER
	var y:=lane*Site.RISE
	return absf(p.x)<q.reach+1.9 and absf(p.z-z)<(3.1 if lane else 3.8) and p.y>y-2.2 and p.y<y+4.9

func _physics_process(_delta:float) -> void:
	if not is_instance_valid(_world) or not _world.stream_ready or not is_instance_valid(_world.player): return
	advance(_world.district.seconds,to_local(_world.player.global_position))

func advance(clock:float,p:Vector3) -> void:
	var dt:=maxf(clock-_last,0.0)
	_last=clock
	var prev:=cursor
	var lane:=int(prev>=LEG)
	var local:=prev-lane*LEG
	var target:=phase(clock)
	var before:=held
	held=false
	# A late jump onto an already moving apron must not carry the courier
	# into its sleeve. Keep both lanes dark and brake at the current pose.
	var late:bool=local>START and absf(p.x)<q.reach-0.04 and _near(p,lane)
	var pinch:=local>START and absf(p.x)<1.25 and _near(p,1-lane) and p.y<(1-lane)*Site.RISE-0.81
	if late or pinch:
		held=true
		_offset=true
	elif local<=START and local+dt>=WARN and _near(p,lane):
		# Keep both feet and the entire landing still. Replay the full
		# warning once clear, including when the player turns around.
		held=true
		_offset=true
		cursor=lane*LEG+WARN
	else:
		cursor=fposmod(prev+dt,2*LEG) if _offset else target
		# Rejoin the district only when both poses are identical and idle.
		if _offset and fposmod(cursor,LEG)<WARN:
			if int(cursor>=LEG)==int(target>=LEG) and fposmod(target,LEG)<WARN:
				_offset=false
				cursor=target
			else:
				# Long holds can leave the clocks half a cycle apart. Extend
				# this dwell until the district catches up to the same deck.
				cursor=floorf(cursor/LEG)*LEG
	var u:=fposmod(cursor,LEG)
	# While parked, avoid waking all four physics bodies every tick.
	if u>=WARN or local>=WARN or lane!=int(cursor>=LEG): _pose(cursor)
	if held and u<=START: lights[lane].visible=true
	var close_by:=p.distance_squared_to(drive.position)<125*125
	if close_by and not held and u>=WARN and u<START and (before or local<WARN):
		callout.play()
	if close_by and u>START and not held:
		drive.pitch_scale=0.68+0.41*sin(PI*(u-START)/MOVE)
		if not drive.playing: drive.play(fposmod(u-START,2.0))
	elif drive.playing: drive.stop()

func _mechanism() -> void:
	var mat:=Parts.material()
	for lane in 2:
		var dir:=1.0 if lane else -1.0
		for s:float in [-1,1]:
			var foundation:=Vector3((q.reach+1.55)*s,2.45+lane*3.66,16.55 if lane else 14.05)
			var frame:=Metal.part(&"ExchangeGearbox",_bearing,self,mat)
			frame.position=foundation
			if not lane: frame.rotation.y=PI
			var wheel:=Metal.part(&"ExchangePinion",_pinion,self,mat)
			wheel.position=foundation+Vector3.BACK*0.39*dir
			if not lane: wheel.rotation.y=PI
			drums.append(wheel)
			# The rear of each rack stays on a jack even with the 2.7 m
			# jump open. The jack follows only the vertical part of the stroke.
			for d:float in [-1,1]:
				var z:=Site.UPPER+1.58*d if lane else Site.LOWER+2.33*d
				var base:=Vector3(s*(q.reach+1.23),lane*Site.RISE,z)
				Metal.part(&"ExchangeCylinder",_cylinder,self,mat).position=base
				var shoe:=Metal.part(&"ExchangeShoe",_shoe,self,mat)
				shoe.position=base
				shoes.append(shoe)
	# Fin banks sit below the pipe gallery, outside both lanes.
	for s:float in [-1,1]:
		var counter:=Metal.part(&"ExchangeBallast",_ballast,self,mat)
		counter.position=Vector3(Site.hoist_x(q,s)*s,0,23.8)
		weights.append(counter)
		for i in 3:
			var vent:=Metal.part(&"ExchangeOilCooler",_cooler,self,mat)
			vent.position=Vector3(s*(q.reach+5.35+i*2.18),2.14,14.78)
			vent.rotation.y=PI

static func _cylinder(m:Metal) -> void:
	m.turned(Vector3.ZERO,Vector3.UP,[[-3.48,0.63],[-3.32,0.63],[-3.27,0.49],
		[-3.08,0.49],[-3.04,0.55],[-2.99,0.55]],Metal.IRON,24)

static func _shoe(m:Metal) -> void:
	m.rod(Vector3.DOWN*3.05,Vector3.DOWN*2.12,0.31,Metal.ZINC,24)
	m.panel(Vector3.DOWN*2.04,Vector3(1.82,0.24,1.05),Metal.PLATE,0.039)
	for d:float in [-1,1]:
		m.panel(Vector3(0,-1.81,d*0.49),Vector3(1.56,0.22,0.116),Metal.INK,0.024)

static func _ballast(m:Metal) -> void:
	m.panel(Vector3.ZERO,Vector3(3.22,3.06,0.87),Metal.INK,0.12)
	for i in 5:
		m.panel(Vector3(0,-1.05+i*0.526,0.39),Vector3(3.33,0.48,0.34),Metal.PLATE,0.046)
	for d:float in [-1,1]:
		m.panel(Vector3(1.21*d,0,0.593),Vector3(0.22,2.83,0.147),Metal.IRON)
		for h:float in [-1,1]:
			var at:=Vector3(1.21*d,1.21*h,0.65)
			m.rod(at,at+Vector3.BACK*0.08,0.067,Metal.ZINC,6)
			m.panel(Vector3(1.69*d,h*1.14,0),Vector3(0.21,0.48,0.62),Metal.ZINC)

static func _bearing(m:Metal) -> void:
	m.panel(Vector3(0,0,0.045),Vector3(2.79,2.9,0.22),Metal.INK,0.085)
	m.turned(Vector3.ZERO,Vector3.BACK,[[0.15,1.29],[0.19,1.34],[0.27,1.34],[0.31,1.24]],Metal.IRON,40)
	for i in 4:
		var a:=Vector3(1.13 if i&1 else -1.13,1.19 if i&2 else -1.19,0.147)
		m.rod(a,a+Vector3.BACK*0.18,0.132,Metal.ZINC,6)
	for s:float in [-1,1]:
		var pos:=Vector3(s*0.83,-1.48,0.18)
		m.rod(pos,pos+Vector3.UP*0.56,0.13,Metal.IRON)
		m.rod(pos,pos+Vector3.DOWN*0.66,0.093,Metal.PALE)
		m.rod(pos+Vector3.DOWN*0.5,pos+Vector3.DOWN*0.79,0.16,Metal.INK)

static func _pinion(m:Metal) -> void:
	m.turned(Vector3.ZERO,Vector3.BACK,[[-0.075,0.94],[0.062,0.94],[0.113,0.9],[0.113,0.77],
		[0.047,0.72],[0.047,0.44],[0.16,0.39],[0.219,0.31]],Metal.PLATE,48)
	m.rod(Vector3.BACK*0.22,Vector3.BACK*0.27,0.238,Metal.INK,12)
	for i in 24:
		var rot:=Basis(Vector3.BACK,TAU*i/24)
		m.panel(rot.y*1.001,Vector3(0.156,0.182,0.18),Metal.ZINC,0.021,rot)
		if i%3: continue
		m.panel(rot.y*0.58+Vector3.BACK*0.083,Vector3(0.158,0.38,0.114),Metal.IRON,0.022,rot)
		var bolt:=rot.y*0.835+Vector3.BACK*0.107
		m.rod(bolt,bolt+Vector3.BACK*0.081,0.059,Metal.INK,6)

static func _cooler(m:Metal) -> void:
	m.panel(Vector3.ZERO,Vector3(2.05,3.22,0.46),Metal.IRON,0.083)
	m.panel(Vector3.BACK*0.233,Vector3(1.76,2.68,0.15),Metal.INK,0.032)
	for i in 14:
		m.panel(Vector3(0,-1.21+i*0.18,0.338),Vector3(1.63,0.071,0.23),Metal.PLATE,0.013,Basis(Vector3.RIGHT,-0.31))
	for s:float in [-1,1]:
		for d:float in [-1,1]:
			var a:=Vector3(s*0.81,1.46*d,0.218)
			m.rod(a,a+Vector3.BACK*0.057,0.064,Metal.ZINC,6)

static func _sound(warning:bool) -> AudioStreamWAV:
	const RATE:=12000
	var rng:=RandomNumberGenerator.new()
	rng.seed=11641
	var data:=PackedByteArray()
	data.resize(RATE*4)
	var filtered:=0.0
	for i in RATE*2:
		var t:=i/float(RATE)
		var w:=t*TAU
		var value:float
		if warning:
			var u:=t if t<0.52 else t-0.52
			value=smoothstep(0,0.02,u)*exp(-3.8*u)*(0.48*sin(118*w)+0.29*sin(236*w)+0.113*sin(347*w))
		else:
			var tooth:=exp(-28*fposmod(t,0.25))
			filtered=filtered*0.93+0.07*rng.randf_range(-1,1)
			value=0.3*sin(37*w)+0.14*sin(73*w)+0.072*sin(176*w+sin(4*w))+(0.78+tooth*1.45)*filtered
		data.encode_s16(i*2,roundi(30400*clampf(value,-1,1)))
	var wave:=AudioStreamWAV.new()
	wave.format=AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate=RATE
	wave.data=data
	if not warning:
		wave.loop_mode=AudioStreamWAV.LOOP_FORWARD
		wave.loop_end=2*RATE
	return wave
