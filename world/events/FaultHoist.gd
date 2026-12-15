extends Node3D
## Vacuum transfer at an empty stop. All four suspension lines run from
## the capstans to the pickup head. The roller bed remains a real floor.
const Metal:=preload("res://world/events/MachineMetal.gd")
const Parts:=preload("res://world/city/CityParts.gd")
const BOTTOM:=0.692
const PERIOD:=23.0
const EYE:=1.04
const AXES:=[-0.53,0.53]
const LINES:=[-0.295,0.295]
var height:float
var offset:float
var head:MeshInstance3D
var lines:MeshInstance3D
var status:Node3D
var audio:=AudioStreamPlayer3D.new()
var _host:Node
var _attempt:=-1
var _abort:=-1
var _cooldown:=0.0
var _reach:=0.0
static var _sample:AudioStreamWAV

static func attach(parent:Node3D,origin:Vector3,site:Dictionary) -> void:
	var h:=new()
	h.position=site.origin-origin
	h.basis=Basis(Vector3.UP.cross(site.front),Vector3.UP,site.front)
	h.height=site.fault
	h.offset=float(site.roll%230)*0.1
	h.name="FailedPickup_"+str(site.roll)
	h._assemble()
	parent.add_child(h)

func _assemble() -> void:
	var base:=Parts.material()
	var motor:=Metal.part(&"TwinWinch",_motor,self,base)
	motor.position.y=height
	head=Metal.part(&"VacuumHead",_pickup,self,base)
	lines=Metal.part(&"HoistLines",_cables,self,base)
	status=Node3D.new()
	head.add_child(status)
	var lamps:=Parts.new()
	for s:float in [-1,1]:
		lamps.box(Vector3(0,0.54,0.425*s),Vector3(0.53,0.061,0.029),Color("#b7dbdb"),Parts.LAMP)
	lamps.moving=true
	lamps.commit(status,Vector3.ZERO)
	audio.bus=&"Ambience"
	audio.max_distance=42
	audio.unit_size=8
	audio.volume_db=-8
	head.add_child(audio)
	_place(0)
	status.hide()

static func _motor(m:Metal) -> void:
	m.panel(Vector3(0,-0.118,0),Vector3(2.43,0.236,1.34),Metal.IRON,0.042)
	for s:float in [-1,1]:
		m.panel(Vector3(1.055*s,-0.481,0),Vector3(0.19,0.49,0.91),Metal.ENAMEL)
		m.turned(Vector3(0,-0.494,0),Vector3.RIGHT*s,[[0.104,0.21],[0.131,0.27,0.5],[0.196,0.27],
			[0.224,0.198],[0.87,0.198],[0.896,0.265,0.75],[0.949,0.265],[0.969,0.14]],Metal.INK)
		for i in 11:
			var x:=s*(0.25+i*0.057)
			m.rod(Vector3(x,-0.494,0),Vector3(x+0.034*s,-0.494,0),0.216,Metal.PLATE)
		# Fairleads connect each vertical cable to its drum tangentially.
		for line:float in LINES:
			var guide:=Vector3(s*0.53,-0.494,line)
			m.rod(guide,guide+Vector3(0,0.16,-0.54*line),0.021,Metal.INK,12)
			m.rod(guide-Vector3.RIGHT*0.112,guide+Vector3.RIGHT*0.112,0.064,Metal.PALE)
			for d:float in [-1,1]:
				m.panel(guide+Vector3(d*0.094,0.148,0),Vector3(0.039,0.395,0.165),Metal.IRON)
		m.rod(Vector3(1.15*s,-0.494,0),Vector3(1.27*s,-0.494,0),0.174,Metal.PALE,24)
	m.panel(Vector3(0,-0.47,0),Vector3(0.213,0.46,0.58),Metal.IRON)

static func _pickup(m:Metal) -> void:
	# Four bellows, skirts and pneumatic pistons on a common cast yoke.
	m.panel(Vector3(0,0.543,0),Vector3(1.68,0.231,0.836),Metal.ENAMEL,0.036)
	m.panel(Vector3(0,0.384,0),Vector3(1.54,0.087,0.778),Metal.INK)
	m.panel(Vector3(0,0.723,0),Vector3(0.675,0.129,0.56),Metal.PLATE)
	for i in 8:
		m.panel(Vector3((i-3.5)*0.072,0.86,0),Vector3(0.033,0.145,0.49),Metal.IRON,0.008)
	for s:float in [-1,1]:
		m.panel(Vector3(0.54*s,0.728,0),Vector3(0.278,0.139,0.797),Metal.IRON)
		for d:float in [-1,1]:
			var foot:=Vector3(s*0.44,0,d*0.208)
			m.turned(foot,Vector3.UP,[[0,0.173],[0.014,0.193],[0.037,0.191],[0.07,0.101],
				[0.087,0.167],[0.109,0.167],[0.138,0.084],[0.161,0.14],[0.184,0.136],[0.207,0.091]],Metal.SEAL)
			m.turned(foot,Vector3.UP,[[0.207,0.104],[0.213,0.138,0.91],[0.242,0.138],[0.249,0.07],
				[0.307,0.07],[0.313,0.129],[0.341,0.129]],Metal.PALE,24,Metal.Finish.STEEL)
			m.turned(Vector3(s*0.53,0,d*0.295),Vector3.UP,[[0.798,0.089],[0.876,0.102,0.7],
				[0.932,0.062],[1.008,0.062],[EYE,0.045]],Metal.PALE,16)
			m.rod(Vector3(0.744*s,0.543,0.418*d),Vector3(0.744*s,0.543,0.449*d),0.054,Metal.ZINC,8)
			var last:=Vector3(0.3*s,0.731,0.183*d)
			for j in range(1,10):
				var t:=j/9.0
				var point:=Vector3(s*(0.3+t*0.456),0.731+sin(t*PI)*0.26-t*0.074,d*(0.183+sin(t*PI)*0.027))
				m.rod(last,point,0.026,Metal.SEAL,8)
				last=point

static func _cables(m:Metal) -> void:
	for x:float in AXES:
		for z:float in LINES: m.rod(Vector3(x,0,z),Vector3(x,1,z),0.021,Metal.INK,12)

static func extension(t:float) -> float:
	var stroke:=smoothstep(0.6,3.18,t)-smoothstep(5.38,8.5,t)
	for hit:float in [3.23,4.15]:
		stroke-=0.088*(smoothstep(hit,hit+0.27,t)-smoothstep(hit+0.29,hit+0.46,t))
	return stroke

func _place(ext:float) -> void:
	_reach=ext
	head.position.y=lerpf(height-2.02,BOTTOM,ext)
	lines.position.y=head.position.y+EYE
	lines.scale.y=height-0.49-lines.position.y

func _enter_tree() -> void:
	_host=get_parent()
	while _host!=null and not _host.is_in_group(&"world_streamer"): _host=_host.get_parent()
	if _host!=null: _place(extension(fposmod(_host.district.seconds+offset,PERIOD)))

func _physics_process(dt:float) -> void:
	if not is_instance_valid(_host) or not _host.stream_ready or not is_instance_valid(_host.player): return
	_cooldown-=dt
	if _cooldown>0: return
	var here:=to_local(_host.player.global_position)
	if here.length_squared()>170.0*170.0:
		hide()
		_cooldown=0.35
		return
	show()
	var clock:float=_host.district.seconds+offset
	var round_id:=floori(clock/PERIOD)
	var t:=fposmod(clock,PERIOD)
	# Suspend the entire attempt while a courier crosses the empty rollers.
	if absf(here.x)<2.95 and absf(here.z)<4.85 and here.y> -2 and here.y<height:
		_abort=round_id
	if round_id==_abort:
		_place(move_toward(_reach,0.0,dt*3.1))
		status.hide()
		if audio.playing: audio.stop()
		return
	_place(extension(t))
	status.visible=(t>=3.13 and t<3.55) or (t>=4.04 and t<4.46)
	if here.length_squared()<42*42 and round_id!=_attempt and t<8.7:
		_attempt=round_id
		if not _sample: _sample=_sound()
		audio.stream=_sample
		audio.play(t)

static func _sound() -> AudioStreamWAV:
	const RATE:=8000
	var data:=PackedByteArray()
	data.resize(2*RATE*9)
	var rng:=RandomNumberGenerator.new()
	rng.seed=11611
	for i in RATE*9:
		var t:=float(i)/RATE
		var drive:=smoothstep(0.52,0.9,t)-smoothstep(2.74,3.15,t)+smoothstep(5.31,5.77,t)-smoothstep(8.04,8.59,t)
		var noise:=rng.randf_range(-1,1)
		var a:=TAU*(86.0*t+0.71*sin(t*2.5))
		var v:=drive*(0.19*sin(a)+0.071*sin(a*3)+0.034*noise)
		var u:=t-(3.17 if t<4.1 else 4.1)
		if u>=0 and u<0.83:
			v+=smoothstep(0,0.003,u)*exp(-7*u)*(0.43*sin(TAU*163*u)+0.21*sin(TAU*249.8*u)+0.29*noise)
		data.encode_s16(i*2,roundi(v*30000))
	var sound:=AudioStreamWAV.new()
	sound.format=AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate=RATE
	sound.data=data
	return sound
